"""An in-process stand-in for the UCAM portal, served through httpx.MockTransport.

It reproduces the behaviour the backend depends on: the async-postback login, the
mmi-tokenized menu (home -> hubs -> leaf pages), empty shells for un-tokenized
pages, bounces to the login page once a session is dead, and the cascading marks
form, whose postbacks are validated against the __VIEWSTATE they were issued with.
"""
from __future__ import annotations

import asyncio
import json
from urllib.parse import parse_qs, quote

import httpx

ROLL = "0112330000"
HTML = {"content-type": "text/html; charset=utf-8"}

HOME = "/Security/StudentHome.aspx"
LOGIN = "/Security/Login.aspx"
HISTORY = "/Student/StudentCourseHistory.aspx"
EXAM = "/Student/ExamRoutineViewer.aspx"
ADVISING = "/Registration/PreAdvising.aspx"
BILL = "/Bill/StudentGeneralBillV2.aspx"
MARKS = "/Result/ItemWiseDetailsMarksForStudent.aspx"
PHOTO = "/Images/photo.jpg"

# Hub page -> the leaf pages it links to, in menu order.
MENU = {
    "/Student/StudentHub.aspx": [HISTORY, "/Student/Profile.aspx"],
    "/Registration/RegistrationHome.aspx": [ADVISING],
    "/Result/ResultHome.aspx": [MARKS],
    "/Bill/BillHome.aspx": [BILL],
    "/Library/LibraryHome.aspx": ["/Library/Loans.aspx"],
}

TRIMESTERS = {"261": "Spring 2026", "253": "Fall 2025"}
_TRIMESTER_FIELD = "ctl00$MainContainer$ddlAcaCalBatch"
_COURSE_FIELD = "ctl00$MainContainer$ddlCourse"

LOGIN_PAGE = (
    '<form name="frmLogIn"><input type="hidden" name="__VIEWSTATE" value="v"/>'
    '<div id="upMain"><input name="logMain$UserName"/></div></form>'
)


def _links(paths) -> str:
    return "".join(f'<a href="{p}?mmi=ab12">{p}</a>' for p in paths)


def _rows(rows) -> str:
    return "".join(
        "<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows
    )


def _span(name: str, text: str) -> str:
    return f'<span id="ctl00_MainContainer_{name}">{text}</span>'


class FakeUcam:
    def __init__(self) -> None:
        self.log: list[str] = []
        self.dead = False  # session expired: every page bounces to the login form
        self.failing: set[str] = set()  # paths that time out ("*" = all)
        self.status: dict[str, int] = {}  # path -> forced HTTP status
        self.bodies: dict[str, str] = {}  # path -> replacement HTML
        self.methods: dict[str, object] = {
            "GetStudentResultSummary": [
                {"AcademicCalenderID": 113, "Year": 2025, "TypeName": "Fall",
                 "GPA": 3.85, "TranscriptCGPA": 3.29},
            ],
            "GetStudentAttendanceSummary": [
                {"FormalCode": "CSE 3411", "Title": "System Analysis",
                 "SectionName": "A", "AbsentCount": 3, "PresentCount": 21,
                 "TotalClassHeld": 24, "RemainClass": 0},
            ],
            "GetNotice": json.dumps([
                {"NoticeId": "7", "NoticeTitle": "Exam", "NoticeDescription": "d",
                 "Type": "General", "PostedBy": "Office",
                 "PostedDate": "/Date(1719000000000)/", "FilePath": None},
            ]),
        }
        self.method_payloads: list[dict] = []
        self.menu = {hub: list(leaves) for hub, leaves in MENU.items()}
        self.courses = {"261": ["11", "12", "13"], "253": ["21"]}
        self.unmarked: set[str] = set()  # course values with no marks entered
        self.balance = "-25"
        self.redirects: dict[str, str] = {}  # path -> Location
        self.photo_paths = {PHOTO}
        self.photo = b"\xff\xd8\xff photo"
        self.login_redirect = f"{HOME}?mmi=ab12"
        self.last_request: httpx.Request | None = None
        self.roll = ROLL
        self.latency = 0.0

    # -- bookkeeping -------------------------------------------------------
    @property
    def calls(self) -> int:
        return len(self.log)

    def reset_log(self) -> None:
        self.log.clear()

    # -- transport ---------------------------------------------------------
    async def __call__(self, request: httpx.Request) -> httpx.Response:
        path = request.url.path
        assert request.url.scheme == "https", "sent unencrypted"
        self.last_request = request
        self.log.append(f"{request.method} {path}")
        if self.latency:
            await asyncio.sleep(self.latency)
        if path in self.failing or "*" in self.failing:
            raise httpx.ReadTimeout("timed out", request=request)
        if path in self.status:
            return httpx.Response(self.status[path], text="error", headers=HTML)
        if path == LOGIN:
            return self._login(request)
        if self.dead:
            return httpx.Response(302, headers={"location": LOGIN})
        if path in self.bodies:
            return httpx.Response(200, text=self.bodies[path], headers=HTML)
        if path in self.redirects:
            return httpx.Response(302, headers={"location": self.redirects[path]})
        if path in self.photo_paths:
            return httpx.Response(
                200, content=self.photo, headers={"content-type": "image/jpeg"})
        if path.startswith(HOME + "/"):
            self.method_payloads.append(json.loads(request.content))
            return httpx.Response(200, json={"d": self.methods[path.rsplit("/", 1)[1]]})
        if path == HOME:
            return self._page(self._home())
        if path == EXAM:
            return self._page(self._exam())
        if request.method == "GET" and "mmi=" not in str(request.url):
            return self._page("<html>empty shell</html>")
        if path in self.menu:
            return self._page(_links([*self.menu, *self.menu[path]]))
        if path == HISTORY:
            return self._page(self._history())
        if path == ADVISING:
            return self._page(self._advising())
        if path == BILL:
            return self._page(self._bill())
        if path == MARKS:
            return self._marks(request)
        return self._page("<html>some other page</html>")

    @staticmethod
    def _page(body: str) -> httpx.Response:
        return httpx.Response(200, text=body, headers=HTML)

    # -- pages -------------------------------------------------------------
    def _login(self, request: httpx.Request) -> httpx.Response:
        if request.method == "GET":
            return self._page(LOGIN_PAGE)
        form = parse_qs(request.content.decode())
        if form["logMain$Password"] == ["wrong"]:
            return httpx.Response(200, text="9|updatePanel|upMain|bad login|")
        self.dead = False
        return httpx.Response(
            200,
            text=f"9|pageRedirect||{quote(self.login_redirect, safe='')}|",
            headers={"content-type": "text/plain",
                     "set-cookie": ".ASPXAUTH=ticket; path=/; secure"},
        )

    def _home(self) -> str:
        return (
            _span("Label1", self.roll) + _span("SI_Name", "Test Student")
            + f'<img id="ctl00_MainContainer_SI_Image" src="{PHOTO}"/>'
            + '<input type="hidden" id="ctl00_MainContainer_hdnProgramId" value="3"/>'
            + '<span id="ctl00_lblCurrent">261 - Spring 2026 (Semester), '
              "261 - Spring 2026 (Trimester)</span>"
            + '<span id="ctl00_lblRegistration">262 - Summer 2026 (Trimester), '
              "263 - Fall 2026 (Semester)</span>"
            + _span("Status_CGPA", "3.29") + _span("Status_CompletedCr", "90")
            + _span("FI_CurrentBalance", "-25 Tk.")
            + _span("FI_TotalBilled", "455,653 Tk.")
            + _span("lblAdvisorName", "Dr. Advisor")
            + '<table id="ctl00_MainContainer_Class_Schedule">'
            + _rows([["Saturday"], ["CSE 3411 (A)", "08:30 AM-09:50 AM"],
                     ["Tuesday"], ["CSE 3411 (A)", "08:30 AM-09:50 AM"]])
            + "</table>" + _links(self.menu)
        )

    @staticmethod
    def _exam() -> str:
        return (
            "<script>var x = 'Exam Routine junk';</script>"
            "<h3>Exam Routine BSCSE &amp; BSDS Summer 2026</h3>"
            '<iframe src="https://docs.google.com/spreadsheets/d/e/one/pubhtml"></iframe>'
            '<iframe src="https://example.com/other"></iframe>'
            "<h3>Exam Routine BBA Summer 2026</h3>"
            '<iframe src="https://docs.google.com/spreadsheets/d/e/two/pubhtml"></iframe>'
        )

    @staticmethod
    def _history() -> str:
        return (
            _span("lblStudentProgram", "BSCSE") + _span("lblCGPA", "3.29")
            + _span("lblCompletedCr", "90.00")
            + '<table id="ctl00_MainContainer_gvRegisteredCourse">'
            + _rows([["253", "CSE 2213", "Discrete Math", "3.00", "A-", "3.67", "Passed"],
                     ["261", "CSE 3411", "System Analysis", "3.00", "", "", "Running"]])
            + '</table><table id="ctl00_MainContainer_gvResult">'
            + _rows([["253", "12", "3.5", "3.2", "12", "3.85", "3.29"]]) + "</table>"
        )

    @staticmethod
    def _advising() -> str:
        return (
            '<table id="ctl00_MainContainer_gvCoursePreRegistration">'
            + _rows([["1", "CSE 4181", "Mobile Apps", "3", "--", "10th", "Yes", ""]])
            + '</table><table id="ctl00_MainContainer_gvTakenCourse">'
            + _rows([["1", "CSE 2213", "Discrete Math", "3", "A-", "Core", "3rd"]])
            + "</table>"
        )

    def _bill(self) -> str:
        return (
            f'<input id="ctl00_MainContainer_txtBalance" value="{self.balance}"/>'
            '<table id="ctl00_MainContainer_gvStudentBillView">'
            + _rows([["1", "Tuition Fee", "CSE 2217", "3", "19,500", "0", "0",
                      "[261] Spring 2026", "25-Feb-26", ""]])
            + "</table><a onclick=\"ShowGatewayModal(1,'bk')\">pay</a>"
        )

    def _marks(self, request: httpx.Request) -> httpx.Response:
        trimester = course = ""
        if request.method == "POST":
            form = {k: v[0] for k, v in parse_qs(request.content.decode()).items()}
            issued = form.get("__VIEWSTATE", "").split("|")
            if len(issued) != 2:
                return httpx.Response(500, text="Validation of viewstate failed")
            trimester = form.get(_TRIMESTER_FIELD, "")
            if form.get("__EVENTTARGET") == _COURSE_FIELD:
                course = form.get(_COURSE_FIELD, "")
                # Event validation: only options rendered into that page may post.
                if trimester != issued[0] or course not in self.courses[trimester]:
                    return httpx.Response(500, text="Invalid postback argument")
        return self._page(self.marks_page(trimester, course))

    def marks_page(self, trimester: str = "", course: str = "") -> str:
        sel = ' selected="selected"'

        def options(pairs, chosen):
            return '<option value="0">-- Select --</option>' + "".join(
                f'<option value="{v}"{sel if v == chosen else ""}>{lbl}</option>'
                for v, lbl in pairs
            )

        courses = [(c, f"CSE {c}: Course {c}") for c in self.courses.get(trimester, [])]
        html = (
            f'<input type="hidden" name="__VIEWSTATE" value="{trimester}|{course}"/>'
            f'<select name="{_TRIMESTER_FIELD}">{options(TRIMESTERS.items(), trimester)}</select>'
            f'<select id="ctl00_MainContainer_ddlCourse" name="{_COURSE_FIELD}">'
            f"{options(courses, course)}</select>"
        )
        if course and course not in self.unmarked:
            html += (
                '<div id="ctl00_MainContainer_pnStudentMarkDisEntryView"><table>'
                + _rows([["Total Class", "Present", "Mid-term Exam(30.00)", "Out of (60.00)"],
                         ["24", "21", course, "50"]])
                + "</table></div>"
            )
        return html
