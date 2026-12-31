"""Nacos 3.3 AI Registry client（纯标准库，无第三方依赖）。

bot-cloud 服务端持有 Nacos 凭据，门户/控制台/桌面端市场 API 一律经由此模块代理，
终端用户不直接接触 Nacos。技能走 Console API（管理面）+ Client API（下载面）。
"""
import base64
import json
import threading
import time
import uuid
import urllib.parse
import urllib.request

from .config import config

_lock = threading.Lock()
_token_cache: dict = {"token": None, "expires_at": 0.0}

REQUEST_TIMEOUT_S = 15
DOWNLOAD_TIMEOUT_S = 30


class NacosError(Exception):
    def __init__(self, message: str, status: int = 502, code: int | str | None = None):
        super().__init__(message)
        self.message = message
        self.status = status
        self.code = code


def _http(method: str, url: str, *, params=None, data=None, headers=None, timeout=REQUEST_TIMEOUT_S, max_bytes=None) -> tuple[int, bytes]:
    if params:
        url = url + ("&" if "?" in url else "?") + urllib.parse.urlencode(params)
    body = None
    if data is not None:
        body = urllib.parse.urlencode(data).encode("utf-8") if isinstance(data, dict) else data
    request = urllib.request.Request(url, data=body, method=method)
    for key, value in (headers or {}).items():
        request.add_header(key, value)
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            raw = response.read() if max_bytes is None else response.read(max_bytes + 1)
            if max_bytes is not None and len(raw) > max_bytes:
                raise NacosError("skill package exceeds download limit", status=413)
            return response.status, raw
    except urllib.error.HTTPError as error:
        return error.code, error.read()
    except urllib.error.URLError as exc:
        raise NacosError(f"nacos unreachable: {exc.reason}") from exc


def _login() -> tuple[str, float]:
    status, raw = _http(
        "POST", f"{config.nacos_server_url}/nacos/v3/auth/user/login",
        data={"username": config.nacos_username, "password": config.nacos_password},
    )
    try:
        body = json.loads(raw.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        raise NacosError(f"nacos login non-json response ({status})")
    token = body.get("accessToken")
    if status != 200 or not token:
        raise NacosError(f"nacos login failed: {body.get('message') or status}", status=502)
    return token, time.time() + _token_ttl(token)


def _token_ttl(token: str) -> float:
    try:
        payload_b64 = token.split(".")[1]
        payload_b64 += "=" * (-len(payload_b64) % 4)
        claims = json.loads(base64.urlsafe_b64decode(payload_b64.encode("ascii")))
        exp = claims.get("exp")
        if exp:
            return max(60.0, float(exp) - time.time() - 60)
    except Exception:
        pass
    return 45 * 60


def get_token(force: bool = False) -> str:
    with _lock:
        if not force and _token_cache["token"] and time.time() < _token_cache["expires_at"]:
            return _token_cache["token"]
        token, expires_at = _login()
        _token_cache["token"] = token
        _token_cache["expires_at"] = expires_at
        return token


def invalidate_token() -> None:
    with _lock:
        _token_cache["token"] = None
        _token_cache["expires_at"] = 0.0


def _json_body(raw: bytes, status: int) -> dict:
    try:
        body = json.loads(raw.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        raise NacosError(f"nacos non-json response ({status})")
    if not isinstance(body, dict):
        raise NacosError("nacos unexpected response shape")
    return body


def _request_json(method: str, url: str, *, params=None, form=None, timeout=REQUEST_TIMEOUT_S) -> dict:
    def call(token: str) -> tuple[int, bytes]:
        return _http(method, url, params=params, data=form, headers={"accessToken": token}, timeout=timeout)

    status, raw = call(get_token())
    if status in (401, 403):
        status, raw = call(get_token(force=True))
    body = _json_body(raw, status)
    code = body.get("code")
    if status != 200 or code != 0:
        if status == 409 and body.get("data") == "MCP standard lifecycle APIs are unavailable before LIFECYCLE_MANAGED cutover":
            raise NacosError("连接器目录正在初始化，请稍后再试", status=503, code=code)
        message = str(body.get("message") or body.get("data") or f"nacos error {status}")
        mapped = 404 if status == 404 or code in (20004, 404) else 400 if code in (20002, 20005) else 502
        raise NacosError(message, status=mapped, code=code)
    return body


def _multipart(fields: dict, file_field: str, filename: str, file_bytes: bytes) -> tuple[bytes, str]:
    boundary = "----botcloud" + uuid.uuid4().hex
    parts: list[bytes] = []
    for name, value in fields.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode("utf-8")
        )
    parts.append(
        (
            f'--{boundary}\r\nContent-Disposition: form-data; name="{file_field}"; filename="{filename}"\r\n'
            "Content-Type: application/zip\r\n\r\n"
        ).encode("utf-8")
    )
    parts.append(file_bytes + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def console_request(method: str, path: str, *, params=None, form=None, timeout=REQUEST_TIMEOUT_S) -> dict:
    url = f"{config.nacos_console_url}{path}"
    return _request_json(method, url, params=params, form=form, timeout=timeout)


# --- Skill ops (Console API, port 8080) ---


def list_skills(*, page_no: int = 1, page_size: int = 60, keyword: str = "", scope: str = "") -> dict:
    params: dict = {"pageNo": page_no, "pageSize": page_size, "namespaceId": config.nacos_namespace}
    if keyword.strip():
        params["skillName"] = keyword.strip()
        params["search"] = "blur"
    if scope:
        params["scope"] = scope
    body = console_request("GET", "/v3/console/ai/skills/list", params=params)
    return body.get("data") or {}


def skill_detail(name: str) -> dict:
    body = console_request(
        "GET", "/v3/console/ai/skills",
        params={"namespaceId": config.nacos_namespace, "skillName": name},
    )
    return body.get("data") or {}


def upload_skill_zip(zip_bytes: bytes, filename: str, *, target_version: str, commit_msg: str, overwrite: bool = True) -> str:
    body, content_type = _multipart(
        {
            "namespaceId": config.nacos_namespace,
            "targetVersion": target_version,
            "commitMsg": commit_msg,
            "uploadAction": "CREATE_DRAFT",
            "overwrite": "true" if overwrite else "false",
        },
        "file", filename, zip_bytes,
    )
    status, raw = _http(
        "POST", f"{config.nacos_console_url}/v3/console/ai/skills/upload",
        data=body, headers={"accessToken": get_token(), "Content-Type": content_type}, timeout=60,
    )
    result = _json_body(raw, status)
    if status != 200 or result.get("code") != 0:
        message = str(result.get("message") or result.get("data") or f"upload failed ({status})")
        raise NacosError(message, status=400 if result.get("code") in (20002, 20005) else 502)
    return str(result.get("data") or "")


def submit_skill(name: str, version: str) -> None:
    console_request(
        "POST", "/v3/console/ai/skills/submit",
        form={"namespaceId": config.nacos_namespace, "skillName": name, "version": version},
    )


def publish_skill(name: str, version: str) -> None:
    console_request(
        "POST", "/v3/console/ai/skills/publish",
        form={"namespaceId": config.nacos_namespace, "skillName": name, "version": version},
    )


def set_scope_public(name: str) -> None:
    console_request(
        "PUT", "/v3/console/ai/skills/scope",
        form={"namespaceId": config.nacos_namespace, "skillName": name, "scope": "PUBLIC"},
    )


def offline_skill(name: str, version: str | None = None) -> None:
    data = {"namespaceId": config.nacos_namespace, "skillName": name}
    if version:
        data["version"] = version
    console_request("POST", "/v3/console/ai/skills/offline", form=data)


def delete_skill(name: str) -> None:
    console_request(
        "DELETE", "/v3/console/ai/skills",
        params={"namespaceId": config.nacos_namespace, "skillName": name},
    )


def _pipeline_status(detail: dict, version: str) -> str | None:
    for v in detail.get("versions") or []:
        if v.get("version") != version:
            continue
        raw = v.get("publishPipelineInfo")
        if not raw:
            continue
        try:
            info = json.loads(raw) if isinstance(raw, str) else raw
            return str(info.get("status") or "")
        except (ValueError, TypeError):
            return None
    return None


def publish_when_ready(name: str, version: str, *, timeout_s: int = 90) -> None:
    """提交后轮询 skill-scanner 流水线（约 10s），通过后发布上线并公开。"""
    deadline = time.time() + timeout_s
    last_status = None
    while time.time() < deadline:
        try:
            detail = skill_detail(name)
            last_status = _pipeline_status(detail, version)
            if last_status == "APPROVED":
                publish_skill(name, version)
                set_scope_public(name)
                return
        except NacosError as exc:
            last_status = exc.message
        time.sleep(3)
    raise NacosError(f"流水线未在 {timeout_s}s 内通过（最后状态: {last_status or 'running'}）", status=504)


# --- MCP ops (Console API)：连接器（http 托管形态） ---


def mcp_list(*, page_no: int = 1, page_size: int = 60, keyword: str = "") -> dict:
    params: dict = {"pageNo": page_no, "pageSize": page_size, "namespaceId": config.nacos_namespace}
    if keyword.strip():
        params["mcpName"] = keyword.strip()
        params["search"] = "blur"
    body = console_request("GET", "/v3/console/ai/mcp/list", params=params)
    return body.get("data") or {}


def mcp_detail(name: str) -> dict:
    body = console_request(
        "GET", "/v3/console/ai/mcp",
        params={"namespaceId": config.nacos_namespace, "mcpName": name},
    )
    return body.get("data") or {}


def mcp_version(name: str, version: str) -> dict:
    body = console_request(
        "GET", "/v3/console/ai/mcp/version",
        params={"namespaceId": config.nacos_namespace, "mcpName": name, "version": version},
    )
    return body.get("data") or {}


def mcp_serving_detail(name: str, version: str | None = None) -> dict:
    params = {"namespaceId": config.nacos_namespace, "mcpName": name}
    if version is not None:
        params["version"] = version
    body = _request_json("GET", f"{config.nacos_server_url}/nacos/v3/client/ai/mcp", params=params)
    return body.get("data") or {}


def mcp_create_draft(name: str, version: str, description: str, endpoint: urllib.parse.SplitResult) -> str:
    server_spec = json.dumps({
        "name": name, "protocol": "mcp-streamable",
        "description": description, "version": version,
        "remoteServerConfig": {"exportPath": endpoint.path or "/"},
    }, ensure_ascii=True)
    endpoint_spec = json.dumps({
        "type": "DIRECT",
        "data": {"address": endpoint.hostname, "port": str(endpoint.port or 443), "transportProtocol": "https"},
    }, ensure_ascii=True)
    body = console_request(
        "POST", "/v3/console/ai/mcp/draft",
        form={
            "namespaceId": config.nacos_namespace, "mcpName": name, "version": version,
            "serverSpecification": server_spec, "endpointSpecification": endpoint_spec,
        },
        timeout=30,
    )
    return str(body.get("data") or "")


def mcp_submit(name: str, version: str) -> None:
    console_request(
        "POST", "/v3/console/ai/mcp/submit",
        form={"namespaceId": config.nacos_namespace, "mcpName": name, "version": version},
    )


def mcp_publish(name: str, version: str) -> None:
    console_request(
        "POST", "/v3/console/ai/mcp/publish",
        form={"namespaceId": config.nacos_namespace, "mcpName": name, "version": version},
    )


def mcp_set_scope_public(name: str) -> None:
    console_request(
        "PUT", "/v3/console/ai/mcp/scope",
        form={"namespaceId": config.nacos_namespace, "mcpName": name, "scope": "PUBLIC"},
    )


def mcp_publish_flow(name: str, version: str, description: str, endpoint: urllib.parse.SplitResult) -> None:
    """控制台一键发布连接器：draft（新建或已有草稿）→ submit → publish → 公开。"""
    mcp_create_draft(name, version, description, endpoint)
    mcp_submit(name, version)
    last_error: NacosError | None = None
    for _ in range(4):
        try:
            time.sleep(2)
            mcp_publish(name, version)
            mcp_set_scope_public(name)
            return
        except NacosError as exc:
            last_error = exc
    raise last_error or NacosError("mcp publish failed")


# --- Client API (port 8848)：zip 下载 ---


def download_skill_zip(name: str, version: str | None = None) -> bytes:
    params: dict = {"namespaceId": config.nacos_namespace, "name": name}
    if version:
        params["version"] = version

    def call(token: str) -> tuple[int, bytes]:
        return _http(
            "GET", f"{config.nacos_server_url}/nacos/v3/client/ai/skills",
            params=params, headers={"accessToken": token}, timeout=DOWNLOAD_TIMEOUT_S,
            max_bytes=config.market_max_package_bytes,
        )

    status, raw = call(get_token())
    if status in (401, 403):
        status, raw = call(get_token(force=True))
    if status != 200 or not raw.startswith(b"PK"):
        raise NacosError("skill package not found", status=404)
    return raw
