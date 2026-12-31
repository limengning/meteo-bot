import re
from urllib.parse import urlsplit

from fastapi import APIRouter
from fastapi.responses import HTMLResponse, RedirectResponse

from . import pages
from .config import config

router = APIRouter(prefix="/v1/mobile")
PLATFORMS = {"android", "harmony", "ios"}
VERSION = re.compile(r"\d{1,9}\.\d{1,9}\.\d{1,9}")


def release_for(platform: str, channel: str) -> dict | None:
    if platform not in PLATFORMS or channel not in {"default", "play"} or channel == "play" and platform != "android":
        return None
    key = "androidPlay" if channel == "play" else platform
    release = config.mobile_releases.get(key)
    if not isinstance(release, dict):
        return None
    version, url = release.get("version"), release.get("url")
    if not isinstance(version, str) or not VERSION.fullmatch(version) or not isinstance(url, str):
        return None
    if re.search(r"[\s\\]", url):
        return None
    try:
        target = urlsplit(url)
    except ValueError:
        return None
    if target.scheme != "https" or not target.hostname or target.username or target.password:
        return None
    first_party = target.netloc == urlsplit(config.base_url).netloc and target.path.startswith("/downloads/")
    if platform == "ios":
        allowed = target.netloc == "apps.apple.com" or first_party
    elif channel == "play":
        allowed = target.netloc == "play.google.com" and target.path == "/store/apps/details"
    else:
        allowed = first_party
    return {"version": version, "url": url} if allowed else None


@router.get("/updates/{platform}")
def mobile_update(platform: str, channel: str = "default"):
    release = release_for(platform, channel)
    return {"update": {"version": release["version"]} if release else None}


@router.get("/downloads/{platform}")
def mobile_download(platform: str, channel: str = "default"):
    release = release_for(platform, channel)
    if not release:
        return HTMLResponse(pages.error_page("安装包暂未发布", "此平台或渠道的 imeteo 安装包尚未上线。"), status_code=404)
    return RedirectResponse(release["url"], status_code=302)
