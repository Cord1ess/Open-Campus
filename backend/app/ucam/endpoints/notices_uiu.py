"""UIU's public notice board, newest first. No login."""
from __future__ import annotations

import re
from datetime import datetime, timezone

from app.schemas.calendar import UiuNotice, UiuNoticesResponse
from app.ucam.html import parse, web_url
from app.ucam.http import fetch, public_client

NOTICE_URL = "https://www.uiu.ac.bd/notice/"
_PAGE_RE = re.compile(r"/notice/page/(\d+)")
_WS_RE = re.compile(r"\s+")
# Far more than UIU puts on one page; bounds the work on a broken one.
_MAX_NOTICES = 60


def _clean(text: str) -> str:
    return _WS_RE.sub(" ", text).strip()


def parse_notices(html: str, *, page: int) -> UiuNoticesResponse:
    """The notices of one page, and how many pages there are."""
    tree = parse(html)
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

    total = page
    for a in tree.css("a"):
        href = a.attributes.get("href") or ""
        m = _PAGE_RE.search(href)
        if m:
            total = max(total, int(m.group(1)))
    return UiuNoticesResponse(notices=notices, page=page, total_pages=total)


async def fetch_notices(page: int) -> UiuNoticesResponse:
    """Fetch one page of notices."""
    url = NOTICE_URL if page == 1 else f"{NOTICE_URL}page/{page}/"
    resp = await fetch(public_client(), "GET", url)
    resp.raise_for_status()
    result = parse_notices(resp.text, page=page)
    if not result.notices:  # a maintenance page or a new layout
        raise ValueError("no notices found on the page")
    result.fetched_at = datetime.now(timezone.utc).isoformat()
    return result
