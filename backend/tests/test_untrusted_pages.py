"""Pages are untrusted input: links the app will open must be web links, and no page
may stall the event loop, which every student shares."""
from __future__ import annotations

import time

import pytest

from app.ucam.endpoints import academic_calendar, faculty, home, marks, notices_uiu
from app.ucam.endpoints.exam_routine import parse_exam_routine
from app.ucam.html import room, web_url
from app.ucam.login import _extract_roll, _find_update_panel, _parse_async_redirect
from app.ucam.navigator import _LINK_RE

BASE = "https://www.uiu.ac.bd/notice/"


@pytest.mark.parametrize("href, expected", [
    ("https://a.test/x", "https://a.test/x"),
    ("http://a.test/x", "http://a.test/x"),
    ("/notice/y/", "https://www.uiu.ac.bd/notice/y/"),
    ("//a.test/x", "https://a.test/x"),
    ("javascript:alert(1)", None),
    (" JaVa\nScript:alert(1)", None),
    ("intent://x#Intent;end", None),
    ("data:text/html,x", None),
    ("https://[bad", None),
    ("", None),
    (None, None),
])
def test_web_url(href, expected):
    assert web_url(BASE, href) == expected


def test_deeply_nested_notices_are_read_quickly():
    html = '<div class="notice"><div class="title"><a href="/notice/x/">T</a></div>' * 2000
    started = time.perf_counter()
    assert notices_uiu.parse_notices(html, page=1).notices
    assert time.perf_counter() - started < 1


def test_notices_with_unusable_links_are_dropped():
    html = "".join(
        f'<div class="notice"><div class="title"><a href="{h}">T</a></div></div>'
        for h in ("javascript:alert(1)", "/notice/ok/", "tel:123"))
    urls = [n.url for n in notices_uiu.parse_notices(html, page=1).notices]
    assert urls == ["https://www.uiu.ac.bd/notice/ok/"]


@pytest.mark.parametrize("src", [
    "javascript:alert('docs.google.com/spreadsheets/')",
    "https://evil.test/docs.google.com/spreadsheets/x",
    "https://docs.google.com.evil.test/spreadsheets/x",
    "https://docs.google.com/forms/x",
])
def test_exam_routines_are_google_sheets_only(src):
    assert parse_exam_routine(f'<iframe src="{src}"></iframe>').routines == []


def test_exam_routine_url_entities_are_decoded():
    html = ('<p>Exam&nbsp;Routine BSCSE</p>'
            '<iframe src="https://docs.google.com/spreadsheets/d/1?a=1&amp;b=2"></iframe>')
    link, = parse_exam_routine(html).routines
    assert link.url == "https://docs.google.com/spreadsheets/d/1?a=1&b=2"
    assert link.label == "Exam Routine BSCSE"


@pytest.mark.parametrize("parse, unit, tail", [
    (parse_exam_routine, "<script ", ""),
    (parse_exam_routine, "<script>", ""),
    (parse_exam_routine, "<iframe ", ""),
    (parse_exam_routine, "<", ""),
    (room, "(Room:", ""),
    (marks._clock, "1:", ""),
    (lambda t: faculty.parse_teachers([{"Value": "1", "Text": t}]), "a (", ")"),
    (faculty._ROOM_NOTE_RE.fullmatch, "Room: ", ""),
    (home._parse_terms, "1 - a ", "(b("),
    (home._parse_terms, " ", "x("),
    (_find_update_panel, "PageRequestManager._initialize(", ""),
    (_find_update_panel, "PageRequestManager._initialize([", ""),
    (_extract_roll, 'id="ctl00_MainContainer_Label1"', ""),
    (_extract_roll, "lbtnUserName", ""),
    (_extract_roll, "var roll = ", ""),
    (_parse_async_redirect, "pageRedirect||", ""),
    (_LINK_RE.findall, 'href=".aspx?mmi=', ""),
    (academic_calendar.parse_calendars, "<table>", ""),
    (academic_calendar._parse_dates, "Jan 1 ", ""),
])
def test_hostile_input_parses_in_linear_time(parse, unit, tail):
    text = unit * (200_000 // len(unit)) + tail
    start = time.perf_counter()
    parse(text)
    assert time.perf_counter() - start < 1.5
