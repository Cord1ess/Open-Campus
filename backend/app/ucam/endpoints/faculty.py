"""WeeklyRoutineViewer.aspx: every teacher's classes, counselling hours and rooms.

The page lists all trimesters and opens with the latest one, which is often still
empty; we only ever read the current one. Teachers and timetables come from PageMethods.

This is the same for every student, so what one student's session read is kept in memory
for a while and given to the others. Errors are not shared: whoever needs something that
isn't there yet fetches it on their own session, and learns whether that one has expired.
"""
from __future__ import annotations

import re
import time
from datetime import datetime, timedelta

from pydantic import BaseModel, Field
from selectolax.parser import HTMLParser

from app.schemas.student import FacultyList, FacultyMember, FacultySlot, FacultyWeek
from app.ucam.html import clean, room, text_by_id
from app.ucam.navigator import fetch_page, page_url
from app.ucam.page_methods import call_page_method, parse_rows
from app.ucam.postback import select_options
from app.ucam.session import UcamError, UcamSession, UcamUnknownOption

_PATH = "/Scheduler/WeeklyRoutineViewer.aspx"
_TRIMESTER = "ctl00$MainContainer$ddlSemester"

_LIST_TTL_SECONDS = 6 * 60 * 60
_WEEK_TTL_SECONDS = 60 * 60

_DAYS = ["Saturday", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]
_KIND = {"Class": "class", "Counseling": "counselling", "Office": "office"}

# A note that only repeats the room, typos included: "Room: 1033 (D)", "Roo: 636 (D)".
_ROOM_NOTE_RE = re.compile(r"roo?m?\s*:\s*(.*)", re.IGNORECASE)


class _Cache:
    def __init__(self) -> None:
        self.clear()

    def clear(self) -> None:
        self.term_id = ""  # UCAM's number for the trimester of `teachers`
        self.teachers: FacultyList | None = None
        self.read_at = 0.0
        self.weeks: dict[str, tuple[float, FacultyWeek]] = {}


_cache = _Cache()


async def fetch_faculty(session: UcamSession) -> FacultyList:
    """The current trimester's teachers, by name."""
    if _cache.teachers and time.monotonic() - _cache.read_at < _LIST_TTL_SECONDS:
        return _cache.teachers
    term_id, term = current_trimester(await fetch_page(session, _PATH))
    teachers = FacultyList(trimester=term, teachers=parse_teachers(
        await _lookup(session, "GetFacultyList", acId=int(term_id))))
    if teachers.teachers:  # empty: not published yet, so look again next time
        _cache.clear()
        _cache.term_id, _cache.teachers = term_id, teachers
        _cache.read_at = time.monotonic()
    return teachers


async def fetch_week(session: UcamSession, teacher_id: str) -> FacultyWeek:
    """One teacher's week. Only teachers on the list are looked up."""
    teachers = (await fetch_faculty(session)).teachers
    if teacher_id not in {teacher.id for teacher in teachers}:
        raise UcamUnknownOption("No such teacher this trimester.")
    weeks = _cache.weeks  # of this trimester, even if the list is replaced meanwhile
    read_at, week = weeks.get(teacher_id, (0.0, None))
    if week is None or time.monotonic() - read_at >= _WEEK_TTL_SECONDS:
        week = parse_week(await _lookup(
            session, "GetRoutineDataForViewer",
            acId=int(_cache.term_id), targetFacultyID=int(teacher_id)))
        weeks[teacher_id] = time.monotonic(), week
    return week


async def _lookup(session: UcamSession, method: str, **payload: int) -> object:
    rows = await call_page_method(
        session, method, payload, page=_PATH, referer=await page_url(session, _PATH))
    if not isinstance(rows, list):
        raise UcamError(f"{method} had an unexpected format")
    return rows


def current_trimester(html: str) -> tuple[str, str]:
    """(UCAM's number, name) of the trimester the page's header calls the current one:
    '263 - Fall 2026 (Semester), 263 - Fall 2026 (Trimester)'."""
    tree = HTMLParser(html)
    current = text_by_id(tree, "ctl00_lblCurrent") or ""
    options = [o for o in select_options(tree, _TRIMESTER) if o[0].isdecimal() and o[1]]
    # The programs on semesters can be in another one than those on trimesters.
    for ending in (" (Trimester)", ""):
        for value, label in options:
            if label + ending in current:
                return value, label.partition(" - ")[2] or label
    raise UcamError("the weekly routine page doesn't offer the current trimester")


class _TeacherRow(BaseModel):
    model_config = {"coerce_numbers_to_str": True}

    id: str = Field(alias="Value", pattern=r"^[0-9]+$")
    name: str = Field(alias="Text")


class _SlotRow(BaseModel):
    day: str = Field(alias="Day")
    start: str = Field(alias="StartTimeStr", pattern=r"^([01]?\d|2[0-3]):[0-5]\d$")
    minutes: int = Field(alias="DurationMin", ge=0, le=24 * 60)
    kind: str | None = Field(alias="Type")
    details: str | None = Field(alias="Details")


def parse_teachers(rows: object) -> list[FacultyMember]:
    teachers = []
    for row in parse_rows(_TeacherRow, rows):
        text = clean(row.name)
        if row.id == "0" or text is None:
            continue
        # "Dr. Some Name (DrSN)"
        name, _, initials = text.removesuffix(")").rpartition("(")
        if not (text.endswith(")") and clean(name)):
            name, initials = text, None
        teachers.append(
            FacultyMember(id=row.id, name=name.strip(), initials=clean(initials)))
    return sorted(teachers, key=lambda teacher: teacher.name.casefold())


def parse_week(rows: object) -> FacultyWeek:
    def order(row: _SlotRow) -> tuple[int, datetime]:
        day = _DAYS.index(row.day) if row.day in _DAYS else len(_DAYS)
        return day, _time(row.start)

    return FacultyWeek(slots=[
        _slot(row) for row in sorted(parse_rows(_SlotRow, rows), key=order)])


def _slot(row: _SlotRow) -> FacultySlot:
    # "CSE 2217 (A) (Room: 524)"; the note before the room is optional.
    note, _, _ = (row.details or "").partition("(Room:")
    place = room((row.details or "")[len(note):])
    note = clean(note)
    if repeated := _ROOM_NOTE_RE.fullmatch(note or ""):
        note, place = None, place or clean(repeated[1])
    kind = _KIND.get(row.kind or "", "other")
    start = _time(row.start)
    # UCAM counts some classes up to the minute before they end (08:30 + 79 min).
    end = start + timedelta(minutes=row.minutes)
    if end.minute % 10 == 9:
        end += timedelta(minutes=1)
    return FacultySlot(
        day=row.day, time=f"{start:%I:%M %p} - {end:%I:%M %p}", kind=kind,
        title=note or (clean(row.kind) if kind == "other" else None), room=place)


def _time(text: str) -> datetime:
    return datetime.strptime(text, "%H:%M")
