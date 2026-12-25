"""Response compression."""
from __future__ import annotations

from starlette.middleware.gzip import GZipMiddleware
from starlette.types import Receive, Scope, Send

# /auth: a body that carries a token must not be compressed next to anything the
# client controls. The avatar: photos are compressed already.
_SKIP = ("/auth/", "/student/avatar")


class SelectiveGZipMiddleware(GZipMiddleware):
    """GZipMiddleware that leaves some paths alone. (Responses that already have a
    Content-Encoding, like the section catalog, pass through untouched.)"""

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http" and scope["path"].startswith(_SKIP):
            await self.app(scope, receive, send)
        else:
            await super().__call__(scope, receive, send)
