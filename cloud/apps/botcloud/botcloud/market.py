"""开放平台的公开技能和连接器；Nacos 是版本与可见性的事实源。"""
import hashlib
import re
from urllib.parse import SplitResult, quote, urlencode, urlsplit

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse, Response

from . import nacos, security
from .config import config

router = APIRouter()

download_limiter = security.RateLimiter(limit=60, window_s=300)
NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}")
VERSION_RE = re.compile(r"[0-9A-Za-z][0-9A-Za-z._+-]{0,31}")
CONNECTOR_DOMAIN_RE = re.compile(r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{1,62}")


def err(code: str, status: int = 400) -> JSONResponse:
    return JSONResponse({"error": code}, status_code=status)


def _map_nacos_error(exc: nacos.NacosError) -> JSONResponse:
    if exc.status == 404:
        return err("package_not_found", 404)
    if exc.status == 413:
        return err("package_too_large", 413)
    if exc.status == 503:
        return err("market_initializing", 503)
    return err("upstream_error", 502)


def connector_endpoint(value: str) -> SplitResult | None:
    if not value or len(value) > 2048 or re.search(r"[\s\x00-\x1f\x7f\\?#]", value):
        return None
    try:
        url = urlsplit(value)
        host = url.hostname or ""
        if (
            url.scheme != "https" or url.username is not None or url.password is not None
            or not CONNECTOR_DOMAIN_RE.fullmatch(host)
            or host.endswith((".local", ".localhost", ".internal", ".lan", ".home"))
            or url.port == 0
        ):
            return None
    except ValueError:
        return None
    return url


def public_connector(name: str, version: str | None = None) -> dict | None:
    try:
        detail = nacos.mcp_serving_detail(name, version)
        selected = detail.get("version")
        if detail.get("name") != name or not VERSION_RE.fullmatch(selected or "") or (version and version != selected):
            return None
        release = nacos.mcp_version(name, selected)
    except nacos.NacosError as exc:
        if exc.status == 404:
            return None
        raise
    if (
        release.get("scope") != "PUBLIC" or release.get("status") != "online"
        or release.get("resourceStatus") != "enable" or release.get("version") != selected
        or detail.get("protocol") != "mcp-streamable"
    ):
        return None

    remote = detail.get("remoteServerConfig") or {}
    service = remote.get("serviceRef") or {}
    for endpoint in detail.get("frontendEndpoints") or detail.get("backendEndpoints") or []:
        protocol = endpoint.get("protocol") or service.get("transportProtocol")
        address = endpoint.get("address") or ""
        port = str(endpoint.get("port") or "443")
        path = endpoint.get("path") or remote.get("exportPath") or "/"
        if protocol != "https" or not CONNECTOR_DOMAIN_RE.fullmatch(address.lower()) or not port.isdecimal():
            continue
        if not path.startswith("/"):
            continue
        url = connector_endpoint(f"https://{address}:{port}{path}")
        if url:
            host = url.hostname if url.port == 443 else url.netloc
            return {
                "type": "connector", "name": name, "description": detail.get("description"),
                "version": selected, "url": f"https://{host}{quote(url.path, safe='/%:@!$&()*+,;=-._~')}",
                "transport": "streamable-http", "updateTime": release.get("updateTime"),
            }
    return None


def public_skill_versions(detail: dict) -> list[dict]:
    if detail.get("scope") != "PUBLIC":
        return []
    return [
        version for version in detail.get("versions") or []
        if version.get("status") == "online" and VERSION_RE.fullmatch(version.get("version") or "")
    ]


def latest_skill_version(detail: dict, versions: list[dict]) -> str:
    latest = (detail.get("labels") or {}).get("latest")
    return next((version["version"] for version in versions if version["version"] == latest), versions[0]["version"])


def market_catalog(kind: str, q: str, page_no: int, page_size: int) -> dict:
    keyword = q.strip()[:128]
    page_no = max(1, page_no)
    page_size = min(100, max(1, page_size))
    packages = []
    if kind == "connector":
        page = nacos.mcp_list(page_no=page_no, page_size=page_size, keyword=keyword)
        for item in page.get("pageItems") or []:
            name, version = item.get("name"), item.get("latestPublishedVersion")
            if not NAME_RE.fullmatch(name or "") or not VERSION_RE.fullmatch(version or "") or not item.get("enabled"):
                continue
            release = public_connector(name, version)
            if release:
                packages.append({key: release[key] for key in ("type", "name", "description", "version", "updateTime")})
    else:
        page = nacos.list_skills(page_no=page_no, page_size=page_size, keyword=keyword, scope="PUBLIC")
        for item in page.get("pageItems") or []:
            if item.get("scope") != "PUBLIC" or not item.get("onlineCnt") or not NAME_RE.fullmatch(item.get("name") or ""):
                continue
            packages.append({
                "type": "skill", "name": item.get("name"), "description": item.get("description"),
                "bizTags": item.get("bizTags"), "onlineCnt": item.get("onlineCnt"),
                "downloads": item.get("downloadCount"), "updateTime": item.get("updateTime"),
            })
    total = page.get("totalCount", len(packages))
    next_page = page_no + 1 if page_no * page_size < total else None
    return {
        "packages": packages, "pageNo": page_no, "pageSize": page_size, "nextPage": next_page,
        **({"totalCount": total} if kind == "skill" else {"totalCount": len(packages)} if page_no == 1 and not next_page else {}),
    }


@router.get("/v1/market/catalog")
def catalog(type: str = "skill", q: str = "", pageNo: int = 1, pageSize: int = 60):
    if type not in ("skill", "connector"):
        return err("invalid_type")
    try:
        return market_catalog(type, q, pageNo, pageSize)
    except nacos.NacosError as exc:
        return _map_nacos_error(exc)


@router.get("/v1/market/connectors/{name}")
def connector_detail(name: str, version: str | None = None):
    if not NAME_RE.fullmatch(name) or (version is not None and not VERSION_RE.fullmatch(version)):
        return err("invalid_package")
    try:
        detail = public_connector(name, version)
    except nacos.NacosError as exc:
        return _map_nacos_error(exc)
    return {"package": detail} if detail else err("package_not_found", 404)


@router.get("/v1/market/skills/{name}")
def skill_detail(name: str):
    if not NAME_RE.fullmatch(name):
        return err("invalid_name")
    try:
        detail = nacos.skill_detail(name)
    except nacos.NacosError as exc:
        return _map_nacos_error(exc)
    online = public_skill_versions(detail)
    if detail.get("name") != name or not online:
        return err("package_not_found", 404)
    versions = [
        {
            "version": v.get("version"),
            "commitMsg": v.get("commitMsg"),
            "createTime": v.get("createTime"),
        }
        for v in online
    ]
    latest = latest_skill_version(detail, online)
    return {
        "package": {
            "type": "skill",
            "name": detail.get("name"),
            "description": detail.get("description"),
            "bizTags": detail.get("bizTags"),
            "scope": detail.get("scope"),
            "downloads": detail.get("downloadCount"),
            "onlineCnt": detail.get("onlineCnt"),
            "updateTime": detail.get("updateTime"),
        },
        "versions": versions,
        "latest": {"version": latest, "downloadUrl": download_url(name, latest)},
    }


def download_url(name: str, version: str) -> str:
    return f"{config.base_url}/v1/market/skills/{name}/download?{urlencode({'version': version})}"


@router.get("/v1/market/skills/{name}/download")
def download_skill(name: str, request: Request, version: str | None = None):
    client_ip = request.client.host if request.client else "unknown"
    if not download_limiter.allow(client_ip):
        return err("too_many_requests", 429)
    if not NAME_RE.fullmatch(name) or (version is not None and not VERSION_RE.fullmatch(version)):
        return err("invalid_package")
    try:
        detail = nacos.skill_detail(name)
        versions = public_skill_versions(detail)
        if detail.get("name") != name or not versions or (version and not any(v["version"] == version for v in versions)):
            return err("package_not_found", 404)
        selected = version or latest_skill_version(detail, versions)
        zip_bytes = nacos.download_skill_zip(name, selected)
    except nacos.NacosError as exc:
        return _map_nacos_error(exc)
    archive_sha = hashlib.sha256(zip_bytes).hexdigest()
    return Response(
        content=zip_bytes,
        media_type="application/zip",
        headers={
            "Content-Disposition": f'attachment; filename="{name}.zip"',
            "X-Content-Type-Options": "nosniff",
            "X-Market-Archive-Sha256": archive_sha,
            "X-Market-Version": selected,
            "Cache-Control": "no-store",
        },
    )
