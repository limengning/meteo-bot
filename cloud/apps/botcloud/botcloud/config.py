import json
import os
import secrets
from pathlib import Path

CONFIG_CANDIDATES = [
    os.environ.get("BOTCLOUD_CONFIG"),
    "config.json",
    "/opt/bot-cloud/config.json",
]


class Config:
    def __init__(self, data: dict, path: str | None):
        self.path = path
        self.base_url: str = data.get("baseUrl", "http://127.0.0.1:8710").rstrip("/")
        self.site_name: str = data.get("siteName", "Bot Cloud")
        self.client_id: str = data.get("clientId", "orca-desktop")
        self.secret: str = data.get("secret") or secrets.token_urlsafe(48)
        self.db_path: str = data.get("dbPath", "data/botcloud.db")
        self.host: str = data.get("host", "127.0.0.1")
        self.port: int = int(data.get("port", 8710))
        self.artifact_ttl_days: int = int(data.get("artifactTtlDays", 90))
        self.access_token_ttl_s: int = int(data.get("accessTokenTtlSeconds", 3600))
        self.refresh_token_ttl_s: int = int(data.get("refreshTokenTtlSeconds", 30 * 86400))
        self.code_ttl_s: int = int(data.get("codeTtlSeconds", 600))
        self.nacos_server_url: str = data.get("nacosServerUrl", "http://127.0.0.1:8848")
        self.nacos_console_url: str = data.get("nacosConsoleUrl", "http://127.0.0.1:8080")
        self.nacos_username: str = data.get("nacosUsername", "nacos")
        self.nacos_password: str = data.get("nacosPassword", "")
        self.nacos_namespace: str = data.get("nacosNamespace", "public")
        self.market_max_package_bytes: int = int(data.get("marketMaxPackageBytes", 20 * 1024 * 1024))
        self.relay_signing_key_path: str = str(data.get("relaySigningKeyPath", ""))
        self.relay_issuer: str = str(data.get("relayIssuer", "")).rstrip("/") or self.base_url
        self.relay_token_ttl_s: int = int(data.get("relayTokenTtlSeconds", 300))
        self.mobile_releases: dict = data.get("mobileReleases") or {}
        self.ephemeral_secret: bool = not data.get("secret")


def load_config() -> Config:
    for candidate in CONFIG_CANDIDATES:
        if not candidate:
            continue
        path = Path(candidate)
        if path.is_file():
            return Config(json.loads(path.read_text(encoding="utf-8")), str(path))
    return Config({}, None)


config = load_config()

if config.ephemeral_secret:
    print("WARNING: no secret in config.json; tokens will not survive restart")
