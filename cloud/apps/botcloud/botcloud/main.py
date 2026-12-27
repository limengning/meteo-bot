from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

from . import auth_desktop, artifacts, market, market_pages, share, web_account
from .auth_desktop import AuthError

app = FastAPI(title="Bot Cloud", docs_url=None, redoc_url=None, openapi_url=None)

app.include_router(web_account.router)
app.include_router(auth_desktop.router)
app.include_router(artifacts.router)
app.include_router(share.router)
app.include_router(market.router)
app.include_router(market_pages.router)


@app.exception_handler(AuthError)
def auth_error_handler(request: Request, exc: AuthError) -> JSONResponse:
    return JSONResponse({"error": exc.code}, status_code=401)


@app.get("/healthz")
def healthz() -> dict:
    return {"ok": True}
