"""httpx client factories and the bounded fetch every outgoing request uses.

Building a TLS context parses the whole CA bundle, which blocks the event loop for
tens of milliseconds and holds hundreds of kilobytes. The context carries no
per-user state, so every client shares one. Clients themselves are never shared
between students: each UCAM session owns its own cookie jar.
"""
from __future__ import annotations

import asyncio

import httpx

from app.config import settings

_TLS_CONTEXT = httpx.create_ssl_context()

# UCAM closes an idle connection after about two minutes, and opening a new one takes
# as long as a page does. httpx would drop it after 5 seconds.
_KEEP_ALIVE = httpx.Limits(max_keepalive_connections=2, keepalive_expiry=90)

# UCAM and UIU pages are a few hundred kilobytes at most.
MAX_PAGE_BYTES = 5 * 1024 * 1024

# A whole answer, however slowly it trickles in. UCAM's login can take 45 seconds.
MAX_SECONDS = 90

_ACCEPT_HTML = (
    "text/html,application/xhtml+xml,application/xml;q=0.9,"
    "image/avif,image/webp,*/*;q=0.8"
)


class BlockedRequest(httpx.HTTPError):
    """A request (or redirect) was headed somewhere else than it may go."""


class ResponseTooLarge(httpx.HTTPError):
    """The decompressed body exceeded the limit."""


def is_ucam_url(url: str | httpx.URL) -> bool:
    try:
        url = httpx.URL(url)
    except httpx.InvalidURL:
        return False
    return (
        url.scheme == "https"
        and url.host == httpx.URL(settings.ucam_base_url).host
        and url.port is None  # httpx drops the default port
    )


def is_uiu_url(url: httpx.URL) -> bool:
    return url.scheme == "https" and url.port is None and (
        url.host == "uiu.ac.bd" or url.host.endswith(".uiu.ac.bd"))


def with_tls(url: str | httpx.URL) -> httpx.URL:
    """`url`, over https if it is UCAM's own plain-http address: behind a TLS proxy an
    ASP.NET site may describe itself that way. Nothing is ever sent unencrypted."""
    url = httpx.URL(url)
    secure = url.copy_with(scheme="https") if url.scheme == "http" else url
    return secure if is_ucam_url(secure) else url


def _keep_on_ucam(client: httpx.AsyncClient):
    """A hook that runs for every hop, redirects included, so neither a tampered page
    nor a redirect can point the server (and the student's cookies) at another host."""

    async def check(request: httpx.Request) -> None:
        secure = with_tls(request.url)
        if secure != request.url:
            request.url = secure
            # Secure cookies were left out of a plain-http request.
            request.headers.pop("cookie", None)
            client.cookies.set_cookie_header(request)
        if not is_ucam_url(request.url):
            raise BlockedRequest("refusing a request outside UCAM")

    return check


async def fetch(
    client: httpx.AsyncClient, method: str, url: str,
    *, max_bytes: int = MAX_PAGE_BYTES, **kwargs,
) -> httpx.Response:
    """Like client.request(), but gives up once the body exceeds `max_bytes` or the
    answer takes longer than MAX_SECONDS."""
    try:
        async with asyncio.timeout(MAX_SECONDS):
            return await _fetch(
                client, client.build_request(method, url, **kwargs), max_bytes)
    except TimeoutError:
        raise httpx.ReadTimeout("the answer took too long") from None


async def _fetch(
    client: httpx.AsyncClient, request: httpx.Request, max_bytes: int
) -> httpx.Response:
    resp = await client.send(request, stream=True)
    body = bytearray()
    try:
        # Compressed twice, a few hundred bytes can become gigabytes in one step.
        if "," in resp.headers.get("content-encoding", ""):
            raise ResponseTooLarge("compressed more than once")
        async for chunk in resp.aiter_bytes():
            body += chunk
            if len(body) > max_bytes:
                raise ResponseTooLarge(f"response over {max_bytes} bytes")
    finally:
        await resp.aclose()
        # The closed stream and `resp` refer to each other, which would keep the request
        # (at login with the password in it) until the next garbage collection.
        resp.stream = httpx.ByteStream(b"")
    # The body is decoded now, so it no longer matches these headers.
    headers = [
        (k, v) for k, v in resp.headers.multi_items()
        if k not in ("content-encoding", "content-length", "transfer-encoding")
    ]
    return httpx.Response(
        resp.status_code, headers=headers, content=bytes(body), request=resp.request)


def new_ucam_client() -> httpx.AsyncClient:
    """A client for one student's UCAM session. The headers match what the
    configured browser User-Agent would send."""
    client = httpx.AsyncClient(
        base_url=settings.ucam_base_url,
        verify=_TLS_CONTEXT,
        limits=_KEEP_ALIVE,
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
    client.event_hooks = {"request": [_keep_on_ucam(client)]}
    return client


async def _keep_on_uiu(request: httpx.Request) -> None:
    if not is_uiu_url(request.url):
        raise BlockedRequest("refusing a request outside UIU")


def is_sheets_url(url: httpx.URL) -> bool:
    return url.scheme == "https" and url.port is None and (
        url.host == "docs.google.com"
        or url.host.endswith("-sheets.googleusercontent.com"))


async def _keep_on_sheets(request: httpx.Request) -> None:
    if not is_sheets_url(request.url):
        raise BlockedRequest("refusing a request outside Google Sheets")


def new_sheets_client() -> httpx.AsyncClient:
    """A client for the exam routines UIU publishes as Google sheets."""
    return httpx.AsyncClient(
        verify=_TLS_CONTEXT,
        timeout=httpx.Timeout(15.0, connect=10.0),
        follow_redirects=True,
        max_redirects=3,
        headers={"User-Agent": settings.user_agent, "Accept": "text/csv"},
        event_hooks={"request": [_keep_on_sheets]},  # redirects included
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
            event_hooks={"request": [_keep_on_uiu]},  # redirects included
        )
    return _public_client


async def close_public_client() -> None:
    global _public_client
    if _public_client is not None:
        await _public_client.aclose()
        _public_client = None
