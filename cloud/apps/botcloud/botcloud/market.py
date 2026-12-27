"""开放平台市场 API：桌面端（与官网门户）消费的公开只读接口。

数据事实源在 Nacos Skill Registry；本模块只做代理、整形与下载代理。
连接器（MCP Registry）类目在 W4 接入后在此扩展 type=connector。
"""
import hashlib
import re

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse, Response

from . import market_pages, nacos
from .config import config

router = APIRouter()

download_limiter = market_pages.download_limiter


def err(code: str, status: int = 400) -> JSONResponse:
    return JSONResponse({"error": code}, status_code=status)


def _map_nacos_error(exc: nacos.NacosError) -> JSONResponse:
    message = exc.message or "nacos error"
    if exc.status == 404 or "not found" in message.lower():
        return err("package_not_found", 404)
    return err("upstream_error", 502)


@router.get("/v1/market/catalog")
def catalog(type: str = "skill", q: str = "", pageNo: int = 1, pageSize: int = 60):
    if type == "connector":
        try:
            page = nacos.mcp_list(page_no=max(1, pageNo), page_size=min(100, max(1, pageSize)), keyword=q)
        except nacos.NacosError as exc:
            return _map_nacos_error(exc)
        items = []
        for item in page.get("pageItems") or []:
            items.append({
                "type": "connector",
                "name": item.get("name"),
                "description": item.get("description"),
                "downloads": 0,
                "updateTime": item.get("updateTime"),
            })
        return {
            "packages": items,
            "totalCount": page.get("totalCount", len(items)),
            "pageNo": page.get("pageNumber", pageNo),
            "pageSize": pageSize,
        }
    try:
        page = nacos.list_skills(page_no=max(1, pageNo), page_size=min(100, max(1, pageSize)), keyword=q, scope="PUBLIC")
    except nacos.NacosError as exc:
        return _map_nacos_error(exc)
    items = []
    for item in page.get("pageItems") or []:
        items.append({
            "type": "skill",
            "name": item.get("name"),
            "description": item.get("description"),
            "bizTags": item.get("bizTags"),
            "onlineCnt": item.get("onlineCnt"),
            "downloads": item.get("downloadCount"),
            "updateTime": item.get("updateTime"),
        })
    return {
        "packages": items,
        "totalCount": page.get("totalCount", len(items)),
        "pageNo": page.get("pageNumber", pageNo),
        "pageSize": pageSize,
    }


@router.get("/v1/market/skills/{name}")
def skill_detail(name: str):
    if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$", name):
        return err("invalid_name")
    try:
        detail = nacos.skill_detail(name)
    except nacos.NacosError as exc:
        return _map_nacos_error(exc)
    versions = [
        {
            "version": v.get("version"),
            "commitMsg": v.get("commitMsg"),
            "createTime": v.get("createTime"),
        }
        for v in detail.get("versions") or []
    ]
    latest = versions[0] if versions else None
    return {
        "package": {
            "type": "skill",
            "name": detail.get("name"),
            "description": detail.get("description"),
            "bizTags": detail.get("bizTags"),
            "scope": detail.get("scope"),
            "owner": detail.get("owner"),
            "downloads": detail.get("downloadCount"),
            "onlineCnt": detail.get("onlineCnt"),
            "updateTime": detail.get("updateTime"),
        },
        "versions": versions,
        "latest": (
            {"version": latest["version"], "downloadUrl": download_url(name)}
            if latest else None
        ),
    }


def download_url(name: str) -> str:
    return f"{config.base_url}/v1/market/skills/{name}/download"


@router.get("/v1/market/skills/{name}/download")
def download_skill(name: str, request: Request):
    client_ip = request.client.host if request.client else "unknown"
    if not download_limiter.allow(client_ip):
        return err("too_many_requests", 429)
    if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$", name):
        return err("invalid_name")
    try:
        zip_bytes = nacos.download_skill_zip(name)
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
        },
    )
