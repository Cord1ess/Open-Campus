"""Open Campus backend — FastAPI app entrypoint.

Mounts the routers, error handlers and middleware; exposes /health and /disclaimer.
Runs a background sweeper that evicts expired UCAM sessions, keeps itself awake on
Render, and closes all sessions on shutdown. Stateless: no database.
"""
from __future__ import annotations

import asyncio
import logging
from contextlib import asynccontextmanager, suppress

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api import (
    auth,
    calendar as calendar_api,
    catalog as catalog_api,
    errors,
    settings as settings_api,
    student,
)
from app.auth import session_store
from app.config import settings
from app.core import keep_awake, private_logs
from app.core.middleware import (
    BodyLimitMiddleware,
    ErrorAnswerMiddleware,
    SecurityHeadersMiddleware,
    SelectiveGZipMiddleware,
)
from app.ucam.http import close_public_client
from app.ucam.login import discard_prepared

logging.basicConfig(level=logging.DEBUG if settings.debug else logging.INFO)
# httpx logs every request URL at INFO, and UCAM's URLs carry students' nav tokens.
for _name in ("httpx", "httpcore"):
    logging.getLogger(_name).setLevel(logging.WARNING)
private_logs.install()
log = logging.getLogger("open_campus")

# The largest request the app sends is a login, well under a kilobyte.
_MAX_REQUEST_BYTES = 16 * 1024

DISCLAIMER = (
    "Open Campus is an independent, unofficial, open-source project. It is NOT "
    "affiliated with, endorsed by, or connected to United International University "
    "(UIU) or Edusoft Consultants Ltd. It accesses only the data a student can "
    "already see in their own UCAM account, using that student's own credentials. "
    "The server is stateless: your UCAM password and your data are never stored — "
    "everything is fetched live and forgotten."
)


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Fail-closed on unsafe production config (placeholder secret, "*" CORS, etc.).
    settings.require_production_safety()
    asyncio.get_running_loop().set_exception_handler(private_logs.background_failure)
    if settings.trust_forwarded_for is not None:
        log.warning("OC_TRUST_FORWARDED_FOR is ignored; set OC_TRUSTED_PROXY_HOPS instead")
    if not (settings.debug or settings.trusted_proxy_hops):
        log.warning("OC_TRUSTED_PROXY_HOPS is 0: per-address limits are off or shared by "
                    "everyone (README.md, \"Client addresses\")")
    tasks = [asyncio.create_task(session_store.run_sweeper())]
    if settings.render_external_url and settings.keep_awake:
        tasks.append(asyncio.create_task(keep_awake.run(settings.render_external_url)))
    try:
        yield
    finally:
        for task in tasks:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task
        await session_store.close_all()
        await discard_prepared()
        await close_public_client()


app = FastAPI(
    title="Open Campus API",
    version="2.6.0",
    description="Unofficial companion API for UIU's UCAM portal. " + DISCLAIMER,
    lifespan=lifespan,
    # The interactive docs are for local development only.
    docs_url="/docs" if settings.debug else None,
    redoc_url=None,
    openapi_url="/openapi.json" if settings.debug else None,
)

errors.register(app)

# The last one added runs first.
app.add_middleware(SelectiveGZipMiddleware, minimum_size=1024, compresslevel=6)
app.add_middleware(BodyLimitMiddleware, max_bytes=_MAX_REQUEST_BYTES)
app.add_middleware(ErrorAnswerMiddleware)
# CORS: a native app needs none. For a web build, allow only the listed origins, and
# only what the app sends. Auth is a Bearer header, not cookies: no credentials.
if settings.cors_origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=False,
        allow_methods=["GET", "POST"],
        allow_headers=["Authorization", "Content-Type"],
        expose_headers=["Retry-After"],
        max_age=7200,  # the longest Chrome honours; saves a preflight per request
    )
app.add_middleware(SecurityHeadersMiddleware)

app.include_router(auth.router)
app.include_router(settings_api.router)
app.include_router(student.router)
app.include_router(calendar_api.router)
app.include_router(catalog_api.router)


@app.get("/health", tags=["meta"])
async def health() -> dict:
    # The website is only published once its version of the server is live.
    return {"status": "ok", "version": app.version}


@app.get("/disclaimer", tags=["meta"])
async def disclaimer() -> dict:
    # Also what the app calls to see whether the server is awake.
    return {"disclaimer": DISCLAIMER}
