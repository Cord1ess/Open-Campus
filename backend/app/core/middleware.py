"""Pure-ASGI middleware: request size limit, answers to unexpected errors, security
headers, compression."""
from __future__ import annotations

import logging

from starlette.datastructures import Headers, MutableHeaders
from starlette.exceptions import HTTPException
from starlette.middleware.gzip import GZipMiddleware
from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send


log = logging.getLogger("open_campus")


class BodyLimitMiddleware:
    """Answers 413 to a request body over `max_bytes`, before it is held in memory:
    at once when Content-Length says so, else as soon as the streamed bytes exceed
    it (the exception surfaces where the app reads the body)."""

    def __init__(self, app: ASGIApp, max_bytes: int) -> None:
        self.app = app
        self.max_bytes = max_bytes

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        declared = Headers(scope=scope).get("content-length", "")
        if declared.isdecimal() and int(declared) > self.max_bytes:
            response = JSONResponse({"detail": "Request body too large."}, 413)
            await response(scope, receive, send)
            return

        received = 0

        async def limited_receive() -> Message:
            nonlocal received
            message = await receive()
            received += len(message.get("body", b""))
            if received > self.max_bytes:
                raise HTTPException(413, "Request body too large.")
            return message

        await self.app(scope, limited_receive, send)


class ErrorAnswerMiddleware:
    """Answers 500 to whatever nobody handled. It runs inside CORS, so that a browser
    shows the app the answer; Starlette's own 500 is sent outside of it."""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        started = False

        async def watched_send(message: Message) -> None:
            nonlocal started
            started = True
            await send(message)

        try:
            await self.app(scope, receive, watched_send)
        except Exception:
            log.exception("unexpected error")
            if not started:
                response = JSONResponse(
                    {"detail": "Something went wrong. Please try again."}, 500)
                await response(scope, receive, send)


class SecurityHeadersMiddleware:
    """Adds the security headers every response carries, and forbids any cache from
    keeping responses that belong to one student."""

    _HEADERS = {
        "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "no-referrer",
        "Strict-Transport-Security": "max-age=31536000",
    }
    _PRIVATE = ("/auth/", "/student/")

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        async def send_with_headers(message: Message) -> None:
            if message["type"] == "http.response.start":
                headers = MutableHeaders(scope=message)
                headers.update(self._HEADERS)
                if scope["path"].startswith(self._PRIVATE):
                    headers["Cache-Control"] = "no-store"
            await send(message)

        await self.app(scope, receive, send_with_headers)


class SelectiveGZipMiddleware(GZipMiddleware):
    """GZipMiddleware that leaves some paths alone. (Responses that already have a
    Content-Encoding, like the section catalog, pass through untouched.)"""

    # /auth: a body that carries a token must not be compressed next to anything the
    # client controls. The avatar: photos are compressed already.
    _SKIP = ("/auth/", "/student/avatar")

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http" and scope["path"].startswith(self._SKIP):
            await self.app(scope, receive, send)
        else:
            await super().__call__(scope, receive, send)
