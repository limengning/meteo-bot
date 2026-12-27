import base64
import hmac
import json
import secrets
import time
from datetime import datetime, timedelta, timezone

import markdown as markdown_lib
from fastapi import APIRouter, Depends, Header, Request, Response
from fastapi.responses import JSONResponse

from . import db, security
from .auth_desktop import bearer_user
from .config import config
from .schemas import artifact_item

router = APIRouter()

VALID_CONTENT_TYPES = {"text/html", "text/markdown"}
LIST_PAGE_SIZE = 50


def iso_in(days: int) -> str:
    return (datetime.now(timezone.utc) + timedelta(days=days)).isoformat().replace("+00:00", "Z")


def iso_now() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def render_content(content: str, content_type: str) -> str:
    if content_type == "text/markdown":
        return markdown_lib.markdown(content, extensions=["fenced_code", "tables"])
    return content


def new_slug() -> str:
    alphabet = "abcdefghijklmnopqrstuvwxyz0123456789"
    return "".join(secrets.choice(alphabet) for _ in range(12))


def artifact_response(status: int, body: dict) -> JSONResponse:
    return JSONResponse(body, status_code=status)


def not_found() -> JSONResponse:
    return artifact_response(404, {"code": "artifact_not_found"})


def parse_write_body(body: dict) -> tuple[str, str, str | None, str] | None:
    content = body.get("content")
    content_type = body.get("contentType")
    file_name = body.get("fileName")
    if not isinstance(content, str) or not content:
        return None
    if content_type not in VALID_CONTENT_TYPES:
        return None
    if not isinstance(file_name, str) or not file_name:
        return None
    title = body.get("title")
    if title is not None and not isinstance(title, str):
        return None
    return content, content_type, file_name, title


def encode_cursor(created_at: str, slug: str) -> str:
    raw = f"{created_at}|{slug}".encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")


def decode_cursor(cursor: str) -> tuple[str, str] | None:
    try:
        padded = cursor + "=" * (-len(cursor) % 4)
        raw = base64.urlsafe_b64decode(padded.encode("ascii")).decode("utf-8")
        created_at, slug = raw.split("|", 1)
        return created_at, slug
    except (ValueError, UnicodeDecodeError):
        return None


@router.post("/v1/artifacts")
async def create_artifact(
    request: Request,
    user: dict = Depends(bearer_user),
    idempotency_key: str = Header(default=""),
):
    body = await request.json()
    parsed = parse_write_body(body)
    if not parsed:
        return artifact_response(400, {"code": "invalid_body"})
    content, content_type, file_name, title = parsed
    if idempotency_key:
        row = db.query_one(
            "SELECT response_json FROM idempotency WHERE user_id = ? AND idem_key = ?",
            (user["id"], idempotency_key),
        )
        if row:
            return JSONResponse(json.loads(row["response_json"]))
    now = iso_now()
    slug = new_slug()
    while db.query_one("SELECT slug FROM artifacts WHERE slug = ?", (slug,)):
        slug = new_slug()
    edit_token = secrets.token_urlsafe(24)
    db.execute(
        "INSERT INTO artifacts (slug, user_id, content, content_type, rendered_html, title,"
        " file_name, edit_token_hash, created_at, updated_at, expires_at, byte_size)"
        " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        (
            slug, user["id"], content, content_type, render_content(content, content_type),
            title or None, file_name, security.sha256(edit_token),
            now, now, iso_in(config.artifact_ttl_days), len(content.encode("utf-8")),
        ),
    )
    row = db.query_one("SELECT * FROM artifacts WHERE slug = ?", (slug,))
    response = {**artifact_item(row), "editToken": edit_token}
    if idempotency_key:
        db.execute(
            "INSERT OR REPLACE INTO idempotency (user_id, idem_key, response_json, created_at)"
            " VALUES (?, ?, ?, ?)",
            (user["id"], idempotency_key, json.dumps(response), int(time.time())),
        )
    return artifact_response(200, response)


@router.put("/v1/artifacts/{slug}")
async def update_artifact(
    slug: str,
    request: Request,
    user: dict = Depends(bearer_user),
    x_orca_edit_token: str = Header(default=""),
):
    body = await request.json()
    parsed = parse_write_body(body)
    if not parsed:
        return artifact_response(400, {"code": "invalid_body"})
    content, content_type, file_name, title = parsed
    row = db.query_one(
        "SELECT * FROM artifacts WHERE slug = ? AND user_id = ? AND deleted_at IS NULL",
        (slug, user["id"]),
    )
    if not row:
        return not_found()
    if not x_orca_edit_token or not hmac.compare_digest(
        security.sha256(x_orca_edit_token), row["edit_token_hash"]
    ):
        return artifact_response(403, {"code": "invalid_edit_token"})
    now = iso_now()
    db.execute(
        "UPDATE artifacts SET content = ?, content_type = ?, rendered_html = ?, title = ?,"
        " file_name = ?, updated_at = ?, expires_at = ?, byte_size = ? WHERE slug = ?",
        (
            content, content_type, render_content(content, content_type),
            title or None, file_name, now, iso_in(config.artifact_ttl_days),
            len(content.encode("utf-8")), slug,
        ),
    )
    updated = db.query_one("SELECT * FROM artifacts WHERE slug = ?", (slug,))
    return artifact_response(200, artifact_item(updated))


@router.get("/v1/artifacts")
def list_artifacts(cursor: str = "", user: dict = Depends(bearer_user)):
    params: list = [user["id"]]
    where = "user_id = ? AND deleted_at IS NULL"
    if cursor:
        decoded = decode_cursor(cursor)
        if not decoded:
            return artifact_response(400, {"code": "invalid_cursor"})
        where += " AND (created_at < ? OR (created_at = ? AND slug < ?))"
        params.extend([decoded[0], decoded[0], decoded[1]])
    rows = db.query(
        f"SELECT * FROM artifacts WHERE {where} ORDER BY created_at DESC, slug DESC LIMIT ?",
        (*params, LIST_PAGE_SIZE + 1),
    )
    has_more = len(rows) > LIST_PAGE_SIZE
    rows = rows[:LIST_PAGE_SIZE]
    next_cursor = (
        encode_cursor(rows[-1]["created_at"], rows[-1]["slug"]) if has_more and rows else None
    )
    return {
        "artifacts": [artifact_item(row) for row in rows],
        **({"nextCursor": next_cursor} if next_cursor else {}),
    }


@router.delete("/v1/artifacts/{slug}")
def delete_artifact(slug: str, user: dict = Depends(bearer_user)):
    row = db.query_one(
        "SELECT slug FROM artifacts WHERE slug = ? AND user_id = ? AND deleted_at IS NULL",
        (slug, user["id"]),
    )
    if not row:
        return not_found()
    db.execute("UPDATE artifacts SET deleted_at = ? WHERE slug = ?", (iso_now(), slug))
    return Response(status_code=204)
