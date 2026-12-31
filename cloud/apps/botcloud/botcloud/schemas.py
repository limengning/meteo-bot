import time


def now_ms() -> int:
    return int(time.time() * 1000)


def org_id() -> str:
    return "main"


def cloud_summary(user: dict) -> dict:
    from .security import cloud_profile_id

    return {
        "cloudProfileId": cloud_profile_id(user),
        "userId": user["id"],
        "email": user["email"],
        "displayName": user["display_name"] or user["email"].split("@")[0],
        "activeOrgId": org_id(),
        "activeOrgName": None,
        "linkedAt": int(user["created_at"]),
    }


def organizations() -> list[dict]:
    return [{"orgId": org_id(), "name": None, "role": "owner"}]


def capabilities() -> dict:
    from .security import relay_signing_available

    flags: dict = {}
    if relay_signing_available():
        flags["relay.use"] = True
        flags["mobile.signInWithPass"] = True
    return {"flags": flags, "refreshedAt": now_ms()}


def session_payload(user: dict, refresh_token: str) -> dict:
    from .config import config
    from .security import issue_access_token

    return {
        "accessToken": issue_access_token(user),
        "refreshToken": refresh_token,
        "expiresAt": int(time.time() * 1000) + config.access_token_ttl_s * 1000,
        "cloud": cloud_summary(user),
        "organizations": organizations(),
        "capabilities": capabilities(),
    }


def artifact_metadata(row) -> dict:
    return {
        "version": 1,
        "slug": row["slug"],
        "title": row["title"],
        "originalFileName": row["file_name"],
        "sourceContentType": row["content_type"],
        "renderedContentType": "text/html",
        "createdAt": row["created_at"],
        "updatedAt": row["updated_at"],
        "expiresAt": row["expires_at"],
        "byteSize": row["byte_size"],
        "deletedAt": row["deleted_at"],
    }


def artifact_item(row) -> dict:
    from .config import config

    return {
        "artifact": artifact_metadata(row),
        "shareUrl": f"{config.base_url}/s/{row['slug']}",
    }
