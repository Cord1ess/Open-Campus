"""UCAM page navigator: resolves an .aspx page to its live, mmi-tokenized URL.

UCAM pages are reached with an `mmi=<hex>` token in the query string; a bare GET
of e.g. /Student/StudentCourseHistory.aspx returns an empty shell. The tokens are
handed out by the menu links: the home page links to section hubs (BillHome,
RegistrationHome, ...) and each hub links to its leaf pages. So we find a page by
following those links breadth-first, remembering per session every link seen and
every page visited, which means no menu page is fetched twice.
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

# Links the crawl must never follow.
_NEVER_FOLLOW = ("login.aspx", "logout.aspx")


def _path(url: str) -> str:
    return urlparse(url).path.lower()


def _section(path: str) -> str:
    return path.split("/")[1]


def record_links(session: UcamSession, html: str, page_url: str, *, depth: int = 0) -> None:
    """Remember the menu links on a page (`depth` = its hops from the home page)
    and mark the page as visited."""
    nav = session.nav
    nav.visited.add(_path(page_url))
    host = urlparse(settings.ucam_base_url).netloc
    for href in _LINK_RE.findall(html):
        url = web_url(page_url, href.replace("&amp;", "&"))
        if url is None or urlparse(url).netloc != host:
            continue
        path = _path(url)
        if not path.endswith(_NEVER_FOLLOW):
            nav.urls.setdefault(path, url)
            nav.depth.setdefault(path, depth + 1)


async def _visit(session: UcamSession, url: str, *, depth: int) -> None:
    resp = await ucam_request(session, "GET", url)
    record_links(session, resp.text, url, depth=depth)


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
            await _visit(session, session.landing_url, depth=0)

        section = _section(target)
        failure: UcamError | None = None
        unreachable = 0
        failed: set[str] = set()
        session_confirmed = False
        while target not in nav.urls:
            candidates = [
                p for p, depth in nav.depth.items()
                if depth <= _MAX_DEPTH and p not in nav.visited and p not in failed
            ]
            if not candidates:
                if failure is not None:
                    raise failure
                nav.missing_at[target] = time.monotonic()
                return None
            # Nearest first; within a level, the page's own section first
            # (/Bill/BillHome.aspx for /Bill/StudentGeneralBillV2.aspx).
            path = min(candidates, key=lambda p: (nav.depth[p], _section(p) != section))
            try:
                await _visit(session, nav.urls[path], depth=nav.depth[path])
            except UcamSessionExpired:
                # Either the session died, or this student may not open this one
                # page. The home page tells which: it raises if the session is dead.
                if not session_confirmed:
                    await _visit(session, session.landing_url, depth=0)
                    session_confirmed = True
                nav.visited.add(path)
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


async def fetch_page(session: UcamSession, page_path: str) -> str:
    """Fetch a UCAM data page's HTML through its live mmi-tokenized URL."""
    resp = await ucam_request(
        session,
        "GET",
        await page_url(session, page_path),
        headers={"Referer": session.landing_url},
    )
    return resp.text
