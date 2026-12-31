import sqlite3
import threading
import time
from contextlib import contextmanager
from pathlib import Path

from .config import config

_lock = threading.Lock()
_conn: sqlite3.Connection | None = None

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    email TEXT UNIQUE NOT NULL,
    display_name TEXT,
    password_hash TEXT NOT NULL,
    created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS oauth_codes (
    code TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    client_id TEXT NOT NULL,
    redirect_uri TEXT NOT NULL,
    scope TEXT,
    nonce TEXT,
    state TEXT,
    code_challenge TEXT NOT NULL,
    code_challenge_method TEXT NOT NULL,
    local_profile_id TEXT,
    expires_at INTEGER NOT NULL,
    used INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS server_sign_in_requests (
    id TEXT PRIMARY KEY,
    claim_hash TEXT NOT NULL,
    user_code TEXT NOT NULL,
    machine_label TEXT NOT NULL,
    oauth_params TEXT NOT NULL,
    expires_at INTEGER NOT NULL,
    code TEXT
);
CREATE INDEX IF NOT EXISTS idx_server_sign_in_expiry ON server_sign_in_requests(expires_at);
CREATE TABLE IF NOT EXISTS refresh_tokens (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    expires_at INTEGER NOT NULL,
    revoked INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS phone_sessions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    phone_key TEXT NOT NULL,
    expires_at INTEGER NOT NULL,
    revoked_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_phone_sessions_user ON phone_sessions(user_id, revoked_at);
CREATE TABLE IF NOT EXISTS phone_refresh_tokens (
    token_hash TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    used_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_phone_refresh_session ON phone_refresh_tokens(session_id);
CREATE TABLE IF NOT EXISTS account_computers (
    user_id TEXT NOT NULL,
    computer_id TEXT NOT NULL,
    name TEXT NOT NULL,
    platform TEXT NOT NULL,
    public_key TEXT NOT NULL,
    unavailable TEXT,
    last_active_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, computer_id)
);
CREATE TABLE IF NOT EXISTS computer_opens (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    computer_id TEXT NOT NULL,
    session_id TEXT NOT NULL,
    device_name TEXT,
    phone_pass TEXT NOT NULL,
    expires_at INTEGER NOT NULL,
    state TEXT NOT NULL DEFAULT 'waiting',
    result TEXT
);
CREATE INDEX IF NOT EXISTS idx_computer_opens_host ON computer_opens(user_id, computer_id, expires_at);
CREATE INDEX IF NOT EXISTS idx_computer_opens_expiry ON computer_opens(expires_at);
CREATE TABLE IF NOT EXISTS artifacts (
    slug TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    content TEXT NOT NULL,
    content_type TEXT NOT NULL,
    rendered_html TEXT NOT NULL,
    title TEXT,
    file_name TEXT NOT NULL,
    edit_token_hash TEXT NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    deleted_at TEXT,
    byte_size INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_artifacts_user ON artifacts(user_id, created_at DESC);
CREATE TABLE IF NOT EXISTS idempotency (
    user_id TEXT NOT NULL,
    idem_key TEXT NOT NULL,
    response_json TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, idem_key)
);
CREATE TABLE IF NOT EXISTS market_attributions (
    user_id TEXT NOT NULL,
    resource_type TEXT NOT NULL,
    resource_name TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, resource_type, resource_name)
);
"""


def get_db() -> sqlite3.Connection:
    global _conn
    if _conn is None:
        path = Path(config.db_path)
        path.parent.mkdir(parents=True, exist_ok=True)
        _conn = sqlite3.connect(str(path), check_same_thread=False)
        _conn.row_factory = sqlite3.Row
        _conn.execute("PRAGMA journal_mode=WAL")
        _conn.execute("PRAGMA busy_timeout=5000")
        _conn.executescript(SCHEMA)
        _conn.commit()
    return _conn


def query(sql: str, params: tuple = ()) -> list[sqlite3.Row]:
    with _lock:
        return get_db().execute(sql, params).fetchall()


def query_one(sql: str, params: tuple = ()) -> sqlite3.Row | None:
    with _lock:
        return get_db().execute(sql, params).fetchone()


def execute(sql: str, params: tuple = ()) -> None:
    change(sql, params)


def change(sql: str, params: tuple = ()) -> int:
    with _lock:
        conn = get_db()
        with conn:
            return conn.execute(sql, params).rowcount


@contextmanager
def transaction():
    with _lock:
        conn = get_db()
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            yield conn


def rotate_refresh_token(old_hash: str, new_hash: str, user_id: str, expires_at: int) -> bool:
    with _lock:
        conn = get_db()
        cursor = conn.execute(
            "UPDATE refresh_tokens SET revoked = 1 WHERE token_hash = ? AND revoked = 0",
            (old_hash,),
        )
        if cursor.rowcount == 0:
            conn.rollback()
            return False
        conn.execute(
            "INSERT INTO refresh_tokens (token_hash, user_id, expires_at, created_at)"
            " VALUES (?, ?, ?, ?)",
            (new_hash, user_id, expires_at, int(time.time())),
        )
        conn.commit()
        return True
