import base64
import re
import time

from fastapi import APIRouter, Depends, Header, Request
from fastapi.responses import JSONResponse

from . import db, security
from .config import config
from .schemas import capabilities, cloud_summary, organizations, org_id, session_payload

router = APIRouter()

session_limiter = security.RateLimiter(limit=30, window_s=300)
refresh_limiter = security.RateLimiter(limit=60, window_s=300)
relay_limiter = security.RateLimiter(limit=60, window_s=300)

RELAY_HOST_ID_RE = re.compile(r"[A-Za-z0-9_-]{16}")


class AuthError(Exception):
    def __init__(self, code: str):
        self.code = code


def bearer_user(authorization: str = Header(default="")) -> dict:
    if not authorization.startswith("Bearer "):
        raise AuthError("missing_token")
    claims = security.read_access_token(authorization[7:])
    if not claims:
        raise AuthError("invalid_token")
    row = db.query_one("SELECT * FROM users WHERE id = ?", (claims.get("sub", ""),))
    if not row:
        raise AuthError("invalid_token")
    return dict(row)


def error_response(status: int, code: str) -> JSONResponse:
    return JSONResponse({"error": code}, status_code=status)


def client_ip(request: Request) -> str:
    return request.client.host if request.client else "unknown"


@router.post("/v1/desktop/auth/session")
async def exchange_session(request: Request):
    body = await request.json()
    if not session_limiter.allow(client_ip(request)):
        return error_response(429, "rate_limited")
    code = str(body.get("code", ""))
    row = db.query_one("SELECT * FROM oauth_codes WHERE code = ?", (code,))
    if (
        not row
        or row["used"]
        or row["expires_at"] < time.time()
        or row["redirect_uri"] != str(body.get("redirectUri", ""))
        or row["state"] != str(body.get("state", ""))
        or row["nonce"] != str(body.get("nonce", ""))
    ):
        return error_response(400, "invalid_grant")
    verifier = str(body.get("codeVerifier", ""))
    if not verifier or not security.verify_s256(verifier, row["code_challenge"]):
        return error_response(400, "invalid_grant")
    user_row = db.query_one("SELECT * FROM users WHERE id = ?", (row["user_id"],))
    if not user_row:
        return error_response(400, "invalid_grant")
    db.execute("UPDATE oauth_codes SET used = 1 WHERE code = ?", (code,))
    token, token_hash, expires_at = security.new_refresh_token()
    db.execute(
        "INSERT INTO refresh_tokens (token_hash, user_id, expires_at, created_at) VALUES (?, ?, ?, ?)",
        (token_hash, user_row["id"], expires_at, int(time.time())),
    )
    return session_payload(dict(user_row), token)


@router.post("/v1/desktop/auth/refresh")
async def refresh_session(request: Request):
    body = await request.json()
    if not refresh_limiter.allow(client_ip(request)):
        return error_response(429, "rate_limited")
    token_hash = security.sha256(str(body.get("refreshToken", "")))
    row = db.query_one(
        "SELECT * FROM refresh_tokens WHERE token_hash = ? AND revoked = 0 AND expires_at > ?",
        (token_hash, int(time.time())),
    )
    if not row:
        return error_response(401, "invalid_refresh_token")
    user_row = db.query_one("SELECT * FROM users WHERE id = ?", (row["user_id"],))
    if not user_row:
        return error_response(401, "invalid_refresh_token")
    new_token, new_hash, expires_at = security.new_refresh_token()
    if not db.rotate_refresh_token(token_hash, new_hash, row["user_id"], expires_at):
        return error_response(401, "invalid_refresh_token")
    return session_payload(dict(user_row), new_token)


@router.post("/v1/desktop/auth/capabilities")
def refresh_capabilities(user: dict = Depends(bearer_user)):
    return {
        "cloud": cloud_summary(user),
        "organizations": organizations(),
        "capabilities": capabilities(),
    }


@router.post("/v1/desktop/auth/profile")
async def update_profile(request: Request, user: dict = Depends(bearer_user)):
    body = await request.json()
    name = str(body.get("name", "")).strip()
    if name:
        db.execute("UPDATE users SET display_name = ? WHERE id = ?", (name, user["id"]))
        user = dict(db.query_one("SELECT * FROM users WHERE id = ?", (user["id"],)))
    return session_payload(user, str(body.get("refreshToken", "")))


@router.post("/v1/desktop/auth/org")
async def select_org(request: Request, user: dict = Depends(bearer_user)):
    body = await request.json()
    if str(body.get("orgId", "")) != org_id():
        return error_response(400, "invalid_org")
    return {
        "cloud": cloud_summary(user),
        "organizations": organizations(),
        "capabilities": capabilities(),
    }


@router.get("/v1/desktop/auth/jwks.json")
def relay_jwks():
    return security.relay_jwks()


@router.post("/v1/desktop/auth/relay-token")
async def exchange_relay_token(request: Request, user: dict = Depends(bearer_user)):
    if not security.relay_signing_available():
        return error_response(503, "relay_not_configured")
    if not relay_limiter.allow(client_ip(request)):
        return error_response(429, "rate_limited")
    try:
        body = await request.json()
    except Exception:
        return error_response(400, "invalid_body")
    relay_host_id = str(body.get("relayHostId", ""))
    if not RELAY_HOST_ID_RE.fullmatch(relay_host_id):
        return error_response(400, "invalid_relay_host_id")
    try:
        public_key = base64.b64decode(str(body.get("hostPublicKeyB64", "")), validate=True)
    except Exception:
        return error_response(400, "invalid_host_key")
    if len(public_key) != 32 or security.derive_relay_host_id(public_key) != relay_host_id:
        return error_response(400, "invalid_host_key")
    token, expires_at = security.issue_relay_token(user, relay_host_id, org_id())
    return {"relayToken": token, "expiresAt": expires_at}


@router.post("/v1/desktop/auth/logout")
async def logout(request: Request, user: dict = Depends(bearer_user)):
    body = await request.json()
    token_hash = security.sha256(str(body.get("refreshToken", "")))
    db.execute("UPDATE refresh_tokens SET revoked = 1 WHERE token_hash = ?", (token_hash,))
    return {"ok": True}
