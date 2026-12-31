from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles

from . import auth_desktop, artifacts, computers, market, market_pages, market_publish, mobile_releases, server_sign_in, share, web_account
from .auth_desktop import AuthError

app = FastAPI(title="Bot Cloud", docs_url=None, redoc_url=None, openapi_url=None)

app.include_router(web_account.router)
app.include_router(auth_desktop.router)
app.include_router(computers.router)
app.include_router(mobile_releases.router)
app.include_router(server_sign_in.router)
app.include_router(artifacts.router)
app.include_router(share.router)
app.include_router(market.router)
app.include_router(market_pages.router)
app.include_router(market_publish.router)

assets = Path(__file__).resolve().parent.parent / "web" / "assets"
if assets.is_dir():
    app.mount("/assets", StaticFiles(directory=assets), name="assets")


@app.middleware("http")
async def protect_account_responses(request: Request, call_next):
    response = await call_next(request)
    if request.url.path.startswith((
        "/v1/desktop/auth/", "/v1/computers", "/v1/mobile/", "/v1/server-sign-in/", "/v1/market/publish/",
    )):
        response.headers["Cache-Control"] = "no-store"
        response.headers["Referrer-Policy"] = "no-referrer"
    return response


@app.exception_handler(AuthError)
def auth_error_handler(request: Request, exc: AuthError) -> JSONResponse:
    return JSONResponse({"error": exc.code}, status_code=401)


@app.get("/healthz")
def healthz() -> dict:
    return {"ok": True}
