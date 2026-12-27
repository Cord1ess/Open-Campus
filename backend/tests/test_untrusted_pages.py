"""Pages are untrusted input: links the app will open must be web links, and no page
may stall the event loop, which every student shares."""
from __future__ import annotations

import time

import pytest

from app.ucam.endpoints import academic_calendar, bill, faculty, home, marks, notices_uiu
from app.ucam.endpoints.exam_routine import parse_exam_routine
from app.ucam.endpoints.home import extract_roll
from app.ucam.html import UnreadablePage, room, web_url
from app.ucam.html import parse as parse_page
from app.ucam.login import _find_update_panel, _parse_async_redirect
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


def test_notices_that_forget_a_closing_tag_are_read():
    html = '<div class="notice"><div class="title"><a href="/notice/x/">T</a></div>' * 40
    assert notices_uiu.parse_notices(html, page=1).notices


_BILL = f'<table id="{home.MAIN}gvStudentBillView">'


@pytest.mark.parametrize("html", [
    _BILL + "<tr><td>x<table>" * 800,
    _BILL + "<tr><td>x<table>" * 9000,
    "<div>" * 100_000,
    "<div></x>" * 100_000,
    "<b>" * 25_000,
    "<p>x" * 40_000,
])
def test_a_page_built_to_hang_the_server_is_refused_quickly(html):
    started = time.perf_counter()
    for parse in (home.parse_home, bill.parse_bill):
        with pytest.raises(UnreadablePage):
            parse(html)
    assert time.perf_counter() - started < 1.5


def test_text_with_many_angle_brackets_is_not_taken_for_tags():
    assert parse_page("<p>" + "1 < 2 " * 40_000 + "</p>").css_first("p") is not None


def test_a_program_id_that_is_no_number_is_left_out():
    html = f'<input id="{home.MAIN}hdnProgramId" value="²">'
    assert home.parse_home(html).program_id is None


def test_the_worst_page_that_is_still_read_is_read_quickly():
    chain = "<tr><td>x<table>" * 23 + "</table></td></tr>" * 23
    started = time.perf_counter()
    bill.parse_bill(_BILL + chain * 400)
    assert time.perf_counter() - started < 1.5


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
    (extract_roll, 'id="ctl00_MainContainer_Label1"', ""),
    (extract_roll, "lbtnUserName", ""),
    (extract_roll, "var roll = ", ""),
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
