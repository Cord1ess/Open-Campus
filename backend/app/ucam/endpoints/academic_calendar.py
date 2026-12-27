"""UIU's academic calendars, from its public website. No login."""
from __future__ import annotations

import re
from datetime import date, datetime, timezone

from app.schemas.calendar import (
    AcademicCalendar,
    AcademicCalendarResponse,
    CalendarEvent,
)
from app.ucam.html import parse
from app.ucam.http import fetch, public_client

CALENDAR_URL = "https://www.uiu.ac.bd/academics/calendar/"

# A calendar title: term + year + program. Tolerant of an optional "[Revised]"
# suffix and whatever program word UIU uses (Undergraduate/Graduate/Pharmacy…).
_TITLE_RE = re.compile(
    r"((?:Spring|Summer|Fall|Autumn|Winter)\s*20\d\d\s*Trimester\s+"
    r"[A-Za-z][A-Za-z &/]*?Programs?(?:\s*\[[^\]]+\])?)",
    re.IGNORECASE,
)

_MONTHS = {
    "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
    "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
}

# Date patterns, precompiled (run per event row).
_DIGIT_RE = re.compile(r"\d")
_RE_CROSS_MONTH = re.compile(
    r"([A-Za-z]{3,})\s+(\d{1,2}),?\s*(\d{4})?\s*[-–]\s*"
    r"([A-Za-z]{3,})\s+(\d{1,2}),?\s*(\d{4})"
)
_RE_SAME_MONTH = re.compile(
    r"([A-Za-z]{3,})\s+(\d{1,2})\s*[-–]\s*(\d{1,2}),?\s*(\d{4})"
)
_RE_SINGLE = re.compile(r"([A-Za-z]{3,})\s+(\d{1,2}),?\s*(\d{4})")
_RE_WS = re.compile(r"\s+")


def _date(year: int, month_name: str, day: str) -> date | None:
    month = _MONTHS.get(month_name[:3].lower())
    try:
        return date(year, month, int(day)) if month else None
    except ValueError:  # e.g. "Feb 30"
        return None


def _parse_dates(text: str) -> tuple[str | None, str | None]:
    """Parse UIU date strings into ISO (start, end):
      "Jul 6, 2026"                 -> a single day (end == start)
      "Jul 4 - 6, 2026"             -> a range within a month
      "Dec 29, 2025 - Jan 2, 2026"  -> a range across months
    (None, None) without a valid start date; an invalid end date counts as a single
    day."""
    t = _RE_WS.sub(" ", text).strip()
    start = end = None
    if m := _RE_CROSS_MONTH.match(t):
        month1, day1, year1, month2, day2, year2 = m.groups()
        end = _date(int(year2), month2, day2)
        start = _date(int(year1 or year2), month1, day1)
        if start and end and start > end and not year1:
            # "Dec 29 - Jan 2, 2026" starts in the previous year.
            start = _date(int(year2) - 1, month1, day1)
    elif m := _RE_SAME_MONTH.match(t):
        month, day1, day2, year = m.groups()
        start, end = _date(int(year), month, day1), _date(int(year), month, day2)
    elif m := _RE_SINGLE.match(t):
        month, day, year = m.groups()
        start = end = _date(int(year), month, day)
    if start is None:
        return None, None
    return start.isoformat(), (end or start).isoformat()


_WEEKDAYS = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")


def _right_years(events: list[CalendarEvent]) -> None:
    """Correct a year that UIU mistyped. The weekday beside the date gives it away:
    "Dec 25, 2027 | Fri" in the trimester of fall 2026 is in 2026. Only changed when
    the weekday fits the neighbouring year and the day then lies among the others."""
    def fits(day: date, event: CalendarEvent) -> bool:
        return event.day.strip()[:3].lower() == _WEEKDAYS[day.weekday()]

    dated = [(e, date.fromisoformat(e.start_date)) for e in events if e.start_date]
    sure = [start for e, start in dated if fits(start, e)]
    for event, start in dated:
        if not sure or fits(start, event) or event.end_date != event.start_date:
            continue
        for year in (start.year - 1, start.year + 1):
            try:
                other = start.replace(year=year)
            except ValueError:  # Feb 29
                continue
            if fits(other, event) and min(sure) <= other <= max(sure):
                event.date_text = event.date_text.replace(str(start.year), str(year))
                event.start_date = event.end_date = other.isoformat()


def _title_for_table(html: str, table_start: int) -> str | None:
    """The calendar's title, from the text just before the table."""
    window = html[max(0, table_start - 900):table_start]
    window = re.sub(r"<[^>]+>", " ", window)
    window = re.sub(r"\s+", " ", window)
    matches = _TITLE_RE.findall(window)
    return matches[-1].strip() if matches else None


def _split_title(title: str) -> tuple[str, str, bool]:
    """('Spring 2026 Trimester Undergraduate Programs [Revised]')
       -> ('Spring 2026', 'Undergraduate', True)"""
    revised = "[" in title  # any bracketed suffix, usually [Revised]
    term_m = re.search(r"(Spring|Summer|Fall|Autumn|Winter)\s*20\d\d", title, re.I)
    term = term_m.group(0).strip() if term_m else title
    prog_m = re.search(r"Trimester\s+(.*?)\s+Programs?", title, re.I)
    program = prog_m.group(1).strip() if prog_m else "General"
    return term, program, revised


def parse_calendars(html: str) -> list[AcademicCalendar]:
    doc = parse(html)
    tables = doc.css("table")
    # Map each parsed table to its raw position so we can find its title.
    table_starts = [m.start() for m in re.finditer(r"<table", html, re.I)]
    calendars: list[AcademicCalendar] = []

    for idx, tbl in enumerate(tables):
        start = table_starts[idx] if idx < len(table_starts) else 0
        raw_title = _title_for_table(html, start)
        if not raw_title:
            continue  # not a calendar table (e.g. a layout table)

        term, program, revised = _split_title(raw_title)
        events: list[CalendarEvent] = []
        for row in tbl.css("tr"):
            cells = [c.text(separator=" ", strip=True) for c in row.css("td,th")]
            cells = [_RE_WS.sub(" ", c).strip() for c in cells if c.strip()]
            if len(cells) < 3:
                continue
            date_text, day, event = cells[0], cells[1], " ".join(cells[2:])
            start_iso, end_iso = _parse_dates(date_text)
            # Skip the header row ("Date | Day | Event"): no date and no digits.
            if start_iso is None and not _DIGIT_RE.search(date_text):
                continue
            events.append(CalendarEvent(
                date_text=date_text, day=day, event=event,
                start_date=start_iso, end_date=end_iso,
            ))

        _right_years(events)
        if events:
            calendars.append(AcademicCalendar(
                title=raw_title, term=term, program=program,
                revised=revised, events=events,
            ))

    return _dedupe(calendars)


def _dedupe(cals: list[AcademicCalendar]) -> list[AcademicCalendar]:
    """Prefer a [Revised] calendar over its non-revised twin for the same
    term+program."""
    best: dict[tuple[str, str], AcademicCalendar] = {}
    for c in cals:
        key = (c.term.lower(), c.program.lower())
        cur = best.get(key)
        if cur is None or (c.revised and not cur.revised):
            best[key] = c
    return list(best.values())


async def fetch_calendars() -> AcademicCalendarResponse:
    resp = await fetch(public_client(), "GET", CALENDAR_URL)
    resp.raise_for_status()
    calendars = parse_calendars(resp.text)
    if not calendars:  # a maintenance page or a new layout, not "no calendar"
        raise ValueError("no calendar found on the page")
    return AcademicCalendarResponse(
        calendars=calendars, fetched_at=datetime.now(timezone.utc).isoformat())
