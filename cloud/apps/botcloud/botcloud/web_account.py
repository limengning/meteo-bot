import re
import secrets
import sqlite3
import time
from urllib.parse import urlencode

from fastapi import APIRouter, Form, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import HTMLResponse, RedirectResponse

from . import db, pages, security
from .config import config

router = APIRouter()

MOBILE_CLIENT_ID = "orca-mobile"
MOBILE_REDIRECT_URI = "imeteo://auth"
MOBILE_PROFILE_ID = "phone"

login_limiter = security.RateLimiter(limit=10, window_s=300)
register_limiter = security.RateLimiter(limit=5, window_s=3600)

OAUTH_FIELDS = (
    "client_id", "redirect_uri", "scope", "state", "nonce",
    "code_challenge", "code_challenge_method", "local_profile_id",
)


def validate_authorize_request(params: dict) -> str | None:
    client_id = params.get("client_id")
    if client_id == MOBILE_CLIENT_ID:
        if not security.relay_signing_available():
            return "暂未启用手机登录"
        if params.get("redirect_uri") != MOBILE_REDIRECT_URI or params.get("local_profile_id") != MOBILE_PROFILE_ID:
            return "无效的移动端回调地址"
        if any(not security.PKCE_VALUE.fullmatch(params.get(field, ""))
               for field in ("state", "nonce", "code_challenge")):
            return "无效的授权请求"
    elif client_id != config.client_id:
        return "未知的客户端"
    elif not security.is_loopback_redirect(params.get("redirect_uri", "")):
        return "redirect_uri 必须是本机回环地址"
    if not params.get("code_challenge"):
        return "缺少 code_challenge"
    if params.get("code_challenge_method", "S256") != "S256":
        return "仅支持 S256"
    return None


def create_code(user_id: str, params: dict, conn=None) -> str:
    code = secrets.token_urlsafe(32)
    execute = db.execute if conn is None else conn.execute
    execute(
        "INSERT INTO oauth_codes (code, user_id, client_id, redirect_uri, scope, nonce, state,"
        " code_challenge, code_challenge_method, local_profile_id, expires_at)"
        " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        (
            code, user_id, params.get("client_id", config.client_id),
            params.get("redirect_uri", ""), params.get("scope", ""),
            params.get("nonce", ""), params.get("state", ""),
            params["code_challenge"], params.get("code_challenge_method", "S256"),
            params.get("local_profile_id", ""), int(time.time()) + config.code_ttl_s,
        ),
    )
    return code


def redirect_with_code(user_id: str, params: dict) -> RedirectResponse:
    code = create_code(user_id, params)
    suffix = urlencode({"code": code, "state": params.get("state", "")})
    separator = "&" if "?" in params.get("redirect_uri", "") else "?"
    return RedirectResponse(f"{params['redirect_uri']}{separator}{suffix}", status_code=302)


class AccountError(Exception):
    def __init__(self, message: str, status: int, tab: str):
        super().__init__(message)
        self.status = status
        self.tab = tab


async def login_account(request: Request, email: str, password: str) -> str:
    client_ip = request.client.host if request.client else "unknown"
    if not login_limiter.allow(client_ip):
        raise AccountError("尝试过于频繁，请 5 分钟后再试", 429, "login")
    row = db.query_one("SELECT id, password_hash FROM users WHERE email = ?", (email.strip().lower(),))
    if not row or len(password) > 1024 or not await run_in_threadpool(security.verify_password, password, row["password_hash"]):
        raise AccountError("邮箱或密码不正确", 401, "login")
    return row["id"]


async def register_account(request: Request, email: str, password: str, display_name: str) -> str:
    client_ip = request.client.host if request.client else "unknown"
    if not register_limiter.allow(client_ip):
        raise AccountError("注册过于频繁，请稍后再试", 429, "register")
    email = email.strip().lower()
    if len(email) > 254 or not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
        raise AccountError("邮箱格式不正确", 400, "register")
    if not 8 <= len(password) <= 1024:
        raise AccountError("密码需为 8 至 1024 位", 400, "register")
    user_id = "u_" + secrets.token_hex(12)
    password_hash = await run_in_threadpool(security.hash_password, password)
    try:
        db.execute(
            "INSERT INTO users (id, email, display_name, password_hash, created_at) VALUES (?, ?, ?, ?, ?)",
            (user_id, email, display_name.strip()[:100] or None, password_hash, int(time.time() * 1000)),
        )
    except sqlite3.IntegrityError as exc:
        raise AccountError("该邮箱已注册，请直接登录", 409, "login") from exc
    return user_id


async def oauth_params(request: Request) -> dict:
    form = await request.form()
    return {key: str(form.get(key, "")) for key in OAUTH_FIELDS}


@router.get("/v1/desktop/auth/authorize", response_class=HTMLResponse)
def authorize(request: Request):
    params = {key: request.query_params.get(key, "") for key in OAUTH_FIELDS}
    error = validate_authorize_request(params)
    if error:
        return HTMLResponse(pages.error_page("无法授权", error), status_code=400)
    tab = "register" if request.query_params.get("tab") == "register" else "login"
    return HTMLResponse(pages.account_page(tab, params=params))


@router.post("/v1/desktop/auth/authorize/login")
async def authorize_login(request: Request, email: str = Form(...), password: str = Form(...)):
    params = await oauth_params(request)
    error = validate_authorize_request(params)
    if error:
        return HTMLResponse(pages.error_page("无法授权", error), status_code=400)
    try:
        user_id = await login_account(request, email, password)
    except AccountError as exc:
        return HTMLResponse(pages.account_page(exc.tab, str(exc), params), status_code=exc.status)
    return redirect_with_code(user_id, params)


@router.post("/v1/desktop/auth/authorize/register")
async def authorize_register(
    request: Request,
    email: str = Form(...),
    password: str = Form(...),
    display_name: str = Form(""),
):
    params = await oauth_params(request)
    error = validate_authorize_request(params)
    if error:
        return HTMLResponse(pages.error_page("无法授权", error), status_code=400)
    try:
        user_id = await register_account(request, email, password, display_name)
    except AccountError as exc:
        return HTMLResponse(pages.account_page(exc.tab, str(exc), params), status_code=exc.status)
    return redirect_with_code(user_id, params)
