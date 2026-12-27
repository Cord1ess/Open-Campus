"""A live UCAM session and the single path every authenticated request takes.

`ucam_request` is the only place that talks to UCAM on behalf of a logged-in
student: it applies the per-user pacing and decides whether a response means
"fine", "session expired" or "portal trouble", so no endpoint can mistake the
login page for an empty data page.
"""
from __future__ import annotations

import asyncio
import logging
import random
import re
import time
from contextlib import asynccontextmanager
from dataclasses import dataclass, field
from urllib.parse import urlparse

import httpx

from app.config import settings
from app.schemas.student import HomeSummary, Term
from app.ucam import http

log = logging.getLogger("open_campus.ucam")

FIELD_USERNAME = "logMain$UserName"

# Requests of one session waiting for their turn. The app never has this many.
_MAX_QUEUED = 30

# How long one waits for that. The app has given up by then (after 60 s), and work
# that nobody reads would only hold up what it asks for next.
_MAX_WAIT_SECONDS = 50


class UcamError(Exception):
    """UCAM couldn't be reached or answered with something unusable."""


class UcamStatusError(UcamError):
    """UCAM answered with an HTTP error status (and it isn't a session expiry)."""

    def __init__(self, message: str, status_code: int) -> None:
        super().__init__(message)
        self.status_code = status_code


class UcamUnknownOption(UcamError):
    """The requested dropdown value isn't one UCAM offers this student."""


class UcamLoginError(UcamError):
    """UCAM rejected the credentials."""


class UcamSessionExpired(UcamError):
    """A previously-authenticated session is no longer valid; re-login needed."""


@dataclass
class NavState:
    """What this session has learned about UCAM's menu (see navigator.py). Keys
    are lower-cased page paths, with the query where a path has a second address."""

    urls: dict[str, str] = field(default_factory=dict)  # path -> mmi-tokenized URL
    depth: dict[str, int] = field(default_factory=dict)  # link hops from the home page
    visited: set[str] = field(default_factory=set)
    shortcuts: set[str] = field(default_factory=set)  # in `urls`, but not proven right yet
    shortcut_failed: bool = False
    missing_at: dict[str, float] = field(default_factory=dict)
    lock: asyncio.Lock = field(default_factory=asyncio.Lock)


@dataclass
class MarksState:
    """What has been read from the marks page so far (see endpoints/marks.py).
    Courses are identified by their section number."""

    form: dict[str, str] | None = None  # the page's form, to post back from
    trimesters: set[str] = field(default_factory=set)  # the values it offers
    courses: dict[str, list[tuple[str, str]]] = field(default_factory=dict)
    lock: asyncio.Lock = field(default_factory=asyncio.Lock)


@dataclass
class UcamSession:
    """An authenticated UCAM session for a single student.

    The password is NOT held: once login succeeds only the client's cookies
    matter. `roll` is read from the authenticated landing page and is the trusted
    identity for all data calls, never a client-supplied value.
    """

    client: httpx.AsyncClient
    roll: str
    landing_url: str
    closed: bool = False

    # Read off the home page whenever it is fetched (see endpoints/home.py).
    program_id: int | None = None
    photo_url: str | None = None
    current_term: Term | None = None
    landing_home: HomeSummary | None = field(default=None, repr=False)
    landed_at: float = field(default_factory=time.monotonic)

    nav: NavState = field(default_factory=NavState, repr=False)
    marks: MarksState = field(default_factory=MarksState, repr=False)
    # Answers on their way before the app has asked for them (see head_start.py).
    early: dict[str, asyncio.Task] = field(default_factory=dict, repr=False)
    early_end: asyncio.TimerHandle | None = field(default=None, repr=False)

    _lock: asyncio.Lock = field(default_factory=asyncio.Lock, repr=False)
    _last_request_at: float = field(default=0.0, repr=False)
    _queued: int = field(default=0, repr=False)

    @asynccontextmanager
    async def pacing(self):
        """Hold the session's turn for one UCAM request: requests are serialized
        and spaced at least `per_user_min_interval_seconds` apart (plus jitter),
        however many the app fires at once."""
        if self._queued >= _MAX_QUEUED:
            raise UcamError("too many requests at once for one session")
        self._queued += 1
        try:
            try:
                await asyncio.wait_for(self._lock.acquire(), _MAX_WAIT_SECONDS)
            except TimeoutError:
                raise UcamError("UCAM is too slow for what was asked before") from None
            try:
                await self._wait_for_turn()
                self.check_open()  # may be logged out or evicted by now
                yield
            finally:
                self._lock.release()
        finally:
            self._queued -= 1

    def check_open(self) -> None:
        if self.closed:
            raise UcamSessionExpired("session was closed")

    async def _wait_for_turn(self) -> None:
        if self.closed:
            return
        min_gap = settings.per_user_min_interval_seconds
        target = min_gap * (1 + 0.4 * random.random())
        now = time.monotonic()
        elapsed = now - self._last_request_at
        if self._last_request_at and elapsed < target:
            await asyncio.sleep(target - elapsed)
        self._last_request_at = time.monotonic()

    def drop_early(self) -> None:
        if self.early_end is not None:
            self.early_end.cancel()  # it would keep a closed session in memory
            self.early_end = None
        for task in self.early.values():
            task.cancel()
        self.early.clear()

    async def aclose(self) -> None:
        self.closed = True
        self.drop_early()
        await self.client.aclose()


# The ID of whoever is signed in, in the header of nearly every UCAM page.
_HEADER_ID_RE = re.compile(r'lbtnUserName"[^>]{0,500}>\s{0,50}(\d{6,})\b')


def check_owner(session: UcamSession, shown: str | None) -> None:
    """End the session if a page names another student than the one it belongs to:
    nothing on that page, or on any later one, may be shown."""
    if shown is not None and shown != session.roll:
        log.error("UCAM answered with another student's page")
        session.closed = True
        raise UcamSessionExpired("the page belongs to another student")


def looks_like_login_page(text: str) -> bool:
    return 'name="frmLogIn"' in text or f'name="{FIELD_USERNAME}"' in text


def is_login_url(url: str) -> bool:
    """True if the URL's path is the login page (not merely a 'login' substring,
    which legitimate URLs carry in their query string)."""
    return urlparse(url).path.lower().endswith("login.aspx")


def _text(resp: httpx.Response) -> str:
    """The text of the answer; nothing for a photo."""
    is_image = resp.headers.get("content-type", "").startswith("image/")
    return "" if is_image else resp.text


async def _fetch(session: UcamSession, method: str, url: str, **kwargs):
    """http.fetch(), once more if UCAM hung up on the kept-open connection just as it
    was being used. Safe to repeat: these requests only ever read."""
    try:
        return await http.fetch(session.client, method, url, **kwargs)
    except (httpx.RemoteProtocolError, httpx.ReadError, httpx.WriteError):
        session.check_open()
        return await http.fetch(session.client, method, url, **kwargs)


async def ucam_request(
    session: UcamSession, method: str, url: str, *, label: str | None = None, **kwargs
) -> httpx.Response:
    """Send one paced request on the student's session and return a good response.
    `kwargs` go to http.fetch(). `label` names it in errors instead of the path.

    Raises UcamSessionExpired ONLY on positive evidence the session is dead
    (401/403, or the login page came back). Anything else that isn't usable is a
    transient UcamError: calling a hiccup an expiry would throw an active user
    into a false re-login prompt.
    """
    # Never put the full URL in an error (it is logged): it carries nav tokens.
    what = f"{method} {label or urlparse(url).path}"
    try:
        async with session.pacing():
            resp = await _fetch(session, method, url, **kwargs)
    except (httpx.HTTPError, httpx.InvalidURL) as exc:
        session.check_open()  # closing it breaks off the request that is running
        raise UcamError(f"{what} failed: {type(exc).__name__}") from exc
    except RuntimeError:  # httpx: "the client has been closed"
        session.check_open()
        raise

    status = resp.status_code
    if status >= 500:
        raise UcamStatusError(f"{what} returned HTTP {status}", status)
    text = _text(resp)
    if status in (401, 403) or is_login_url(str(resp.url)) or looks_like_login_page(text):
        raise UcamSessionExpired(f"{what}: session expired (HTTP {status})")
    if status >= 400:
        raise UcamStatusError(f"{what} returned HTTP {status}", status)
    if named := _HEADER_ID_RE.search(text):
        check_owner(session, named.group(1))
    return resp
