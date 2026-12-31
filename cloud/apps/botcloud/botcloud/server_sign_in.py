import html
import json
import secrets
import time

from fastapi import APIRouter, Form, Request, Response
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field

from . import db, pages, security
from .config import config
from .web_account import create_code, login_limiter

router = APIRouter()
CLIENT_ID = "orca-server"
APPROVAL_PATH = "/v1/server-sign-in/approve"
TTL_SECONDS = 600
START_LIMITER = security.RateLimiter(limit=30, window_s=600)
USER_CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"


class StartRequest(BaseModel):
    clientId: str
    codeChallenge: str = Field(pattern=r"^[A-Za-z0-9_-]{43}$")
    codeChallengeMethod: str
    state: str = Field(pattern=r"^[A-Za-z0-9_-]{43}$")
    nonce: str = Field(pattern=r"^[A-Za-z0-9_-]{43}$")
    localProfileId: str = Field(min_length=1, max_length=128)
    scope: str = Field(max_length=256)
    machineLabel: str = Field(min_length=1, max_length=256)


class ClaimRequest(BaseModel):
    requestId: str = Field(pattern=r"^[A-Za-z0-9_-]{32}$")
    claimToken: str = Field(pattern=r"^[A-Za-z0-9_-]{43}$")


@router.get("/v1/desktop/auth/clients/orca-server")
def server_client():
    return {"clientId": CLIENT_ID}


@router.post("/v1/server-sign-in/requests", status_code=201)
def start(body: StartRequest, request: Request):
    if body.clientId != CLIENT_ID or body.codeChallengeMethod != "S256":
        return Response(status_code=400)
    if not START_LIMITER.allow(request.client.host if request.client else "unknown"):
        return Response(status_code=429)
    request_id, claim_token = secrets.token_urlsafe(24), secrets.token_urlsafe(32)
    code = "".join(secrets.choice(USER_CODE_ALPHABET) for _ in range(8))
    user_code = f"{code[:4]}-{code[4:]}"
    now = int(time.time())
    params = {
        "client_id": CLIENT_ID, "redirect_uri": config.base_url + APPROVAL_PATH,
        "scope": body.scope, "state": body.state, "nonce": body.nonce,
        "code_challenge": body.codeChallenge, "code_challenge_method": "S256",
        "local_profile_id": body.localProfileId,
    }
    with db.transaction() as conn:
        conn.execute("DELETE FROM server_sign_in_requests WHERE expires_at <= ?", (now,))
        conn.execute(
            "INSERT INTO server_sign_in_requests (id, claim_hash, user_code, machine_label, oauth_params, expires_at) "
            "VALUES (?, ?, ?, ?, ?, ?)",
            (request_id, security.sha256(claim_token), user_code, body.machineLabel, json.dumps(params), now + TTL_SECONDS),
        )
    return {
        "requestId": request_id, "claimToken": claim_token, "userCode": user_code,
        "verificationUrl": f"{config.base_url}{APPROVAL_PATH}?request_id={request_id}",
        "intervalSeconds": 5, "expiresInSeconds": TTL_SECONDS,
    }


@router.post("/v1/server-sign-in/requests/poll")
def poll(body: ClaimRequest):
    row = db.query_one("SELECT * FROM server_sign_in_requests WHERE id = ?", (body.requestId,))
    if not row or not secrets.compare_digest(row["claim_hash"], security.sha256(body.claimToken)):
        return Response(status_code=404)
    if row["expires_at"] <= int(time.time()):
        return {"status": "expired"}
    if not row["code"]:
        return {"status": "pending"}
    return {"status": "approved", "code": row["code"], "redirectUri": config.base_url + APPROVAL_PATH}


@router.post("/v1/server-sign-in/requests/close", status_code=204)
def close(body: ClaimRequest):
    with db.transaction() as conn:
        row = conn.execute(
            "SELECT code FROM server_sign_in_requests WHERE id = ? AND claim_hash = ?",
            (body.requestId, security.sha256(body.claimToken)),
        ).fetchone()
        if row:
            conn.execute("DELETE FROM oauth_codes WHERE code = ? AND used = 0", (row["code"],))
            conn.execute("DELETE FROM server_sign_in_requests WHERE id = ?", (body.requestId,))
    return Response(status_code=204)


def approval_page(request_id: str, machine_label: str, error: str = "", status: int = 200) -> HTMLResponse:
    title = f"授权 {machine_label} 登录"
    message = "继续前，请确认这是你正在操作的主机，并输入终端里显示的代码。"
    body = f"""
<p class="error" role="alert"{' hidden' if not error else ''}>{html.escape(error)}</p>
<form method="post" action="{APPROVAL_PATH}">
<input type="hidden" name="request_id" value="{html.escape(request_id, quote=True)}">
<label for="user_code">主机验证码</label><input id="user_code" name="user_code" required maxlength="9" autocomplete="off">
<label for="email">邮箱</label><input id="email" name="email" type="email" required autocomplete="username">
<label for="password">密码</label><input id="password" name="password" type="password" required autocomplete="current-password">
<button class="btn btn-primary" type="submit">授权此主机登录</button></form>"""
    return HTMLResponse(pages.account_shell(title, message, body), status_code=status)


def unavailable() -> HTMLResponse:
    return HTMLResponse(pages.error_page("无法授权", "此登录已完成、取消或过期。请在主机上重新发起。"), status_code=410)


@router.get(APPROVAL_PATH)
def show_approve(request_id: str):
    row = db.query_one("SELECT * FROM server_sign_in_requests WHERE id = ?", (request_id,))
    return unavailable() if not row or row["code"] or row["expires_at"] <= int(time.time()) else approval_page(request_id, row["machine_label"])


@router.post(APPROVAL_PATH)
def approve(request: Request, request_id: str = Form(...), user_code: str = Form(...),
            email: str = Form(...), password: str = Form(...)):
    if request.headers.get("origin", config.base_url) != config.base_url or request.headers.get("sec-fetch-site") == "cross-site":
        return Response(status_code=403)
    row = db.query_one("SELECT * FROM server_sign_in_requests WHERE id = ?", (request_id,))
    if not row or row["code"] or row["expires_at"] <= int(time.time()):
        return unavailable()
    if not login_limiter.allow(request.client.host if request.client else "unknown"):
        return approval_page(request_id, row["machine_label"], "尝试过于频繁，请稍后重试。", 429)
    user = db.query_one("SELECT * FROM users WHERE email = ?", (email.strip().lower(),))
    if (not secrets.compare_digest(row["user_code"].encode(), user_code.strip().upper().encode())
            or not user or not security.verify_password(password, user["password_hash"])):
        return approval_page(request_id, row["machine_label"], "验证码、邮箱或密码不正确。", 401)
    with db.transaction() as conn:
        current = conn.execute(
            "SELECT code FROM server_sign_in_requests WHERE id = ? AND expires_at > ?",
            (request_id, int(time.time())),
        ).fetchone()
        if not current or current["code"]:
            return unavailable()
        code = create_code(user["id"], json.loads(row["oauth_params"]), conn)
        conn.execute("UPDATE server_sign_in_requests SET code = ? WHERE id = ?", (code, request_id))
    return HTMLResponse(pages.error_page("主机已授权", "可关闭此页面，返回 imeteo 主机。"))
