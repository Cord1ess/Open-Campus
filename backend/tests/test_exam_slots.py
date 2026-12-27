"""Exam slots from the routines UIU publishes as Google sheets. A sheet that isn't
understood completely must give no courses."""
from __future__ import annotations

import csv
import io
import time

import httpx
import pytest

from app.ucam import http as ucam_http
from app.ucam.endpoints import exam_slots
from app.ucam.endpoints.exam_slots import parse_sheet
from app.ucam.session import UcamSessionExpired

from .fake_ucam import EXAM

KEYS = {name: f"2PACX-{name}-{'x' * 20}" for name in ("bba", "cse")}


def _csv(rows: list[list[str]]) -> str:
    out = io.StringIO()
    csv.writer(out).writerows(rows)
    return out.getvalue()


def by_day() -> list[list[str]]:
    rows = [["Tentative Mid-Term and Final Exam Routine, BBA"], ["Spring 2027 Trimester"], [],
            ["Day", "Morning (Time 1)", "", "", "Noon (Time 2)", "", "",
             "Afternoon (Time 3)", ""]]
    for day in range(1, 8):
        rows += [[str(day), f"MGT 110{day}", "Management", "", f"FIN 220{day}/\nFIN 230{day}",
                  "Finance I/ II", "", f"ACN 330{day}", "Accounting"], []]
    rows[4][7] = rows[4][1]  # one course in two slots of day 1
    return rows


def grid() -> list[list[str]]:
    rows = [["MID EXAM", "", "", "REVISED EXAM TEMPLATE FOR SPRING 2027 TRIMESTER"],
            ["Day", "Time", "", "Courses", "", "Day", "Time", ""]]
    clocks = ("9:00 -11:00 AM", "11:45 -1:45 PM", "2:30 - 4:30 PM")
    for i in range(21):
        day = f"Day {i // 3 + 1}" if i % 3 == 0 else ""
        slot, clock = f"T{i % 3 + 1}", clocks[i % 3]
        rows.append([day, slot, clock, f"CSI {301 + i}/CSE {4001 + i} (BSCSE)", "",
                     day, slot, clock])
    rows[2][4] = "CSE 4811 (BSCSE) DS 4213 (BSDS) (Only Final Exam)"
    rows.append(["", "", "If the examination is held on Friday: Slot 1: 8:30 AM – 10:30 AM"])
    return rows


def matrix() -> list[list[str]]:
    days = ["Mid/\nFinal", ""] + [c for d in range(1, 8) for c in (f"Day {d}", "", "")]
    rows = [["", "Department of EEE"], ["Trimester: Spring 2027"], days,
            ["", ""] + ["Time 1", "Time 2", "Time 3"] * 7]
    for i in range(21):
        rows.append(["", str(i + 1)] + [""] * i + [f"EEE\n{2001 + i}"])
    rows.append(["Time 1: 9:00 AM - 11:00 AM", "", "Time 2: 11:30 AM - 01:30 PM", "",
                 "Time 3: 02:00 PM - 04:00 PM"])
    return rows


def _read(rows: list[list[str]]) -> dict[str, tuple[list[tuple[int, int]], bool]]:
    return {c.code: ([(s.day, s.slot) for s in c.slots], c.only_final)
            for c in parse_sheet(_csv(rows)).courses}


def test_a_list_by_day():
    courses = _read(by_day())
    assert len(courses) == 27
    assert courses["MGT 1101"] == ([(1, 1), (1, 3)], False)  # depends on the section
    assert courses["FIN 2207"] == courses["FIN 2307"] == ([(7, 2)], False)
    assert parse_sheet(_csv(by_day())).times == []


def test_a_grid_with_several_courses_in_a_cell():
    sheet = parse_sheet(_csv(grid()))
    assert sheet.trimester == "Spring 2027"
    assert [(t.start, t.end) for t in sheet.times] == [(540, 660), (705, 825), (870, 990)]
    courses = _read(grid())
    assert courses["CSE 4811"] == courses["DS 4213"] == ([(1, 1)], True)
    assert courses["CSI 321"] == courses["CSE 4021"] == ([(7, 3)], False)


def test_a_matrix_by_trimester():
    sheet = parse_sheet(_csv(matrix()))
    assert [(t.start, t.end) for t in sheet.times] == [(540, 660), (690, 810), (840, 960)]
    assert _read(matrix())["EEE 2005"] == ([(2, 2)], False)


def _set(rows, row, col, text):
    rows[row][col] = text
    return rows


@pytest.mark.parametrize("rows", [
    _set(by_day(), 6, 0, ""),  # a course without a day
    _set(by_day(), 6, 0, "8"),
    _set(by_day(), 6, 2, "moved from MKT 9999"),  # a code that isn't in a slot
    _set(by_day(), 3, 7, "Evening"),
    _set(grid(), 5, 0, ""),  # the second day isn't named
    _set(grid(), 5, 5, "Day 3"),  # the final exam is on another day than the mid-term
    _set(grid(), 6, 1, "T3"),
    _set(grid(), 2, 4, "CSE 4811 (Only Mid Exam)"),
    _set(grid(), -1, 2, "CSE 9999 will be on Day 2"),
    grid()[:12],
    _set(matrix(), 3, 4, ""),
    _set(matrix(), 2, 5, "Day 4"),
    by_day()[:10],  # too few courses
    [["Spring 2027"], ["Course", "Exam"], ["CSE 1111", "Day 1"]],
])
def test_a_sheet_that_is_not_understood_gives_no_courses(rows):
    sheet = parse_sheet(_csv(rows))
    assert (sheet.trimester, sheet.courses, sheet.times) == ("Spring 2027", [], [])


@pytest.mark.parametrize("title", ["", "Fall 2026 and Spring 2027 Trimester"])
def test_a_sheet_of_an_unclear_trimester_is_not_used(title):
    sheet = parse_sheet(_csv(_set(by_day(), 1, 0, title)))
    assert (sheet.trimester, sheet.courses) == (None, [])


@pytest.mark.parametrize("text", [
    "", '"' * 200_000, "," * 200_000, "\n" * 200_000, "Spring 2027\nDay,Time\n" + "Day " * 50_000,
    "Spring 2027\n" + "(Time " * 30_000, "Spring 2027\nDay,Time\n" + "AB 1" * 50_000,
    "Spring 2027\nDay,Time\n" + "Time 1:" * 25_000])
def test_a_hostile_sheet_is_read_in_linear_time(text):
    start = time.perf_counter()
    try:
        assert parse_sheet(text).courses == []
    except csv.Error:  # a cell over the csv module's limit: the sheet counts as unreadable
        pass
    assert time.perf_counter() - start < 1.5


# --- Fetching ---------------------------------------------------------------

@pytest.fixture
def google(ucam, monkeypatch):
    """Google with two sheets, the way it redirects to them. `google.answers` can be
    changed; `google.asked` has every request."""
    class Google:
        answers = {KEYS["bba"]: _csv(by_day()), KEYS["cse"]: _csv(grid())}
        asked: list[httpx.Request] = []

        def __call__(self, request: httpx.Request) -> httpx.Response:
            self.asked.append(request)
            if request.url.host == "docs.google.com":
                key = request.url.path.split("/")[4]
                return httpx.Response(307, headers={
                    "location": f"https://doc-10-5c-sheets.googleusercontent.com/pub/{key}"})
            answer = self.answers[request.url.path.rsplit("/", 1)[1]]
            if isinstance(answer, httpx.Response):
                return answer
            return httpx.Response(
                200, content=answer.encode(), headers={"content-type": "text/csv; charset=utf-8"})

    fake = Google()
    fake.answers, fake.asked = dict(Google.answers), []
    new_client = ucam_http.new_sheets_client

    def new_fake_client():
        client = new_client()
        client._transport, client._mounts = httpx.MockTransport(fake), {}
        return client

    monkeypatch.setattr(exam_slots, "new_sheets_client", new_fake_client)
    ucam.bodies[EXAM] = "".join(
        f'<p>Exam Routine {name.upper()}</p>'
        f'<iframe src="https://docs.google.com/spreadsheets/d/e/{key}/pubhtml"></iframe>'
        for name, key in KEYS.items())
    return fake


async def test_the_sheets_are_read_once_for_everyone(api, ucam, google):
    sheets = (await api.get("/student/exam-slots")).json()["sheets"]
    assert [(s["label"], s["trimester"], len(s["courses"])) for s in sheets] == [
        ("Exam Routine BBA", "Spring 2027", 27), ("Exam Routine CSE", "Spring 2027", 44)]
    assert sheets[1]["url"].endswith("/pubhtml") and sheets[1]["read_at"]
    assert {"code": "CSE 4001", "slots": [{"day": 1, "slot": 1}], "only_final": False} in (
        sheets[1]["courses"])
    asked = len(google.asked)
    ucam.reset_log()
    assert (await api.get("/student/exam-slots")).json()["sheets"] == sheets
    assert (ucam.calls, len(google.asked)) == (0, asked)


async def test_google_learns_nothing_about_the_student(api, google):
    token = api.headers["Authorization"].split()[1]
    await api.get("/student/exam-slots")
    assert len(google.asked) == 4
    for request in google.asked:
        assert not {"cookie", "authorization", "referer", "x-forwarded-for"} & set(request.headers)
        assert token not in str(request.url)


@pytest.mark.parametrize("answer", [
    httpx.Response(404), httpx.Response(200, text="<html>Sign in</html>"), "nonsense",
    "x" * (exam_slots._MAX_SHEET_BYTES + 1),
    httpx.Response(302, headers={"location": "https://attacker.com/"})])
async def test_a_sheet_that_fails_leaves_its_link_and_the_others(api, google, answer):
    google.answers[KEYS["bba"]] = answer
    bba, cse = (await api.get("/student/exam-slots")).json()["sheets"]
    assert (bba["label"], bba["courses"]) == ("Exam Routine BBA", [])
    assert bba["url"] and len(cse["courses"]) == 44
    assert all(r.url.host != "attacker.com" for r in google.asked)


async def test_only_published_sheets_are_asked_for(api, ucam, google):
    ucam.bodies[EXAM] = (
        '<iframe src="https://docs.google.com/spreadsheets/d/private-sheet/edit"></iframe>')
    sheet, = (await api.get("/student/exam-slots")).json()["sheets"]
    assert sheet["courses"] == [] and google.asked == []


async def test_an_expired_session_is_only_that_students_problem(session, ucam, google):
    ucam.dead = True
    with pytest.raises(UcamSessionExpired):
        await exam_slots.fetch_exam_slots(session)
    ucam.dead = False
    assert len((await exam_slots.fetch_exam_slots(session)).sheets) == 2


async def test_needs_a_login(anon):
    assert (await anon.get("/student/exam-slots")).status_code == 401


@pytest.mark.parametrize("url", [
    "http://docs.google.com/x", "https://docs.google.com.attacker.com/",
    "https://attacker.com/-sheets.googleusercontent.com", "https://googleusercontent.com/",
    "https://sheets.googleusercontent.com.attacker.com/", "https://docs.google.com:8443/",
    "https://accounts.google.com/", "http://169.254.169.254/"])
def test_only_google_sheets_are_reached(url):
    assert not ucam_http.is_sheets_url(httpx.URL(url))
