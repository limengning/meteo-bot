import secrets
import time
from urllib.parse import urlencode

from fastapi import APIRouter, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse

from . import db, pages, security
from .config import config

router = APIRouter()

login_limiter = security.RateLimiter(limit=10, window_s=300)
register_limiter = security.RateLimiter(limit=5, window_s=3600)

OAUTH_FIELDS = (
    "client_id", "redirect_uri", "scope", "state", "nonce",
    "code_challenge", "code_challenge_method", "local_profile_id",
)


def validate_authorize_request(params: dict) -> str | None:
    if params.get("client_id") != config.client_id:
        return "未知的客户端"
    if not security.is_loopback_redirect(params.get("redirect_uri", "")):
        return "redirect_uri 必须是本机回环地址"
    if not params.get("code_challenge"):
        return "缺少 code_challenge"
    if params.get("code_challenge_method", "S256") != "S256":
        return "仅支持 S256"
    return None


def create_code(user_id: str, params: dict) -> str:
    code = secrets.token_urlsafe(32)
    db.execute(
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


def new_user(email: str, password: str, display_name: str | None) -> str:
    user_id = "u_" + secrets.token_hex(12)
    db.execute(
        "INSERT INTO users (id, email, display_name, password_hash, created_at) VALUES (?, ?, ?, ?, ?)",
        (user_id, email, display_name, security.hash_password(password), int(time.time() * 1000)),
    )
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
    return HTMLResponse(pages.authorize_page(params, active_tab=tab))


@router.post("/v1/desktop/auth/authorize/login")
async def authorize_login(request: Request, email: str = Form(...), password: str = Form(...)):
    params = await oauth_params(request)
    error = validate_authorize_request(params)
    if error:
        return HTMLResponse(pages.error_page("无法授权", error), status_code=400)
    client_ip = request.client.host if request.client else "unknown"
    if not login_limiter.allow(client_ip):
        return HTMLResponse(
            pages.authorize_page(params, error="尝试过于频繁，请 5 分钟后再试"), status_code=429
        )
    row = db.query_one("SELECT * FROM users WHERE email = ?", (email.strip().lower(),))
    if not row or not security.verify_password(password, row["password_hash"]):
        return HTMLResponse(
            pages.authorize_page(params, error="邮箱或密码不正确", active_tab="login"),
            status_code=401,
        )
    return redirect_with_code(row["id"], params)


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
    client_ip = request.client.host if request.client else "unknown"
    if not register_limiter.allow(client_ip):
        return HTMLResponse(
            pages.authorize_page(params, error="注册过于频繁，请稍后再试", active_tab="register"),
            status_code=429,
        )
    email = email.strip().lower()
    if "@" not in email or len(email) > 254:
        return HTMLResponse(
            pages.authorize_page(params, error="邮箱格式不正确", active_tab="register"),
            status_code=400,
        )
    if len(password) < 8:
        return HTMLResponse(
            pages.authorize_page(params, error="密码至少 8 位", active_tab="register"),
            status_code=400,
        )
    if db.query_one("SELECT id FROM users WHERE email = ?", (email,)):
        return HTMLResponse(
            pages.authorize_page(params, error="该邮箱已注册，请直接登录", active_tab="login"),
            status_code=409,
        )
    user_id = new_user(email, password, display_name.strip() or None)
    return redirect_with_code(user_id, params)
