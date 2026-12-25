"""Faculty timetables: the current trimester only, shared between students."""
from __future__ import annotations

import pytest

from app.ucam.endpoints import faculty
from app.ucam.endpoints.faculty import (
    current_trimester,
    fetch_faculty,
    fetch_week,
    parse_teachers,
    parse_week,
)
from app.ucam.session import UcamError, UcamSessionExpired, UcamUnknownOption

from .fake_ucam import FakeUcam, slot


def _page(current: str) -> str:
    return FakeUcam().routines_page().replace(
        "263 - Fall 2026 (Semester), 263 - Fall 2026 (Trimester)", current)


@pytest.mark.parametrize("current, expected", [
    ("263 - Fall 2026 (Semester), 263 - Fall 2026 (Trimester)", ("118", "Fall 2026")),
    ("263 - Fall 2026 (Semester), 262 - Summer 2026 (Trimester)", ("116", "Summer 2026")),
    ("262 - Summer 2026", ("116", "Summer 2026")),
])
def test_current_trimester(current, expected):
    assert current_trimester(_page(current)) == expected


@pytest.mark.parametrize("current", ["", "999 - Fall 2030 (Trimester)"])
def test_an_unknown_current_trimester_is_an_error(current):
    with pytest.raises(UcamError):
        current_trimester(_page(current))


async def test_only_the_current_trimester_is_asked_for(session, ucam):
    await fetch_week(session, "31")
    assert ucam.method_payloads == [{"acId": 118}, {"acId": 118, "targetFacultyID": 31}]


@pytest.mark.parametrize("teacher", ["32", "abc", "031"])
async def test_teachers_not_on_the_list_are_not_looked_up(session, ucam, teacher):
    await fetch_faculty(session)
    ucam.reset_log()
    with pytest.raises(UcamUnknownOption):
        await fetch_week(session, teacher)
    assert ucam.calls == 0


async def test_an_empty_list_is_not_remembered(session, ucam):
    teachers, ucam.teachers = ucam.teachers, {}
    assert (await fetch_faculty(session)).teachers == []
    ucam.teachers = teachers
    assert len((await fetch_faculty(session)).teachers) == 2


async def test_what_is_kept_is_read_again_after_a_while(session, ucam, monkeypatch):
    await fetch_week(session, "31")
    monkeypatch.setattr(faculty, "_WEEK_TTL_SECONDS", 0)
    ucam.weeks[31] = []
    assert (await fetch_week(session, "31")).slots == []
    monkeypatch.setattr(faculty, "_LIST_TTL_SECONDS", 0)
    ucam.teachers["118"] = {"5": "New Teacher (NT)"}
    assert [t.name for t in (await fetch_faculty(session)).teachers] == ["New Teacher"]


async def test_an_expired_session_is_only_that_students_problem(session, ucam):
    ucam.dead = True
    with pytest.raises(UcamSessionExpired):
        await fetch_faculty(session)
    ucam.dead = False
    assert (await fetch_faculty(session)).teachers


async def test_needs_a_login(anon):
    for path in ("/student/faculty", "/student/faculty/31"):
        assert (await anon.get(path)).status_code == 401


@pytest.mark.parametrize("text, name, initials", [
    ("A.K. Teacher (AKT)", "A.K. Teacher", "AKT"),
    ("Teacher (On Leave) (TOL)", "Teacher (On Leave)", "TOL"),
    ("Teacher", "Teacher", None),
    ("(TBA)", "(TBA)", None),
])
def test_teacher_names(text, name, initials):
    teacher, = parse_teachers([{"Value": "1", "Text": text}, {"Value": "0", "Text": "All"}])
    assert (teacher.name, teacher.initials) == (name, initials)


@pytest.mark.parametrize("kind, details, expected", [
    ("Class", "CHEM 1101 (A (dropped)) (Room: 524)", ("class", "CHEM 1101 (A (dropped))", "524")),
    ("Class", "CSE 4326 (M) (Room: )", ("class", "CSE 4326 (M)", None)),
    ("Counseling", "", ("counselling", None, None)),
    ("Counseling", "Room: 1033 (D) (Room: 103 C)", ("counselling", None, "103 C")),
    ("Office", "Roo: 636 (D)", ("office", None, "636 (D)")),
    ("Office", "Research", ("office", "Research", None)),
    ("Exam Duty", "", ("other", "Exam Duty", None)),
    (None, None, ("other", None, None)),
])
def test_what_a_slot_says(kind, details, expected):
    found, = parse_week([slot("Sunday", "08:30", 80, kind, details)]).slots
    assert (found.kind, found.title, found.room) == expected


@pytest.mark.parametrize("start, minutes, time", [
    ("08:30", 79, "08:30 AM - 09:50 AM"),
    ("12:31", 80, "12:31 PM - 01:51 PM"),
    ("11:11", 149, "11:11 AM - 01:40 PM"),
    ("09:00", 60, "09:00 AM - 10:00 AM"),
])
def test_slot_times(start, minutes, time):
    found, = parse_week([slot("Sunday", start, minutes, "Class", "")]).slots
    assert found.time == time
