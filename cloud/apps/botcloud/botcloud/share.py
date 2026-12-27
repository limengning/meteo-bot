from fastapi import APIRouter
from fastapi.responses import HTMLResponse, Response

from . import db, pages

router = APIRouter()

SHARE_SECURITY_HEADERS = {
    "Content-Security-Policy": "sandbox",
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
}


@router.get("/s/{slug}")
def share_page(slug: str):
    row = db.query_one(
        "SELECT rendered_html, content_type FROM artifacts WHERE slug = ? AND deleted_at IS NULL",
        (slug,),
    )
    if not row:
        return HTMLResponse(pages.share_not_found(), status_code=404)
    return Response(
        content=row["rendered_html"],
        media_type="text/html",
        headers=SHARE_SECURITY_HEADERS,
    )
