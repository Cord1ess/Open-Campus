"""The marks form walk and the marks-table parser."""
from __future__ import annotations

import asyncio

import pytest

from app.ucam.endpoints import marks
from app.ucam.endpoints.marks import (
    fetch_course_options,
    fetch_marks_for_course,
    fetch_trimester_options,
    parse_course_marks,
)
from app.ucam.navigator import resolve_page_url
from app.ucam.session import UcamSessionExpired, UcamUnknownOption

from .fake_ucam import MARKS

GET, POST = f"GET {MARKS}", f"POST {MARKS}"


@pytest.fixture
async def walk(session, ucam):
    """The session with the marks page already located in the menu."""
    await resolve_page_url(session, MARKS)
    ucam.reset_log()
    return session


async def test_whole_screen_takes_one_request_per_step(walk, ucam):
    await fetch_trimester_options(walk)
    courses = await fetch_course_options(walk, "261")
    results = await asyncio.gather(
        *(fetch_marks_for_course(walk, "261", value) for value, _ in courses))
    assert ucam.log == [GET, POST, *[POST] * 3]
    assert [m.course for m in results] == [label for _, label in courses]
    assert [m.components[0].obtained for m in results] == [11, 12, 13]


async def test_course_without_a_prior_listing(walk, ucam):
    result = await fetch_marks_for_course(walk, "261", "12")
    assert result.components[0].obtained == 12
    assert ucam.log == [GET, POST, POST]


async def test_switching_trimester_back_and_forth(walk, ucam):
    assert (await fetch_marks_for_course(walk, "261", "11")).components[0].obtained == 11
    assert (await fetch_marks_for_course(walk, "253", "21")).components[0].obtained == 21
    assert (await fetch_marks_for_course(walk, "261", "12")).components[0].obtained == 12
    assert ucam.log.count(GET) == 1


async def test_marks_and_courses_are_remembered(walk, ucam):
    await fetch_course_options(walk, "261")
    await fetch_marks_for_course(walk, "261", "11")
    ucam.reset_log()
    await fetch_course_options(walk, "261")
    await fetch_marks_for_course(walk, "261", "11")
    assert ucam.calls == 0


async def test_no_marks_is_remembered_briefly(walk, ucam, monkeypatch):
    ucam.unmarked.add("12")
    assert await fetch_marks_for_course(walk, "261", "12") is None
    ucam.reset_log()
    assert await fetch_marks_for_course(walk, "261", "12") is None
    assert ucam.calls == 0

    ucam.unmarked.clear()  # the teacher enters them
    monkeypatch.setattr(marks, "_NO_MARKS_TTL_SECONDS", 0)
    assert (await fetch_marks_for_course(walk, "261", "12")).components
    assert ucam.log == [POST]


async def test_rejected_form_state_falls_back_to_a_full_walk(walk, ucam):
    await fetch_course_options(walk, "261")
    walk.marks.trimester_form["__VIEWSTATE"] = "expired"
    ucam.reset_log()
    result = await fetch_marks_for_course(walk, "261", "12")
    assert result.components[0].obtained == 12
    assert ucam.log == [POST, GET, POST, POST]


@pytest.mark.parametrize("shown", [("253", "21"), ("261", "11"), ("261", "")])
async def test_page_showing_another_selection_is_not_trusted(walk, ucam, monkeypatch, shown):
    await fetch_course_options(walk, "261")
    real, wrong = ucam.marks_page, [ucam.marks_page(*shown)]
    monkeypatch.setattr(
        ucam, "marks_page", lambda *a: wrong.pop() if wrong else real(*a))
    result = await fetch_marks_for_course(walk, "261", "12")
    assert (result.course, result.components[0].obtained) == ("CSE 12: Course 12", 12)


async def test_unconfirmed_empty_page_is_not_remembered_as_no_marks(walk, ucam, monkeypatch):
    real = ucam.marks_page
    monkeypatch.setattr(ucam, "marks_page", lambda t="", c="": real(t, ""))
    assert await fetch_marks_for_course(walk, "261", "12") is None
    monkeypatch.setattr(ucam, "marks_page", real)
    assert (await fetch_marks_for_course(walk, "261", "12")).components


async def test_unknown_selections_cost_no_postback(walk, ucam):
    with pytest.raises(UcamUnknownOption):
        await fetch_course_options(walk, "999")
    assert ucam.log == [GET]
    with pytest.raises(UcamUnknownOption):
        await fetch_marks_for_course(walk, "261", "999")
    assert ucam.log == [GET, POST]  # the trimester, to learn its courses
    with pytest.raises(UcamUnknownOption):
        await fetch_marks_for_course(walk, "261", "998")
    assert ucam.log == [GET, POST]


async def test_expiry_during_the_walk_is_reported(walk, ucam):
    await fetch_course_options(walk, "261")
    ucam.dead = True
    with pytest.raises(UcamSessionExpired):
        await fetch_marks_for_course(walk, "261", "12")


# --- the table parser -------------------------------------------------------

HEADER = ["Total Class", "Present", "Attendance(5.00)", "Class Tests(20.00)",
          "Assignment(5.00)", "Mid-term Exam(30.00)", "Out of (60.00)"]


def _panel(*rows: list[str]) -> str:
    body = "".join(
        "<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows)
    return f'<div id="ctl00_MainContainer_pnStudentMarkDisEntryView"><table>{body}</table></div>'


def test_parses_components_attendance_and_total():
    m = parse_course_marks(
        _panel(HEADER, ["24", "21", "4.5", "18", "5", "25", "52.5"]), course_label="X")
    assert (m.course, m.total_class, m.present) == ("X", 24, 21)
    assert [(c.name, c.obtained, c.max) for c in m.components] == [
        ("Attendance", 4.5, 5), ("Class Tests", 18, 20), ("Assignment", 5, 5),
        ("Mid-term Exam", 25, 30)]
    assert (m.total_obtained, m.total_max) == (52.5, 60)


def test_blank_value_stays_under_its_own_header():
    m = parse_course_marks(_panel(HEADER, ["24", "21", "4.5", "", "5", "25", "34.5"]))
    assert [c.obtained for c in m.components] == [4.5, None, 5, 25]
    assert m.total_obtained == 34.5


def test_rows_of_different_length_drop_blanks():
    # A spacer cell in the value row, and breakdown values before the total.
    m = parse_course_marks(_panel(
        ["Total Class", "Present", "Class Tests(20.00)", "Out of (60.00)"],
        ["Class Tests-1(20.00)", "Best 1 (One)"],
        ["", "24", "21", "18", "9", "9", "40"]))
    assert [c.obtained for c in m.components] == [18]
    assert m.total_obtained == 40


@pytest.mark.parametrize("html", ["<html></html>", _panel(HEADER)])
def test_no_marks(html):
    assert not parse_course_marks(html).has_marks


@pytest.mark.parametrize("text, expected", [
    ("Attendance(5.00)", ("Attendance", 5.0)),
    (" Mid-term Exam ( 30 ) ", ("Mid-term Exam", 30.0)),
    ("Best 2 (Two)", ("Best 2 (Two)", None)),
    ("CT (best 2) (20.00)", ("CT (best 2)", 20.0)),
    ("Odd (1.2.3)", ("Odd (1.2.3)", None)),
    ("Total Class", ("Total Class", None)),
])
def test_label_and_maximum(text, expected):
    assert marks._split_label_max(text) == expected


def test_selected_option_names_the_course():
    # `selected` may be rendered with or without a value.
    for attr in ('selected="selected"', "selected"):
        html = (f'<select name="ctl00$MainContainer$ddlCourse"><option value="1">A</option>'
                f'<option value="2" {attr}>B</option></select>')
        assert parse_course_marks(html, course_label="A").course == "B"
