"""ExamRoutineViewer.aspx: links to published exam routines.

UIU publishes exam routines as public Google Sheets, one per program, embedded as
iframes on this page with a text label right before each.
"""
from __future__ import annotations

import re
from html import unescape

from app.schemas.student import ExamRoutineLink, ExamRoutineResponse
from app.ucam.session import UcamSession, ucam_request

_PATH = "/Student/ExamRoutineViewer.aspx"

_SCRIPT_OR_STYLE_RE = re.compile(
    r"<(script|style)\b.*?</\1>", re.IGNORECASE | re.DOTALL)
_IFRAME_RE = re.compile(r"<iframe\b[^>]*>", re.IGNORECASE)
_SRC_RE = re.compile(r'\bsrc="([^"]+)"')
_SHEET_RE = re.compile(r"docs\.google\.com/spreadsheets/", re.IGNORECASE)
_TAG_RE = re.compile(r"<[^>]+>")
_LABEL_RE = re.compile(
    r"(?:Tentative|Revised|Exam[_ ]?Routine|Exam Template).*", re.IGNORECASE)


async def fetch_exam_routine(session: UcamSession) -> ExamRoutineResponse:
    # Linked from UCAM's menu without an mmi token; a direct GET works.
    resp = await ucam_request(
        session, "GET", _PATH, headers={"Referer": session.landing_url})
    return parse_exam_routine(resp.text)


def parse_exam_routine(html: str) -> ExamRoutineResponse:
    html = _SCRIPT_OR_STYLE_RE.sub(" ", html)
    routines: dict[str, ExamRoutineLink] = {}
    prev_end = 0
    for iframe in _IFRAME_RE.finditer(html):
        # The text since the previous iframe contains this one's label.
        between = _TAG_RE.sub(" ", html[prev_end:iframe.start()])
        prev_end = iframe.end()
        src = _SRC_RE.search(iframe.group(0))
        if not src or not _SHEET_RE.search(src.group(1)) or src.group(1) in routines:
            continue
        text = " ".join(unescape(between).split())
        # Start at the first routine keyword, if any, to drop unrelated page text.
        m = _LABEL_RE.search(text)
        label = (m.group(0) if m else text)[:120].strip()
        routines[src.group(1)] = ExamRoutineLink(
            label=label or "Exam Routine", url=src.group(1))
    return ExamRoutineResponse(routines=list(routines.values()))
