"""Shared publication workflow for the developer console and desktop market."""
import io
import re
import time
import zipfile
import zlib
from contextlib import contextmanager
from threading import Lock
from urllib.parse import parse_qs

from fastapi import APIRouter, Depends, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import JSONResponse
from starlette.datastructures import UploadFile
from starlette.formparsers import MultiPartException, MultiPartParser

from . import db, market, nacos, security
from .auth_desktop import desktop_user
from .config import config

router = APIRouter(prefix="/v1/market/publish")
publish_limiter = security.RateLimiter(limit=20, window_s=3600)
active_publications = set()
publication_lock = Lock()


class PublishError(Exception):
    def __init__(self, code: str, status: int = 400):
        self.code = code
        self.status = status


class BodyTooLarge(MultiPartException):
    pass


def check_publish_limit(user_id: str):
    if not publish_limiter.allow(user_id):
        raise PublishError("too_many_requests", 429)


def content_type_is(request: Request, expected: str) -> bool:
    return request.headers.get("content-type", "").split(";", 1)[0].strip().lower() == expected


async def bounded_body(request: Request, limit: int):
    length = request.headers.get("content-length")
    if length and length.isdecimal() and (len(length) > 18 or int(length) > limit):
        raise BodyTooLarge("Publication body exceeds the size limit")
    received = 0
    async for chunk in request.stream():
        received += len(chunk)
        if received > limit:
            raise BodyTooLarge("Publication body exceeds the size limit")
        yield chunk


async def read_skill_upload(request: Request) -> tuple[bytes, str, str]:
    if not content_type_is(request, "multipart/form-data"):
        raise PublishError("invalid_form")
    try:
        form = await MultiPartParser(
            request.headers, bounded_body(request, config.market_max_package_bytes + 64 * 1024),
            max_files=1, max_fields=2, max_part_size=4096,
        ).parse()
    except BodyTooLarge as exc:
        raise PublishError("package_too_large", 413) from exc
    except (MultiPartException, ValueError) as exc:
        raise PublishError("invalid_form") from exc
    try:
        upload = form.get("file")
        if not isinstance(upload, UploadFile) or not upload.filename:
            raise PublishError("invalid_zip")
        zip_bytes = await upload.read(config.market_max_package_bytes + 1)
        return zip_bytes, str(form.get("version", "")), str(form.get("commitMsg", ""))
    finally:
        await form.close()


async def read_connector_fields(request: Request) -> dict[str, str]:
    if not content_type_is(request, "application/x-www-form-urlencoded"):
        raise PublishError("invalid_form")
    try:
        body = bytearray()
        async for chunk in bounded_body(request, 64 * 1024):
            body.extend(chunk)
        fields = parse_qs(body.decode("utf-8"), max_num_fields=4, errors="strict")
        if any(len(values) != 1 for values in fields.values()):
            raise PublishError("invalid_form")
        return {key: values[0] for key, values in fields.items()}
    except (BodyTooLarge, ValueError) as exc:
        raise PublishError("invalid_form") from exc


def skill_name_from_zip(zip_bytes: bytes) -> str | None:
    try:
        with zipfile.ZipFile(io.BytesIO(zip_bytes)) as archive:
            entries = archive.infolist()
            if len(entries) > 2048 or sum(entry.file_size for entry in entries) > 32 * 1024 * 1024:
                return None
            if any(entry.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED) for entry in entries):
                return None
            manifests = [entry for entry in entries if entry.filename.split("/")[-1] == "SKILL.md"]
            if len(manifests) != 1 or manifests[0].file_size > 1024 * 1024:
                return None
            text = archive.read(manifests[0]).decode("utf-8-sig").replace("\r\n", "\n")
    except (ValueError, zipfile.BadZipFile, RuntimeError, NotImplementedError, EOFError, zlib.error):
        return None
    frontmatter = re.match(r"^---[ \t]*\n(.*?)\n---[ \t]*(?:\n|$)", text, re.S)
    if not frontmatter:
        return None
    names = re.findall(r"^name[ \t]*:[ \t]*([^\n]*)$", frontmatter.group(1), re.M)
    if len(names) != 1:
        return None
    name = names[0].strip()
    if len(name) >= 2 and name[0] == name[-1] and name[0] in "\"'":
        name = name[1:-1]
    return name if re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", name) else None


def market_owner(kind: str, name: str):
    return db.query_one(
        "SELECT user_id FROM market_attributions WHERE resource_type = ? AND resource_name = ?"
        " ORDER BY created_at, rowid LIMIT 1", (kind, name),
    )


def reserve_market_name(kind: str, name: str, user_id: str) -> bool:
    owner = market_owner(kind, name)
    if owner:
        return owner["user_id"] == user_id
    try:
        (nacos.skill_detail if kind == "skill" else nacos.mcp_detail)(name)
    except nacos.NacosError as exc:
        if exc.status != 404:
            raise
    else:
        return False
    db.execute(
        "INSERT INTO market_attributions (user_id, resource_type, resource_name, created_at)"
        " SELECT ?, ?, ?, ? WHERE NOT EXISTS ("
        " SELECT 1 FROM market_attributions WHERE resource_type = ? AND resource_name = ?)",
        (user_id, kind, name, int(time.time()), kind, name),
    )
    return market_owner(kind, name)["user_id"] == user_id


@contextmanager
def publishing(kind: str, name: str, user_id: str):
    key = (kind, name)
    with publication_lock:
        if key in active_publications:
            raise PublishError("publish_in_progress", 409)
        active_publications.add(key)
    try:
        if not reserve_market_name(kind, name, user_id):
            raise PublishError("name_taken", 409)
        yield
    except nacos.NacosError as exc:
        if exc.status == 503:
            raise PublishError("market_initializing", 503) from exc
        raise PublishError("publish_unconfirmed", 502) from exc
    finally:
        with publication_lock:
            active_publications.remove(key)


def validate_version(version: str) -> str:
    version = version.strip()
    if not market.VERSION_RE.fullmatch(version):
        raise PublishError("invalid_version")
    return version


def publish_skill(user_id: str, zip_bytes: bytes, version: str, commit_msg: str) -> dict:
    if len(zip_bytes) > config.market_max_package_bytes:
        raise PublishError("package_too_large", 413)
    if not zip_bytes.startswith(b"PK"):
        raise PublishError("invalid_zip")
    version = validate_version(version)
    name = skill_name_from_zip(zip_bytes)
    if not name:
        raise PublishError("invalid_skill_manifest")
    with publishing("skill", name, user_id):
        uploaded_name = nacos.upload_skill_zip(
            zip_bytes, f"{name}.zip", target_version=version,
            commit_msg=commit_msg.strip()[:200] or "publish from open platform", overwrite=False,
        )
        if uploaded_name != name:
            raise PublishError("publish_unconfirmed", 502)
        draft = nacos.skill_detail(name).get("editingVersion") or ""
        if not market.VERSION_RE.fullmatch(draft):
            raise PublishError("publish_unconfirmed", 502)
        nacos.submit_skill(name, draft)
        nacos.publish_when_ready(name, draft)
    return {"type": "skill", "name": name, "version": draft}


def publish_connector(user_id: str, fields: dict[str, str]) -> dict:
    name = fields.get("name", "").strip()
    if not market.NAME_RE.fullmatch(name):
        raise PublishError("invalid_name")
    version = validate_version(fields.get("version", ""))
    endpoint = market.connector_endpoint(fields.get("url", "").strip())
    if endpoint is None:
        raise PublishError("invalid_endpoint")
    description = fields.get("description", "").strip()[:2000]
    with publishing("mcp", name, user_id):
        nacos.mcp_publish_flow(name, version, description or name, endpoint)
    return {"type": "connector", "name": name, "version": version}


@router.post("/skills", status_code=201)
async def publish_skill_api(request: Request, user: dict = Depends(desktop_user)):
    try:
        check_publish_limit(user["id"])
        upload = await read_skill_upload(request)
        release = await run_in_threadpool(publish_skill, user["id"], *upload)
    except PublishError as exc:
        return market.err(exc.code, exc.status)
    return {"release": release}


@router.post("/connectors", status_code=201)
async def publish_connector_api(request: Request, user: dict = Depends(desktop_user)):
    try:
        check_publish_limit(user["id"])
        fields = await read_connector_fields(request)
        release = await run_in_threadpool(publish_connector, user["id"], fields)
    except PublishError as exc:
        return market.err(exc.code, exc.status)
    return {"release": release}
