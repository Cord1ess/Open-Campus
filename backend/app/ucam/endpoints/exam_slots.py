"""The exam day and slot of each course, from the routines UIU publishes.

UCAM's exam page links to one published Google sheet per department. Google gives those
as CSV without a login, so they are read once and kept in memory for every student. The
request to Google says nothing about who asked.

A wrong exam time is worse than none, so a sheet that isn't understood completely gives
no courses at all: every course code in it has to be at a known day and slot.
"""
from __future__ import annotations

import asyncio
import csv
import io
import re
import time
from collections.abc import Iterator
from datetime import datetime, timezone
from typing import NamedTuple
from urllib.parse import urlparse

from app.core.ttl_cache import FetchFailed, TtlCache
from app.schemas.student import (
    ExamCourse,
    ExamRoutineLink,
    ExamSheet,
    ExamSlot,
    ExamSlotsResponse,
    ExamTime,
)
from app.ucam.endpoints.exam_routine import fetch_exam_routine
from app.ucam.http import fetch, new_sheets_client
from app.ucam.session import UcamSession

_LINKS_TTL_SECONDS = 6 * 60 * 60
_SHEET_TTL_SECONDS = 3 * 60 * 60
_MAX_SHEET_BYTES = 512 * 1024
_MAX_SHEETS = 12
_MAX_ROWS = 400
_MAX_COLUMNS = 60
_COURSES = range(15, 401)  # fewer or more than this is not a routine

_PUBLISHED_RE = re.compile(r"/spreadsheets/d/e/([\w-]{20,200})/pub(?:html)?")
_CODE_RE = re.compile(r"\b([A-Z]{2,4}) ?(\d{3,4}[A-Z]?)\b")
_TERM_RE = re.compile(r"\b(Spring|Summer|Fall)[ ,-]*(20\d\d)\b", re.IGNORECASE)
_DAY_RE = re.compile(r"Day ?(\d+)", re.IGNORECASE)
_SLOT_HEADER_RE = re.compile(r"[^()]{0,30}\(Time ?(\d)\)", re.IGNORECASE)
_TIME_RE = re.compile(r"T(?:ime ?)?(\d)", re.IGNORECASE)
_CLOCK_RE = re.compile(
    r"(\d{1,2})[:.](\d\d) ?(?:am|pm)? ?[-–] ?(\d{1,2})[:.](\d\d)", re.IGNORECASE)
_NAMED_TIME_RE = re.compile(r"Time (\d): ?(.{1,40})", re.IGNORECASE)

_Rows = list[list[str]]


class _Placed(NamedTuple):
    code: str
    day: int
    slot: int
    only_final: bool


class _NotUnderstood(ValueError):
    pass


class _Links:
    """The links on UCAM's page, which are the same for every student."""

    def __init__(self) -> None:
        self.clear()

    def clear(self) -> None:
        self.links: list[ExamRoutineLink] = []
        self.read_at = 0.0


_links = _Links()
_sheets: TtlCache[ExamSheet] = TtlCache(
    _SHEET_TTL_SECONDS, retry_after_seconds=120, max_entries=2 * _MAX_SHEETS)


def clear() -> None:
    _links.clear()
    _sheets.clear()


async def fetch_exam_slots(session: UcamSession) -> ExamSlotsResponse:
    if not _links.links or time.monotonic() - _links.read_at >= _LINKS_TTL_SECONDS:
        links = (await fetch_exam_routine(session)).routines[:_MAX_SHEETS]
        if links:  # empty: not published yet, so look again next time
            _links.links, _links.read_at = links, time.monotonic()
    else:
        links = _links.links
    return ExamSlotsResponse(
        sheets=await asyncio.gather(*(_sheet(link) for link in links)))


async def _sheet(link: ExamRoutineLink) -> ExamSheet:
    named = {"label": link.label, "url": link.url}
    published = _PUBLISHED_RE.match(urlparse(link.url).path)
    if published is None:
        return ExamSheet(**named)
    key = published[1]
    try:
        sheet = await _sheets.get(key, lambda: _read(key))
    except FetchFailed:
        return ExamSheet(**named)
    return sheet.model_copy(update=named)


async def _read(key: str) -> ExamSheet:
    async with new_sheets_client() as client:
        resp = await fetch(
            client, "GET", f"https://docs.google.com/spreadsheets/d/e/{key}/pub?output=csv",
            max_bytes=_MAX_SHEET_BYTES)
    resp.raise_for_status()
    if not resp.headers.get("content-type", "").startswith("text/csv"):
        raise ValueError("the sheet is not published as CSV")
    sheet = parse_sheet(resp.content.decode("utf-8"))
    sheet.read_at = datetime.now(timezone.utc).isoformat()
    return sheet


def parse_sheet(text: str) -> ExamSheet:
    """The trimester, slot times and courses of a routine. Without courses if any part
    of it isn't understood."""
    rows = [
        [" ".join(cell.split()) for cell in row[:_MAX_COLUMNS]]
        for row, _ in zip(csv.reader(io.StringIO(text, newline="")), range(_MAX_ROWS))]
    terms = {
        f"{season.capitalize()} {year}"
        for row in rows[:5] for cell in row for season, year in _TERM_RE.findall(cell)}
    if len(terms) != 1:
        return ExamSheet()
    try:
        courses, times = _courses(rows)
    except _NotUnderstood:
        courses, times = [], []
    return ExamSheet(trimester=terms.pop(), times=times, courses=courses)


def _courses(rows: _Rows) -> tuple[list[ExamCourse], list[ExamTime]]:
    for i, row in enumerate(rows):
        slots = {
            col: int(m[1]) for col, cell in enumerate(row)
            if (m := _SLOT_HEADER_RE.fullmatch(cell))}
        if row and row[0].lower() == "day" and sorted(slots.values()) == [1, 2, 3]:
            placed = list(_by_day(rows[i + 1:], slots))
            break
        if [c.lower() for c in row[:2]] == ["day", "time"]:
            placed = list(_grid(rows[i + 1:], row))
            break
        if sum(bool(_DAY_RE.fullmatch(cell)) for cell in row) >= 5 and i + 1 < len(rows):
            placed = list(_matrix(rows[i + 2:], row, rows[i + 1]))
            break
    else:
        raise _NotUnderstood("unknown layout")

    everywhere = {code for row in rows[i:] for cell in row for code in _codes(cell)}
    if everywhere != {p.code for p in placed} or len(everywhere) not in _COURSES:
        raise _NotUnderstood("some courses are not at a day and slot")
    if not all(1 <= p.day <= 7 and 1 <= p.slot <= 3 for p in placed):
        raise _NotUnderstood("a day or slot that doesn't exist")

    courses: dict[str, ExamCourse] = {}
    for p in sorted(placed):
        course = courses.setdefault(p.code, ExamCourse(code=p.code, only_final=True))
        slot = ExamSlot(day=p.day, slot=p.slot)
        if slot not in course.slots:
            course.slots.append(slot)
        course.only_final &= p.only_final
    return list(courses.values()), _times(rows[i:])


def _codes(cell: str) -> list[str]:
    return [f"{dept} {number}" for dept, number in _CODE_RE.findall(cell)]


def _cell(cell: str, day: int, slot: int) -> Iterator[_Placed]:
    note = cell.lower()
    only_final = "only final" in note
    if "only" in note and not only_final:
        raise _NotUnderstood("an unknown restriction")
    for code in _codes(cell):
        yield _Placed(code, day, slot, only_final)


def _by_day(rows: _Rows, slots: dict[int, int]) -> Iterator[_Placed]:
    """BBA and English: the day in the first column of every row, then a code and a
    title for each slot."""
    for row in rows:
        for col, slot in slots.items():
            if col < len(row) and _codes(row[col]):
                if not row[0].isdecimal():
                    raise _NotUnderstood("courses without a day")
                yield from _cell(row[col], int(row[0]), slot)


def _grid(rows: _Rows, header: list[str]) -> Iterator[_Placed]:
    """CSE and Data Science: three rows for each day, with any number of courses. The day
    and slot are on the right again, for the final exam."""
    right = next((c for c in range(2, len(header)) if header[c].lower() == "day"), None)
    if right is None:
        raise _NotUnderstood("no column for the final exam")
    expected = [(day, slot) for day in range(1, 8) for slot in range(1, 4)]
    for row, (day, slot) in zip(rows, expected):
        if len(row) < right + 2:
            raise _NotUnderstood("a row is too short")
        for col in (0, right):
            # Only the first of the three rows names the day.
            if (row[col].lower() != (f"day {day}" if slot == 1 else "")
                    or row[col + 1].lower() != f"t{slot}"):
                raise _NotUnderstood("the days and slots are not in order")
        for cell in row[2:right]:
            yield from _cell(cell, day, slot)
    if len(rows) < len(expected):
        raise _NotUnderstood("days are missing")


def _matrix(rows: _Rows, days: list[str], times: list[str]) -> Iterator[_Placed]:
    """EEE: a column for each slot of each day, a row for each trimester of the degree."""
    columns: dict[int, tuple[int, int]] = {}
    day = 0
    for col, name in enumerate(times):
        if col < len(days) and (m := _DAY_RE.fullmatch(days[col])):
            day = int(m[1])
        if m := _TIME_RE.fullmatch(name):
            columns[col] = day, int(m[1])
    if list(columns.values()) != [(d, s) for d in range(1, 8) for s in range(1, 4)]:
        raise _NotUnderstood("the days and slots are not in order")
    for row in rows:
        for col, (day, slot) in columns.items():
            if col < len(row):
                yield from _cell(row[col], day, slot)


def _times(rows: _Rows) -> list[ExamTime]:
    """When the three slots are on a day that isn't a Friday. Empty if not given."""
    found: dict[int, set[tuple[int, int]]] = {}
    for row in rows:
        if "Regular" in row:  # below "Slot 1 | Slot 2 | Slot 3"
            named = list(enumerate(filter(_CLOCK_RE.search, row), start=1))
        elif len(row) > 2 and (m := _TIME_RE.fullmatch(row[1])):
            named = [(int(m[1]), row[2])]
        else:
            named = [(int(n), text) for cell in row
                     for n, text in _NAMED_TIME_RE.findall(cell)]
        for slot, text in named:
            if m := _CLOCK_RE.search(text):
                start, end = (
                    _minutes(int(m[g]), int(m[g + 1])) for g in (1, 3))
                found.setdefault(slot, set()).add((start, end))
    if sorted(found) != [1, 2, 3] or any(len(times) != 1 for times in found.values()):
        return []
    times = [ExamTime(start=s, end=e) for _, ((s, e),) in sorted(found.items())]
    ordered = [t for time_ in times for t in (time_.start, time_.end)]
    return times if ordered == sorted(ordered) else []


def _minutes(hour: int, minute: int) -> int:
    """Since midnight. Exams are between 8 AM and 7 PM, and the sheets often leave out
    whether it is morning."""
    return (hour if 8 <= hour <= 12 else hour + 12) * 60 + minute
