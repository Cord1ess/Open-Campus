"""ExamRoutineViewer.aspx: links to published exam routines.

UIU publishes exam routines as public Google Sheets, one per program, embedded as
iframes on this page with a text label right before each.
"""
from __future__ import annotations

import re
from urllib.parse import urlparse

from selectolax.parser import HTMLParser

from app.config import settings
from app.schemas.student import ExamRoutineLink, ExamRoutineResponse
from app.ucam.html import web_url
from app.ucam.session import UcamSession, ucam_request

_PATH = "/Student/ExamRoutineViewer.aspx"
_LABEL_RE = re.compile(
    r"(?:Tentative|Revised|Exam[_ ]?Routine|Exam Template).*", re.IGNORECASE)


async def fetch_exam_routine(session: UcamSession) -> ExamRoutineResponse:
    # Linked from UCAM's menu without an mmi token; a direct GET works.
    resp = await ucam_request(
        session, "GET", _PATH, headers={"Referer": session.landing_url})
    return parse_exam_routine(resp.text)


def _sheet_url(src: str | None) -> str | None:
    url = web_url(settings.ucam_base_url, src)
    if url is None:
        return None
    parts = urlparse(url)
    is_sheet = parts.hostname == "docs.google.com" and "/spreadsheets/" in parts.path
    return url if is_sheet else None


def parse_exam_routine(html: str) -> ExamRoutineResponse:
    tree = HTMLParser(html)
    for node in tree.css("script, style"):
        node.decompose()

    routines: dict[str, ExamRoutineLink] = {}
    text: list[str] = []  # since the previous iframe: contains the next one's label
    for node in tree.root.traverse(include_text=True) if tree.root else ():
        if node.tag == "-text":
            text.append(node.text(deep=False))
        elif node.tag == "iframe":
            between = " ".join(" ".join(text).split())
            text.clear()
            url = _sheet_url(node.attributes.get("src"))
            if url is None or url in routines:
                continue
            # Start at the first routine keyword, if any, to drop unrelated page text.
            m = _LABEL_RE.search(between)
            label = (m.group(0) if m else between)[:120].strip()
            routines[url] = ExamRoutineLink(label=label or "Exam Routine", url=url)
    return ExamRoutineResponse(routines=list(routines.values()))
