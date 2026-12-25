"""httpx client factories.

Building a TLS context parses the whole CA bundle, which blocks the event loop for
tens of milliseconds and holds hundreds of kilobytes. The context carries no
per-user state, so every client shares one. Clients themselves are never shared
between students: each UCAM session owns its own cookie jar.
"""
from __future__ import annotations

import httpx

from app.config import settings

_TLS_CONTEXT = httpx.create_ssl_context()

_ACCEPT_HTML = (
    "text/html,application/xhtml+xml,application/xml;q=0.9,"
    "image/avif,image/webp,*/*;q=0.8"
)


def new_ucam_client() -> httpx.AsyncClient:
    """A client for one student's UCAM session. The headers match what the
    configured browser User-Agent would send."""
    return httpx.AsyncClient(
        base_url=settings.ucam_base_url,
        verify=_TLS_CONTEXT,
        # Fail fast if UCAM is unreachable, but give a slow-but-alive UCAM time to
        # answer: its login postback can take tens of seconds under load.
        timeout=httpx.Timeout(
            connect=10.0, read=settings.ucam_timeout_seconds, write=15.0, pool=10.0,
        ),
        follow_redirects=True,
        headers={
            "User-Agent": settings.user_agent,
            "Accept": _ACCEPT_HTML,
            "Accept-Language": "en-US,en;q=0.9",
            # No "br": httpx can only decode it with an extra package installed.
            "Accept-Encoding": "gzip, deflate",
            "sec-ch-ua": '"Not/A)Brand";v="8", "Chromium";v="126", '
            '"Google Chrome";v="126"',
            "sec-ch-ua-mobile": "?0",
            "sec-ch-ua-platform": '"Windows"',
            "Sec-Fetch-Dest": "document",
            "Sec-Fetch-Mode": "navigate",
            "Sec-Fetch-Site": "same-origin",
            "Sec-Fetch-User": "?1",
            "Upgrade-Insecure-Requests": "1",
        },
    )


_public_client: httpx.AsyncClient | None = None


def public_client() -> httpx.AsyncClient:
    """The shared client for UIU's public website (no login, no student data)."""
    global _public_client
    if _public_client is None:
        _public_client = httpx.AsyncClient(
            verify=_TLS_CONTEXT,
            timeout=httpx.Timeout(30.0, connect=10.0),
            follow_redirects=True,
            headers={"User-Agent": settings.user_agent, "Accept": _ACCEPT_HTML},
        )
    return _public_client


async def close_public_client() -> None:
    global _public_client
    if _public_client is not None:
        await _public_client.aclose()
        _public_client = None
