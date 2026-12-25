"""GetNotice: the student's UCAM notices.

{"program": "<programId> ", "roll": "<id>"} -> a JSON *string* holding an array of
{Type, Program, PostedDate, PostedBy, NoticeTitle, NoticeDescription, FilePath, NoticeId}.
"""
from __future__ import annotations

import json
import logging

from app.schemas.student import Notice
from app.ucam.endpoints.home import get_program_id
from app.ucam.page_methods import call_page_method, parse_rows
from app.ucam.session import UcamSession

log = logging.getLogger("open_campus.notices")

_DEFAULT_PROGRAM = 1


async def fetch_notices(session: UcamSession) -> list[Notice]:
    program = await get_program_id(session)
    if program is None:
        program = _DEFAULT_PROGRAM
    raw = await call_page_method(
        session,
        "GetNotice",
        # The page's own script sends the program id with a trailing space.
        {"program": f"{program} ", "roll": session.roll},
    )
    return parse_notices(raw)


def parse_notices(raw: object) -> list[Notice]:
    if isinstance(raw, str):
        try:
            raw = json.loads(raw) if raw.strip() else []
        except json.JSONDecodeError:
            log.warning("notices: payload was a non-JSON string")
            raw = []
    return parse_rows(Notice, raw)
