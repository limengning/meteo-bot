import secrets
import time

from . import db, security
from .config import config
from .schemas import cloud_summary

RETRY_GRACE_SECONDS = 120


def create_phone_session(conn, user_id: str, phone_key: str, token_hash: str, expires_at: int) -> dict:
    session_id = secrets.token_urlsafe(24)
    conn.execute(
        "INSERT INTO phone_sessions (id, user_id, phone_key, expires_at) VALUES (?, ?, ?, ?)",
        (session_id, user_id, phone_key, expires_at),
    )
    conn.execute("INSERT INTO phone_refresh_tokens (token_hash, session_id) VALUES (?, ?)", (token_hash, session_id))
    return {"id": session_id, "user_id": user_id, "phone_key": phone_key, "expires_at": expires_at}


def phone_session_payload(user: dict, token: str, session) -> dict:
    expires_at = min(int(time.time()) + min(config.access_token_ttl_s, 3600), session["expires_at"])
    return {
        "accessToken": security.issue_access_token(user, session["id"], expires_at),
        "refreshToken": token,
        "expiresAt": expires_at * 1000,
        "cloud": cloud_summary(user),
        "phonePass": security.issue_phone_pass(session),
    }


def refresh_phone(token: str, phone_key: str):
    if not security.PKCE_VALUE.fullmatch(token):
        return None
    now = int(time.time())
    token_hash = security.sha256(token)
    next_hash = security.sha256(security.next_phone_refresh_token(token))
    with db.transaction() as conn:
        session = conn.execute(
            "SELECT s.*, t.used_at FROM phone_refresh_tokens t JOIN phone_sessions s ON t.session_id = s.id "
            "WHERE t.token_hash = ? AND s.phone_key = ? AND s.revoked_at IS NULL AND s.expires_at > ?",
            (token_hash, phone_key, now),
        ).fetchone()
        if not session:
            return None
        if session["used_at"] is None:
            conn.execute("UPDATE phone_refresh_tokens SET used_at = ? WHERE token_hash = ?", (now, token_hash))
            conn.execute("INSERT INTO phone_refresh_tokens (token_hash, session_id) VALUES (?, ?)", (next_hash, session["id"]))
            return session
        if now - session["used_at"] <= RETRY_GRACE_SECONDS and conn.execute(
            "SELECT 1 FROM phone_refresh_tokens WHERE token_hash = ? AND used_at IS NULL", (next_hash,),
        ).fetchone():
            return session
        conn.execute("UPDATE phone_sessions SET revoked_at = ? WHERE id = ?", (now, session["id"]))
        return None


def revoke_phone(user_id: str, session_id: str) -> bool:
    return bool(db.change(
        "UPDATE phone_sessions SET revoked_at = COALESCE(revoked_at, ?) WHERE id = ? AND user_id = ?",
        (int(time.time()), session_id, user_id),
    ))
