"""UCAM page navigator: resolves an .aspx page to its live, mmi-tokenized URL.

UCAM pages are reached with an `mmi=<hex>` token in the query string; a bare GET
of e.g. /Student/StudentCourseHistory.aspx returns an empty shell. The tokens are
handed out by the menu links: the home page links to section hubs (BillHome,
RegistrationHome, ...) and each hub links to its leaf pages. So we find a page by
opening hubs breadth-first, remembering per session every link seen and every page
visited, which means no menu page is fetched twice.

Two menu entries can share one hub page and differ in the token alone ("Registration"
and "Scheduler" do), each listing its own pages. The home page has them both.

A leaf page carries its hub's token, so the pages in _SHORTCUTS are opened without
visiting their hub first. If UCAM turns such an address down the page is found the long
way, and after a few times in a row (a wrong token also ends the session) shortcuts are
left alone for a while.

Only hubs are opened. Other pages repeat their hub's links at best, and the links on
"Trusted Devices" all carry one wrong token, with which UCAM ends the session.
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

# href="...SomePage.aspx?mmi=abc123": internal links carrying a nav token.
_LINK_RE = re.compile(r'href="([^"]*\.aspx\?mmi=[0-9a-fA-F]+)"', re.IGNORECASE)

# Pages up to this many links away from the home page are opened while searching.
_MAX_DEPTH = 2

# How long to remember that the menu doesn't offer a page, before looking again.
_MISSING_TTL_SECONDS = 5 * 60

# With this many menu pages not answering, the portal is down: stop searching.
_MAX_UNREACHABLE = 2

# Every page of UCAM's menu that links to others is named like this.
_HUB_ENDING = "home.aspx"

# Section of a page -> section of the hub that links to it, where they differ.
_HUB_SECTION = {
    "student": "registration", "scheduler": "registration", "result": "gradesheetadmin"}

# Page -> the hub it belongs to. Not the weekly routine: its hub's address is in the
# menu twice, and only the links on it tell which token is the right one.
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
    """Remember the menu links on a page (`depth` = its hops from the home page)
    and mark the page as visited."""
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
            found += f"?{urlparse(url).query}"  # another menu entry on the same page
        nav.urls.setdefault(found, url)
        nav.depth.setdefault(found, depth + 1)


async def _visit(session: UcamSession, key: str, url: str, *, depth: int) -> None:
    resp = await ucam_request(session, "GET", url)
    _record(session, resp.text, url, key=key, depth=depth)


async def _visit_home(session: UcamSession) -> None:
    await _visit(session, _path(session.landing_url), session.landing_url, depth=0)


async def resolve_page_url(session: UcamSession, page_path: str) -> str | None:
    """The live URL for `page_path`, or None if the menu doesn't offer it.

    Raises if the search couldn't be completed, so a portal hiccup is never
    mistaken for "no such page"."""
    target = page_path.lower()
    nav = session.nav
    async with nav.lock:
        missing_at = nav.missing_at.get(target)
        if missing_at is not None and time.monotonic() - missing_at < _MISSING_TTL_SECONDS:
            return None
        if missing_at is not None:
            # Look again from scratch: a page may have been temporarily without its
            # links (a maintenance notice) when it was visited.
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
            # Nearest first; within a level, the hub of the page's section first.
            path = min(candidates, key=lambda p: (nav.depth[p], _section(p) != section))
            try:
                await _visit(session, path, nav.urls[path], depth=nav.depth[path])
            except UcamSessionExpired:
                # Either the session died, or this student may not open this one
                # page. The home page tells which: it raises if the session is dead.
                if not session_confirmed:
                    await _visit_home(session)
                    session_confirmed = True
                # UCAM also shows its login page now and then for no reason, so once
                # is not enough.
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
    """The URL to use for `page_path`. If the menu doesn't offer the page, this is
    the bare URL, which UCAM answers with an empty shell."""
    return await resolve_page_url(session, page_path) or urljoin(
        settings.ucam_base_url, page_path
    )


async def fetch_page(
    session: UcamSession, page_path: str, *, landmark: str = ""
) -> str:
    """Fetch a UCAM data page's HTML through its live mmi-tokenized URL.

    `landmark` is part of every such page. Where the menu offers the page but the
    answer lacks it (a maintenance notice, a redirect), that is an error: the app
    would keep the empty answer in place of what it has."""
    global _shortcut_failures, _shortcut_failed_at
    nav, target = session.nav, page_path.lower()
    url = await page_url(session, page_path)
    if target not in nav.shortcuts:
        return await _fetch_page(session, url, landmark if target in nav.urls else "")
    try:
        html = await _fetch_page(session, url, landmark)
    except (UcamSessionExpired, UcamStatusError, _WrongPage) as exc:
        # The address may have been wrong. The long way tells.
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
