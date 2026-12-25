"""The marks page's dropdowns and lookups."""
from __future__ import annotations

import asyncio

import pytest

from app.schemas.student import Term
from app.ucam.endpoints.marks import (
    fetch_class_times,
    fetch_course_details,
    fetch_course_options,
    fetch_marks_for_course,
    fetch_overview,
    parse_details,
    parse_marks,
)
from app.ucam.html import room as room_of
from app.ucam.navigator import resolve_page_url
from app.ucam.session import UcamError, UcamSessionExpired, UcamUnknownOption

from .fake_ucam import MARKS, mark_rows

GET, POST = f"GET {MARKS}", f"POST {MARKS}"
LOOKUP = f"POST {MARKS}/GetStudentCourseData"


@pytest.fixture
async def walk(session, ucam):
    """The session with the marks page already located in the menu."""
    await resolve_page_url(session, MARKS)
    ucam.reset_log()
    return session


async def test_whole_screen_takes_one_page_and_one_lookup_per_course(walk, ucam):
    page = await fetch_overview(walk)
    assert [o.value for o in page.trimesters] == ["261", "253"]
    assert page.selected == "261"
    results = await asyncio.gather(
        *(fetch_marks_for_course(walk, "261", course.value) for course in page.courses))
    assert ucam.log == [GET, *[LOOKUP] * 3]
    assert [m.course for m in results] == [course.label for course in page.courses]
    assert [m.components[1].obtained for m in results] == [11, 12, 13]


async def test_another_trimester_takes_one_postback(walk, ucam):
    result = await fetch_marks_for_course(walk, "253", "21")
    assert result.components[1].obtained == 21
    assert ucam.log == [GET, POST, LOOKUP]
    assert (await fetch_marks_for_course(walk, "261", "12")).components[1].obtained == 12
    assert ucam.log == [GET, POST, LOOKUP, LOOKUP]


async def test_courses_are_remembered_but_marks_are_always_live(walk, ucam):
    ucam.unmarked.add("12")
    assert await fetch_marks_for_course(walk, "261", "12") is None
    ucam.reset_log()
    ucam.unmarked.clear()  # the teacher enters them
    await fetch_course_options(walk, "261")
    assert await fetch_marks_for_course(walk, "261", "12")
    assert ucam.log == [LOOKUP]


async def test_rejected_form_state_starts_over(walk, ucam):
    await fetch_overview(walk)
    walk.marks.form["__VIEWSTATE"] = "expired"
    ucam.reset_log()
    assert await fetch_course_options(walk, "253") == [("21", "CSE 21: Course 21")]
    assert ucam.log == [POST, GET, POST]


async def test_page_showing_another_trimester_is_not_trusted(walk, ucam, monkeypatch):
    await fetch_overview(walk)
    monkeypatch.setattr(ucam, "marks_page", lambda _: type(ucam).marks_page(ucam, "261"))
    with pytest.raises(UcamError):
        await fetch_course_options(walk, "253")


async def test_a_page_without_dropdowns_is_an_error_not_an_empty_list(walk, ucam):
    ucam.bodies[MARKS] = "<html>moved</html>"
    with pytest.raises(UcamError):
        await fetch_overview(walk)


@pytest.mark.parametrize("fetch", [fetch_marks_for_course, fetch_course_details])
async def test_only_the_students_own_courses_are_looked_up(walk, ucam, fetch):
    for trimester, course in [("999", "11"), ("261", "999"), ("261", "21")]:
        with pytest.raises(UcamUnknownOption):
            await fetch(walk, trimester, course)
    assert ucam.method_payloads == []


async def test_rooms_and_teachers_take_one_lookup_per_course(walk, ucam):
    ucam.courses["261"] = ["11", "12"]
    first, _ = await fetch_class_times(walk)
    assert ucam.log == [GET, *[f"POST {MARKS}/GetStudentClassSchedule"] * 2]
    assert (first.course, first.teacher, first.initials) == (
        "CSE 11: Course 11", "Dr. Teacher", "DrT")
    assert [(t.day, t.room) for t in first.schedule] == [("Sunday", "624")]


async def test_a_course_without_an_answer_does_not_hide_the_others(walk, ucam, monkeypatch):
    whole = ucam.marks_method
    monkeypatch.setattr(ucam, "marks_method", lambda name, sectionId: (
        "{oops" if sectionId == 11 else whole(name, sectionId)))
    ucam.courses["261"] = ["11", "12"]
    assert [t.course for t in await fetch_class_times(walk)] == ["CSE 12: Course 12"]
    ucam.courses["261"] = ["11"]
    with pytest.raises(UcamError):
        await fetch_class_times(walk)


async def test_a_portal_that_stops_answering_is_not_a_missing_room(walk, ucam):
    ucam.failing.add(f"{MARKS}/GetStudentClassSchedule")
    with pytest.raises(UcamError):
        await fetch_class_times(walk)
    assert ucam.log.count(f"POST {MARKS}/GetStudentClassSchedule") == 1


@pytest.mark.parametrize("term, course", [
    (Term(code="253", name="Fall 2025"), "CSE 21: Course 21"),
    (Term(name="Fall 2025"), "CSE 21: Course 21"),
    (Term(code="999", name="Fall 1999"), "CSE 11: Course 11"),
    (None, "CSE 11: Course 11"),
])
async def test_rooms_are_of_the_trimester_that_runs(walk, ucam, term, course):
    """The page opens with the latest one, which may not have begun."""
    walk.current_term = term
    assert (await fetch_class_times(walk))[0].course == course


async def test_a_page_without_its_course_list_is_an_error(walk, ucam, monkeypatch):
    await fetch_overview(walk)
    monkeypatch.setattr(ucam, "marks_page", lambda trimester: (
        type(ucam).marks_page(ucam, trimester).replace("ddlCourse", "gone")))
    with pytest.raises(UcamError):
        await fetch_course_options(walk, "253")


async def test_courses_without_a_time_or_teacher(walk, ucam):
    ucam.course_details["GetStudentClassSchedule"] = None
    assert all(t.schedule == [] and t.teacher is None for t in await fetch_class_times(walk))


async def test_expiry_is_reported(walk, ucam):
    await fetch_course_options(walk, "261")
    ucam.dead = True
    with pytest.raises(UcamSessionExpired):
        await fetch_marks_for_course(walk, "261", "12")


# --- the answers ------------------------------------------------------------


def test_tests_are_listed_under_their_result_and_not_added_twice():
    m = parse_marks(mark_rows(
        ("Class Tests", 0, 20, "17.25"), ("Class Tests", 1, 20, "18"),
        ("Class Tests", 2, 20, ""), ("Mid-term  Exam", 0, 30, "25.5")), "X")
    tests, mid = m.components
    assert (tests.name, tests.obtained, tests.max, tests.rule) == (
        "Class Tests", 17.25, 20, "Best 3 (Three)")
    assert [(t.name, t.obtained, t.absent) for t in tests.tests] == [
        ("Class Tests 1", 18, False), ("Class Tests 2", None, True)]
    assert (mid.name, mid.tests) == ("Mid-term Exam", [])
    assert (m.course, m.total_obtained, m.total_max) == ("X", 42.75, 50)
    assert (m.total_class, m.present) == (24, 21)


@pytest.mark.parametrize("data", [None, []])
def test_no_marks(data):
    assert parse_marks(data) is None


@pytest.mark.parametrize("data", [{"error": "x"}, [{"Renamed": 1}], "text"])
def test_an_unknown_format_is_an_error(data):
    with pytest.raises(UcamError):
        parse_marks(data)


def test_details_without_anything():
    details = parse_details(None, None, None)
    assert details.model_dump() == {
        "grade": None, "rank": None, "students": None, "average": None, "highest": None,
        "classes": [], "schedule": [], "teacher": None}


def test_there_is_no_standing_before_there_are_marks(ucam):
    overview = ucam.course_details["GetStudentOverviewData"] | {
        "Rank": 0, "SectionAverage": 0.0, "SectionHighest": 0.0}
    details = parse_details(overview, [], {})
    assert (details.rank, details.average, details.highest) == (None, None, None)
    assert details.teacher.name == "Dr. Teacher"


@pytest.mark.parametrize("text, room", [
    ("(Room: 919 (B)) (Room: 919 (B))", "919 (B)"),
    ("(Room: 823(A)) (Room: 101)", "823(A), 101"),
    ("624", "624"), ("", None), (None, None), ("(Room: )", None),
])
def test_room(text, room):
    assert room_of(text) == room
