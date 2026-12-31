import hashlib
import hmac
import secrets
import time
import base64
import sqlite3
import os
import re
from pathlib import Path

import jwt

from .config import config

JWT_ALGORITHM = "HS256"
RELAY_JWT_ALGORITHM = "ES256"
RELAY_AUDIENCE = "orca-relay"
RELAY_HOST_ID_LENGTH = 16

SCRYPT_N = 2**14
SCRYPT_R = 8
SCRYPT_P = 1

LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "[::1]"}
PUBLIC_KEY_B64 = re.compile(r"[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=")
PKCE_VALUE = re.compile(r"[A-Za-z0-9_-]{43}")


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


def issue_access_token(user: dict, phone_session: str | None = None, expires_at: int | None = None) -> str:
    now = int(time.time())
    payload = {
        "sub": user["id"],
        "pid": cloud_profile_id(user),
        "email": user["email"],
        "iat": now,
        "exp": expires_at if expires_at is not None else now + config.access_token_ttl_s,
        "jti": secrets.token_hex(8),
    }
    if phone_session is not None:
        payload["sid"] = phone_session
    return jwt.encode(payload, config.secret, algorithm=JWT_ALGORITHM)


def read_access_token(token: str) -> dict | None:
    try:
        return jwt.decode(token, config.secret, algorithms=[JWT_ALGORITHM])
    except jwt.PyJWTError:
        return None


def new_refresh_token() -> tuple[str, str, int]:
    token = secrets.token_urlsafe(32)
    return token, sha256(token), int(time.time()) + config.refresh_token_ttl_s


def next_phone_refresh_token(token: str) -> str:
    message = f"imeteo:phone-refresh:v1:{token}".encode("ascii")
    digest = hmac.digest(config.secret.encode(), message, "sha256")
    return base64.urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")


def verify_s256(verifier: str, challenge: str) -> bool:
    if not re.fullmatch(r"[A-Za-z0-9._~-]{43,128}", verifier):
        return False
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


# --- mobile relay tokens (ES256, verified by the relay against /v1/desktop/auth/jwks.json) ---

_relay_key_cache: tuple[str, object] | None = None


def _load_relay_key():
    global _relay_key_cache
    path = config.relay_signing_key_path
    if not path:
        return None
    if _relay_key_cache and _relay_key_cache[0] == path:
        return _relay_key_cache[1]
    try:
        from cryptography.hazmat.primitives.serialization import load_pem_private_key

        key = load_pem_private_key(Path(path).read_bytes(), password=None)
    except (OSError, ValueError, ImportError):
        return None
    _relay_key_cache = (path, key)
    return key


def relay_signing_available() -> bool:
    return _load_relay_key() is not None


def _b64u_uint(value: int) -> str:
    return base64.urlsafe_b64encode(value.to_bytes(32, "big")).rstrip(b"=").decode("ascii")


def relay_key_id(key) -> str:
    """RFC 7638 thumbprint of the P-256 public key."""
    public_numbers = key.public_key().public_numbers()
    jwk = (
        '{"crv":"P-256","kty":"EC","x":"%s","y":"%s"}'
        % (_b64u_uint(public_numbers.x), _b64u_uint(public_numbers.y))
    )
    return base64.urlsafe_b64encode(hashlib.sha256(jwk.encode("ascii")).digest()).rstrip(b"=").decode("ascii")


def issue_relay_token(user: dict, relay_host_id: str, org: str) -> tuple[str, int]:
    key = _load_relay_key()
    if key is None:
        raise RuntimeError("relay signing key not configured")
    now = int(time.time())
    expires_at = now + config.relay_token_ttl_s
    payload = {
        "iss": config.relay_issuer,
        "aud": RELAY_AUDIENCE,
        "sub": user["id"],
        "prof": cloud_profile_id(user),
        "org": org,
        "relayHostId": relay_host_id,
        "purpose": "host-control",
        "iat": now,
        "exp": expires_at,
    }
    token = jwt.encode(payload, key, algorithm=RELAY_JWT_ALGORITHM, headers={"kid": relay_key_id(key)})
    return token, expires_at * 1000


def relay_jwks() -> dict:
    key = _load_relay_key()
    if key is None:
        return {"keys": []}
    public_numbers = key.public_key().public_numbers()
    return {
        "keys": [
            {
                "kty": "EC",
                "crv": "P-256",
                "kid": relay_key_id(key),
                "use": "sig",
                "alg": RELAY_JWT_ALGORITHM,
                "x": _b64u_uint(public_numbers.x),
                "y": _b64u_uint(public_numbers.y),
            }
        ]
    }


def issue_phone_pass(session) -> dict:
    key = _load_relay_key()
    if key is None:
        raise RuntimeError("phone sign-in signing key not configured")
    now = int(time.time())
    expires_at = min(now + 75 * 60, session["expires_at"])
    payload = {
        "iss": config.base_url,
        "aud": "orca-phone-pass",
        "purpose": "phone-pass",
        "sub": session["user_id"],
        "sid": session["id"],
        "phoneKey": session["phone_key"],
        "iat": now,
        "exp": expires_at,
    }
    token = jwt.encode(payload, key, algorithm=RELAY_JWT_ALGORITHM, headers={"kid": relay_key_id(key)})
    return {"token": token, "expiresAt": expires_at * 1000}


def derive_relay_host_id(public_key: bytes) -> str:
    digest = base64.urlsafe_b64encode(hashlib.sha256(public_key).digest()).rstrip(b"=").decode("ascii")
    return digest[:RELAY_HOST_ID_LENGTH]
