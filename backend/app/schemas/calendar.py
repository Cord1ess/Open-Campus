"""Response models for UIU's public website data (shared, not per-student)."""
from __future__ import annotations

from pydantic import BaseModel


class CalendarEvent(BaseModel):
    date_text: str                  # raw, e.g. "Jul 4 - 6, 2026"
    day: str                        # e.g. "Sat-Mon"
    event: str
    start_date: str | None = None   # ISO yyyy-mm-dd
    end_date: str | None = None     # ISO; equals start_date for a single day


class AcademicCalendar(BaseModel):
    title: str
    term: str                       # e.g. "Spring 2026"
    program: str                    # e.g. "Undergraduate"
    revised: bool = False
    events: list[CalendarEvent] = []


class AcademicCalendarResponse(BaseModel):
    calendars: list[AcademicCalendar] = []
    fetched_at: str | None = None   # ISO timestamp of the server-side fetch


class UiuNotice(BaseModel):
    title: str
    url: str
    date_text: str | None = None


class UiuNoticesResponse(BaseModel):
    notices: list[UiuNotice] = []
    page: int = 1
    total_pages: int = 1
    fetched_at: str | None = None
