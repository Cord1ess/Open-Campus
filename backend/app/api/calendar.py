"""Public UIU website routes: the academic calendar and the notice board.

Both are public pages, identical for every user, so unlike per-student data they
are cached server-side. No auth is required.
"""
from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, status

from app.auth.rate_limit import SlidingWindowLimiter, public_data_limiter, rate_limited
from app.core.ttl_cache import FetchFailed, TtlCache
from app.schemas.calendar import AcademicCalendarResponse, UiuNoticesResponse
from app.ucam.endpoints import academic_calendar as calendar_ep
from app.ucam.endpoints import notices_uiu
from app.ucam.session import UcamError

_rate = public_data_limiter()
router = APIRouter(
    prefix="/calendar", tags=["calendar"], dependencies=[Depends(rate_limited(_rate))])

_calendar_cache: TtlCache[AcademicCalendarResponse] = TtlCache(6 * 60 * 60)
# Room for every page number, so that no visitor can push out what others read.
_MAX_NOTICE_PAGE = 500
_notices_cache: TtlCache[UiuNoticesResponse] = TtlCache(
    15 * 60, max_entries=_MAX_NOTICE_PAGE)
# Pages fetched from UIU's website, for all visitors together: walking through the
# page numbers must not turn into a flood there. The first page, which everyone sees,
# is exempt; the cache alone keeps it to a few fetches an hour.
_notice_fetches = SlidingWindowLimiter(max_events=30, window_seconds=60)


async def _fetch_notices(page: int) -> UiuNoticesResponse:
    if page > 1 and not _notice_fetches.check("uiu"):
        raise UcamError("too many notice pages requested in the last minute")
    return await notices_uiu.fetch_notices(page)


@router.get("/academic", response_model=AcademicCalendarResponse)
async def academic_calendar():
    try:
        return await _calendar_cache.get("calendar", calendar_ep.fetch_calendars)
    except FetchFailed:
        raise HTTPException(
            status.HTTP_502_BAD_GATEWAY,
            detail="Couldn't load the academic calendar right now.",
        ) from None


@router.get("/notices/uiu", response_model=UiuNoticesResponse)
async def uiu_notices(page: Annotated[int, Query(ge=1, le=_MAX_NOTICE_PAGE)] = 1):
    try:
        return await _notices_cache.get(
            f"notices page {page}", lambda: _fetch_notices(page))
    except FetchFailed:
        raise HTTPException(
            status.HTTP_502_BAD_GATEWAY, detail="Couldn't load notices right now.") from None
