import re
import secrets

from fastapi import APIRouter, Depends, Header, Response
from pydantic import BaseModel, Field

from . import db, security
from .auth_desktop import AuthError, active_phone_session, bearer_claims, desktop_user, error_response
from .schemas import now_ms

router = APIRouter(prefix="/v1/computers")

ID = re.compile(r"[A-Za-z0-9_-]{1,128}")
ONLINE_MS = 30_000
STALE_MS = 30 * 86400 * 1000
OPEN_TTL_MS = 120_000
MAX_COMPUTERS = 100
MAX_OPENS = 20
REFUSALS = {"company_rule", "phone_removed", "not_this_account", "failed", "expired", "bad_pass", "pass_expired"}


class Computer(BaseModel):
    v: int
    name: str = Field(min_length=1, max_length=200)
    platform: str = Field(min_length=1, max_length=32)
    publicKey: str = Field(max_length=44)
    unavailable: str | None = Field(default=None, max_length=64)


class OpenRequest(BaseModel):
    v: int
    sealKey: str = Field(max_length=44)
    phonePass: str = Field(min_length=1, max_length=4096)
    deviceName: str | None = Field(default=None, max_length=200)


class OpenAnswer(BaseModel):
    v: int
    state: str
    reason: str | None = Field(default=None, max_length=64)
    sealedCode: str | None = Field(default=None, max_length=8192)


def machine_id(x_orca_machine_id: str = Header(default="")) -> str:
    if not ID.fullmatch(x_orca_machine_id):
        raise AuthError("machine_id_required")
    return x_orca_machine_id


def phone(claims: dict = Depends(bearer_claims)):
    session = active_phone_session(claims)
    if not session:
        raise AuthError("phone_session_required")
    return session


@router.get("")
def list_computers(session=Depends(phone)):
    now = now_ms()
    rows = db.query(
        "SELECT * FROM account_computers WHERE user_id = ? AND last_active_at > ? "
        "ORDER BY last_active_at DESC, computer_id LIMIT ?",
        (session["user_id"], now - STALE_MS, MAX_COMPUTERS),
    )
    return {"v": 1, "serverNow": now, "computers": [{
        "computerId": row["computer_id"], "name": row["name"], "platform": row["platform"],
        "publicKey": row["public_key"], "lastActiveAt": row["last_active_at"],
        "online": now - row["last_active_at"] < ONLINE_MS,
        **({"unavailable": row["unavailable"]} if row["unavailable"] else {}),
    } for row in rows]}


@router.put("/this")
def register_computer(body: Computer, computer_id: str = Depends(machine_id), user: dict = Depends(desktop_user)):
    if body.v != 1 or not security.PUBLIC_KEY_B64.fullmatch(body.publicKey) or (
        body.unavailable is not None and body.unavailable not in REFUSALS
    ):
        return error_response(400, "invalid_computer")
    now = now_ms()
    user_id = user["id"]
    with db.transaction() as conn:
        conn.execute("DELETE FROM computer_opens WHERE expires_at <= ?", (now,))
        conn.execute(
            "DELETE FROM computer_opens WHERE user_id = ? AND computer_id = ? AND EXISTS "
            "(SELECT 1 FROM account_computers WHERE user_id = ? AND computer_id = ? AND public_key <> ?)",
            (user_id, computer_id, user_id, computer_id, body.publicKey),
        )
        conn.execute(
            "INSERT INTO account_computers VALUES (?, ?, ?, ?, ?, ?, ?) "
            "ON CONFLICT(user_id, computer_id) DO UPDATE SET name = excluded.name, platform = excluded.platform, "
            "public_key = excluded.public_key, unavailable = excluded.unavailable, last_active_at = excluded.last_active_at",
            (user_id, computer_id, body.name, body.platform, body.publicKey, body.unavailable, now),
        )
        opens = conn.execute(
            "SELECT o.*, s.phone_key FROM computer_opens o JOIN phone_sessions s ON s.id = o.session_id "
            "WHERE o.user_id = ? AND o.computer_id = ? AND o.state = 'waiting' "
            "AND s.revoked_at IS NULL AND s.expires_at > ? ORDER BY o.expires_at LIMIT ?",
            (user_id, computer_id, now // 1000, MAX_OPENS),
        ).fetchall()
        removed = conn.execute(
            "SELECT id FROM phone_sessions WHERE user_id = ? AND revoked_at IS NOT NULL AND expires_at > ? "
            "ORDER BY revoked_at DESC LIMIT 200", (user_id, now // 1000),
        ).fetchall()
    return {"v": 1, "serverNow": now, "pollIntervalMs": 5000,
            "removedSessionIds": [row["id"] for row in removed], "openRequests": [{
        "requestId": row["id"], "accountId": user_id, "sessionId": row["session_id"],
        "sealKey": row["phone_key"], "phonePass": row["phone_pass"], "expiresAt": row["expires_at"],
        **({"deviceName": row["device_name"]} if row["device_name"] else {}),
    } for row in opens]}


@router.delete("/this", status_code=204)
def remove_computer(computer_id: str = Depends(machine_id), user: dict = Depends(desktop_user)):
    with db.transaction() as conn:
        for table in ("account_computers", "computer_opens"):
            conn.execute(f"DELETE FROM {table} WHERE user_id = ? AND computer_id = ?", (user["id"], computer_id))
    return Response(status_code=204)


@router.post("/{computer_id}/open", status_code=202)
def ask_open(computer_id: str, body: OpenRequest, session=Depends(phone)):
    if body.v != 1 or body.sealKey != session["phone_key"]:
        return error_response(400, "invalid_phone")
    now = now_ms()
    expires_at = now + OPEN_TTL_MS
    user_id, session_id = session["user_id"], session["id"]
    with db.transaction() as conn:
        computer = conn.execute(
            "SELECT 1 FROM account_computers WHERE user_id = ? AND computer_id = ? AND last_active_at > ?",
            (user_id, computer_id, now - STALE_MS),
        ).fetchone()
        if not computer:
            return error_response(404, "computer_not_found")
        pending = conn.execute(
            "SELECT id, expires_at FROM computer_opens WHERE user_id = ? AND computer_id = ? "
            "AND session_id = ? AND state = 'waiting' AND expires_at > ?",
            (user_id, computer_id, session_id, now),
        ).fetchone()
        if pending:
            request_id, expires_at = pending["id"], pending["expires_at"]
            conn.execute("UPDATE computer_opens SET phone_pass = ? WHERE id = ?", (body.phonePass, request_id))
        else:
            count = conn.execute(
                "SELECT count(*) FROM computer_opens WHERE user_id = ? AND computer_id = ? AND expires_at > ?",
                (user_id, computer_id, now),
            ).fetchone()[0]
            if count >= MAX_OPENS:
                return error_response(429, "rate_limited")
            request_id = secrets.token_urlsafe(24)
            conn.execute(
                "INSERT INTO computer_opens (id, user_id, computer_id, session_id, device_name, phone_pass, expires_at) "
                "VALUES (?, ?, ?, ?, ?, ?, ?)", (request_id, user_id, computer_id, session_id, body.deviceName,
                                                 body.phonePass, expires_at),
            )
    return {"requestId": request_id, "serverNow": now, "expiresAt": expires_at}


@router.get("/opens/{request_id}")
def read_open(request_id: str, session=Depends(phone)):
    row = db.query_one(
        "SELECT state, result, expires_at FROM computer_opens WHERE id = ? AND user_id = ? AND session_id = ?",
        (request_id, session["user_id"], session["id"]),
    )
    if not row or row["expires_at"] <= now_ms():
        return {"v": 1, "state": "refused", "reason": "expired"}
    result = {"v": 1, "state": row["state"]}
    if row["state"] != "waiting":
        result["sealedCode" if row["state"] == "opened" else "reason"] = row["result"]
    return result


@router.put("/opens/{request_id}", status_code=204)
def answer_open(request_id: str, body: OpenAnswer, computer_id: str = Depends(machine_id), user: dict = Depends(desktop_user)):
    if body.v != 1:
        return error_response(400, "invalid_answer")
    if body.state == "opened" and body.sealedCode:
        result = body.sealedCode
    elif body.state == "refused" and body.reason in REFUSALS:
        result = body.reason
    else:
        return error_response(400, "invalid_answer")
    now = now_ms()
    owner = (request_id, user["id"], computer_id, now)
    with db.transaction() as conn:
        row = conn.execute(
            "SELECT state, result FROM computer_opens WHERE id = ? AND user_id = ? AND computer_id = ? AND expires_at > ?",
            owner,
        ).fetchone()
        if not row:
            return error_response(404, "request_not_found")
        if row["state"] == "waiting":
            conn.execute("UPDATE computer_opens SET state = ?, result = ?, phone_pass = '' WHERE id = ?", (body.state, result, request_id))
        elif (row["state"], row["result"]) != (body.state, result):
            return error_response(409, "request_answered")
    return Response(status_code=204)
