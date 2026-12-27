"""Transparency route.

There are no per-user settings and there is no sync toggle, because nothing is written
to disk. This endpoint exists purely to state, in plain language, exactly what we do
and don't keep. The app surfaces this to the user.
"""
from __future__ import annotations

from fastapi import APIRouter
from pydantic import BaseModel

router = APIRouter(prefix="/transparency", tags=["transparency"])

_WE_DO_NOT_STORE = [
    "We do NOT store your UCAM password — it's used once to log in, then discarded.",
    "We do NOT store your grades, attendance, profile, or any UCAM data on our servers.",
    "We do NOT keep a database of students or their records.",
    "We do NOT write names, IDs, addresses, courses or marks to the server's log.",
]
_HOW_IT_WORKS = (
    "Everything comes from your own UCAM account. On a phone, the app keeps your last "
    "view on your own device so it loads instantly, and refreshes it from UCAM; logging "
    "out clears it. In a browser it saves none of it, and closing the tab or 15 minutes "
    "without using it sign you out. Our server holds your live UCAM session, and a few "
    "things already read with it such as marks, only in memory. That ends when you log "
    "out, or after about an hour, and is never written to disk. Teachers' timetables and "
    "exam routines are the same for every student, so those stay in memory for everyone, "
    "for a few hours."
)


class TransparencyResponse(BaseModel):
    we_do_not_store: list[str]
    how_it_works: str


@router.get("", response_model=TransparencyResponse)
async def transparency() -> TransparencyResponse:
    return TransparencyResponse(
        we_do_not_store=_WE_DO_NOT_STORE,
        how_it_works=_HOW_IT_WORKS,
    )
