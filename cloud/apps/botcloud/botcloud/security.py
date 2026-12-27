import hashlib
import hmac
import secrets
import time
import base64
import sqlite3
import os
from pathlib import Path

import jwt

from .config import config

JWT_ALGORITHM = "HS256"

SCRYPT_N = 2**14
SCRYPT_R = 8
SCRYPT_P = 1

LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "[::1]"}


def sha256(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


def hash_password(password: str) -> str:
    salt = os.urandom(16)
    digest = hashlib.scrypt(
        password.encode("utf-8"), salt=salt, n=SCRYPT_N, r=SCRYPT_R, p=SCRYPT_P
    )
    return f"scrypt${SCRYPT_N}${SCRYPT_R}${SCRYPT_P}${salt.hex()}${digest.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        scheme, n, r, p, salt_hex, digest_hex = stored.split("$")
        if scheme != "scrypt":
            return False
        digest = hashlib.scrypt(
            password.encode("utf-8"),
            salt=bytes.fromhex(salt_hex),
            n=int(n),
            r=int(r),
            p=int(p),
        )
        return hmac.compare_digest(digest.hex(), digest_hex)
    except (ValueError, TypeError):
        return False


def issue_access_token(user: dict) -> str:
    now = int(time.time())
    payload = {
        "sub": user["id"],
        "pid": cloud_profile_id(user),
        "email": user["email"],
        "iat": now,
        "exp": now + config.access_token_ttl_s,
        "jti": secrets.token_hex(8),
    }
    return jwt.encode(payload, config.secret, algorithm=JWT_ALGORITHM)


def read_access_token(token: str) -> dict | None:
    try:
        return jwt.decode(token, config.secret, algorithms=[JWT_ALGORITHM])
    except jwt.PyJWTError:
        return None


def new_refresh_token() -> tuple[str, str, int]:
    token = secrets.token_urlsafe(32)
    return token, sha256(token), int(time.time()) + config.refresh_token_ttl_s


def verify_s256(verifier: str, challenge: str) -> bool:
    digest = hashlib.sha256(verifier.encode("ascii")).digest()
    computed = base64.urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")
    return hmac.compare_digest(computed, challenge)


def is_loopback_redirect(uri: str) -> bool:
    try:
        parsed = urllib_parse(uri)
    except ValueError:
        return False
    return parsed.scheme == "http" and parsed.hostname in LOOPBACK_HOSTS


def urllib_parse(uri: str):
    from urllib.parse import urlparse

    return urlparse(uri)


def sign_session_cookie(user_id: str, ttl_s: int = 12 * 3600) -> str:
    expires = int(time.time()) + ttl_s
    body = f"{user_id}.{expires}"
    sig = hmac.new(config.secret.encode(), body.encode(), hashlib.sha256).hexdigest()
    return f"{body}.{sig}"


def read_session_cookie(value: str | None) -> str | None:
    if not value:
        return None
    parts = value.rsplit(".", 2)
    if len(parts) != 3:
        return None
    user_id, expires, sig = parts
    body = f"{user_id}.{expires}"
    expected = hmac.new(config.secret.encode(), body.encode(), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, expected) or int(expires) < time.time():
        return None
    return user_id


class RateLimiter:
    """Fixed-window per-key counter for auth endpoints."""

    def __init__(self, limit: int, window_s: int):
        self.limit = limit
        self.window_s = window_s
        self.hits: dict[str, tuple[int, int]] = {}

    def allow(self, key: str) -> bool:
        now = int(time.time())
        window = now // self.window_s
        count, seen_window = self.hits.get(key, (0, window))
        if seen_window != window:
            count = 0
        if count >= self.limit:
            self.hits[key] = (count, window)
            return False
        self.hits[key] = (count + 1, window)
        if len(self.hits) > 10_000:
            cutoff = window - 1
            self.hits = {k: v for k, v in self.hits.items() if v[1] >= cutoff}
        return True


def get_db() -> sqlite3.Connection:
    from . import db

    return db.get_db()


def cloud_profile_id(user: dict) -> str:
    return "p_" + sha256(user["id"])[:24]
