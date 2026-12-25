"""Public UIU notices scraper.

UIU publishes all notices as plain HTML on a PUBLIC page (no login):
https://www.uiu.ac.bd/notice/  with pagination at /notice/page/N/. Newest first.

Each notice on the LIST page is:
    <div class="notice">
      <div class="details">
        <div class="date-container"><span class="date">June 30, 2026</span></div>
        <div class="title"><a href="...">Notice title</a></div>
      </div>
    </div>

The list page carries only title + date + link (the body/attachments live on each
notice's own page). So this scraper returns those three fields per notice plus the
total page count parsed from the pagination links — enough for a paginated list
that deep-links out to the original notice.
"""
from __future__ import annotations

import re
from datetime import datetime, timezone

from selectolax.parser import HTMLParser

from app.schemas.calendar import UiuNotice, UiuNoticesResponse
from app.ucam.html import web_url
from app.ucam.http import fetch, public_client

NOTICE_URL = "https://www.uiu.ac.bd/notice/"
_PAGE_RE = re.compile(r"/notice/page/(\d+)")
_WS_RE = re.compile(r"\s+")
# Far more than UIU puts on one page; bounds the work on a broken one.
_MAX_NOTICES = 60


def _clean(text: str) -> str:
    return _WS_RE.sub(" ", text).strip()


def parse_notices(html: str, *, page: int) -> UiuNoticesResponse:
    """Parse one notice list page, including the total page count."""
    tree = HTMLParser(html)
    notices: list[UiuNotice] = []
    for node in tree.css("div.notice")[:_MAX_NOTICES]:
        link = node.css_first("div.title a")
        if link is None:
            continue
        href = web_url(NOTICE_URL, link.attributes.get("href"))
        title = _clean(link.text())
        if href is None or not title:
            continue
        date_el = node.css_first(".date-container .date") or node.css_first(".date")
        date_text = _clean(date_el.text()) if date_el is not None else None
        notices.append(UiuNotice(title=title, url=href, date_text=date_text))

    # Total pages = the highest /notice/page/N link on the page (default 1).
    total = page
    for a in tree.css("a"):
        href = a.attributes.get("href") or ""
        m = _PAGE_RE.search(href)
        if m:
            total = max(total, int(m.group(1)))
    return UiuNoticesResponse(notices=notices, page=page, total_pages=total)


async def fetch_notices(page: int) -> UiuNoticesResponse:
    """Fetch one page of notices: page 1 is /notice/, page N is /notice/page/N/."""
    url = NOTICE_URL if page == 1 else f"{NOTICE_URL}page/{page}/"
    resp = await fetch(public_client(), "GET", url)
    resp.raise_for_status()
    result = parse_notices(resp.text, page=page)
    if not result.notices:  # a maintenance page or a new layout
        raise ValueError("no notices found on the page")
    result.fetched_at = datetime.now(timezone.utc).isoformat()
    return result
