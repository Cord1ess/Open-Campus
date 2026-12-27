"""Finds the address of a page for a session, with as few requests as possible.

What has been found is remembered for as long as the session lives. Only pages that lead
to others are opened on the way: following any other link can end the session.
"""
from __future__ import annotations

import logging
import re
import time
from urllib.parse import urljoin, urlparse

from app.config import settings
from app.ucam.html import web_url
from app.ucam.http import BlockedRequest, ResponseTooLarge
from app.ucam.session import (
    UcamError,
    UcamSession,
    UcamSessionExpired,
    UcamStatusError,
    ucam_request,
)

log = logging.getLogger("open_campus.ucam")

_LINK_RE = re.compile(r'href="([^"]*\.aspx\?mmi=[0-9a-fA-F]+)"', re.IGNORECASE)

# How far to search.
_MAX_DEPTH = 2

# How long to remember that a page wasn't found.
_MISSING_TTL_SECONDS = 5 * 60

# With this many pages not answering, the portal is down: stop searching.
_MAX_UNREACHABLE = 2

_HUB_ENDING = "home.aspx"

# Where to look first.
_HUB_SECTION = {
    "student": "registration", "scheduler": "registration", "result": "gradesheetadmin"}

# Pages whose address can be told without a search. If it turns out wrong, search after all.
_REGISTRATION = "/registration/registrationhome.aspx"
_SHORTCUTS = {
    "/bill/studentgeneralbillv2.aspx": "/bill/billhome.aspx",
    "/registration/preadvising.aspx": _REGISTRATION,
    "/student/studentcoursehistory.aspx": _REGISTRATION,
    "/result/itemwisedetailsmarksforstudentv2.aspx": "/gradesheetadmin/gradesheethome.aspx",
}
_MAX_SHORTCUT_FAILURES = 3
_SHORTCUT_BREAK_SECONDS = 10 * 60
class _WrongPage(UcamError):
    """Something else came back than the page that was asked for."""


_shortcut_failures = 0  # in a row, each of another session
_shortcut_failed_at = 0.0


def _shortcuts_work() -> bool:
    return (_shortcut_failures < _MAX_SHORTCUT_FAILURES
            or time.monotonic() - _shortcut_failed_at > _SHORTCUT_BREAK_SECONDS)


def _path(url: str) -> str:
    return urlparse(url).path.lower()


def _section(path: str) -> str:
    return path.split("/")[1]


def _is_hub(key: str) -> bool:
    return key.partition("?")[0].endswith(_HUB_ENDING)


def record_links(session: UcamSession, html: str, page_url: str, *, depth: int = 0) -> None:
    """Remember the links on a page and mark it as visited."""
    _record(session, html, page_url, key=_path(page_url), depth=depth)


def _record(session: UcamSession, html: str, page_url: str, *, key: str, depth: int) -> None:
    nav = session.nav
    nav.visited.add(key)
    host = urlparse(settings.ucam_base_url).netloc
    for href in _LINK_RE.findall(html):
        url = web_url(page_url, href.replace("&amp;", "&"))
        if url is None or urlparse(url).netloc != host:
            continue
        found = _path(url)
        if depth == 0 and _is_hub(found) and nav.urls.get(found, url) != url:
            found += f"?{urlparse(url).query}"  # a second address of the same page
        nav.urls.setdefault(found, url)
        nav.depth.setdefault(found, depth + 1)


async def _visit(session: UcamSession, key: str, url: str, *, depth: int) -> None:
    resp = await ucam_request(session, "GET", url)
    _record(session, resp.text, url, key=key, depth=depth)


async def _visit_home(session: UcamSession) -> None:
    await _visit(session, _path(session.landing_url), session.landing_url, depth=0)


async def resolve_page_url(session: UcamSession, page_path: str) -> str | None:
    """The address of `page_path`, or None if there is none for this student.

    Raises if the search couldn't be completed, so a hiccup is never mistaken for
    "no such page"."""
    target = page_path.lower()
    nav = session.nav
    async with nav.lock:
        missing_at = nav.missing_at.get(target)
        if missing_at is not None and time.monotonic() - missing_at < _MISSING_TTL_SECONDS:
            return None
        if missing_at is not None:
            # Look again from scratch: the page may only have been missing for a while.
            del nav.missing_at[target]
            nav.visited.clear()
        if target not in nav.urls and not nav.visited:
            await _visit_home(session)

        if target not in nav.urls and not nav.shortcut_failed and _shortcuts_work():
            if hub := nav.urls.get(_SHORTCUTS.get(target, "")):
                nav.shortcuts.add(target)
                nav.urls[target] = urljoin(hub, f"{page_path}?{urlparse(hub).query}")

        section = _HUB_SECTION.get(_section(target), _section(target))
        failure: UcamError | None = None
        unreachable = 0
        failed: set[str] = set()
        bounced: set[str] = set()
        session_confirmed = False
        while target not in nav.urls:
            candidates = [
                p for p, depth in nav.depth.items()
                if _is_hub(p) and depth <= _MAX_DEPTH
                and p not in nav.visited and p not in failed
            ]
            if not candidates:
                if failure is not None:
                    raise failure
                nav.missing_at[target] = time.monotonic()
                return None
            # Nearest first.
            path = min(candidates, key=lambda p: (nav.depth[p], _section(p) != section))
            try:
                await _visit(session, path, nav.urls[path], depth=nav.depth[path])
            except UcamSessionExpired:
                # Either the session has ended, or only this page can't be opened. The home page
                # tells which: it raises if the session has ended.
                if not session_confirmed:
                    await _visit_home(session)
                    session_confirmed = True
                # Once may be a hiccup.
                (nav.visited if path in bounced else bounced).add(path)
            except UcamStatusError as exc:
                log.warning("menu page unavailable: %s", exc)
                if exc.status_code >= 500:
                    failure = exc
                    failed.add(path)
                else:
                    nav.visited.add(path)
            except UcamError as exc:
                log.warning("menu page unusable: %s", exc)
                if isinstance(exc.__cause__, (BlockedRequest, ResponseTooLarge)):
                    nav.visited.add(path)  # it won't be any different next time
                    continue
                failure = exc
                failed.add(path)
                unreachable += 1
                if unreachable >= _MAX_UNREACHABLE:
                    raise
        return nav.urls[target]


async def page_url(session: UcamSession, page_path: str) -> str:
    """The address to use for `page_path`, also where none was found."""
    return await resolve_page_url(session, page_path) or urljoin(
        settings.ucam_base_url, page_path
    )


async def fetch_page(
    session: UcamSession, page_path: str, *, landmark: str = ""
) -> str:
    """Fetch a page.

    `landmark` is part of every such page. An answer without it is an error: the app
    would keep the empty answer in place of what it has."""
    global _shortcut_failures, _shortcut_failed_at
    nav, target = session.nav, page_path.lower()
    url = await page_url(session, page_path)
    if target not in nav.shortcuts:
        return await _fetch_page(session, url, landmark if target in nav.urls else "")
    try:
        html = await _fetch_page(session, url, landmark)
    except (UcamSessionExpired, UcamStatusError, _WrongPage) as exc:
        # The address may have been wrong. The search tells.
        refused = isinstance(exc, UcamSessionExpired) or (
            isinstance(exc, UcamStatusError) and exc.status_code < 500)
        if refused and not (session.closed or nav.shortcut_failed):
            _shortcut_failures += 1  # one session counts once
            _shortcut_failed_at = time.monotonic()
        nav.shortcut_failed = True
        if target in nav.shortcuts:  # else a request beside this one did it
            nav.shortcuts.discard(target)
            nav.urls.pop(target, None)
        return await fetch_page(session, page_path, landmark=landmark)
    if target in nav.shortcuts:
        nav.shortcuts.discard(target)
        _shortcut_failures = 0
    return html


async def _fetch_page(session: UcamSession, url: str, landmark: str) -> str:
    resp = await ucam_request(
        session, "GET", url, headers={"Referer": session.landing_url})
    if landmark not in resp.text:
        raise _WrongPage(f"{_path(url)} came without its content")
    return resp.text
