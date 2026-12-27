"""An in-process stand-in for the UCAM portal, served through httpx.MockTransport.

It reproduces the behaviour the backend depends on: the async-postback login, the
mmi-tokenized menu (home -> hubs -> leaf pages), empty shells for un-tokenized
pages, bounces to the login page once a session is dead, and the marks page, which
opens with the latest trimester and its first course selected.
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
MARKS = "/Result/ItemWiseDetailsMarksForStudentV2.aspx"
ROUTINES = "/Scheduler/WeeklyRoutineViewer.aspx"
PHOTO = "/Images/photo.jpg"

TRUSTED = "/Security/LoggedInUserTrustedDevice.aspx"

# The token of each menu entry; the pages it leads to carry the same one.
TOKEN = "ab12"
SCHEDULER_TOKEN = "cd34"  # its menu entry has the address of "Registration"

# Hub page -> the leaf pages it links to, in menu order.
REGISTRATION_HUB = "/Registration/RegistrationHome.aspx"
MENU = {
    "/Bill/BillHome.aspx": [BILL],
    "/COE/COEHome.aspx": ["/COE/TranscriptApply.aspx"],
    "/Admin/AdminHome.aspx": ["/Admin/PasswordChangeByUser.aspx"],
    REGISTRATION_HUB: [
        ADVISING, HISTORY, "/Student/StudentManagementHome.aspx"],
    "/GradeSheetAdmin/GradeSheetHome.aspx": [MARKS],
}
# Pages the menu links to that aren't hubs, before the hubs.
LEAVES = [TRUSTED, "/Student/TransportRegistration.aspx", "/Student/GymRegistration.aspx"]

TRIMESTERS = {"261": "Spring 2026", "253": "Fall 2025"}
_TRIMESTER_FIELD = "ctl00$MainContainer$ddlAcaCalBatch"
_COURSE_FIELD = "ctl00$MainContainer$ddlCourse"

LOGIN_PAGE = (
    '<form name="frmLogIn"><input type="hidden" name="__VIEWSTATE" value="v"/>'
    '<div id="upMain"><input name="logMain$UserName"/></div></form>'
)


def _links(paths, token: str = TOKEN) -> str:
    return "".join(f'<a href="{p}?mmi={token}">{p}</a>' for p in paths)


def _rows(rows) -> str:
    return "".join(
        "<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows
    )


def mark_rows(*marks: tuple[str, int, float, str]) -> list[dict]:
    """Rows of GetStudentCourseData from (item, test number, maximum, mark)."""
    items = list(dict.fromkeys(item for item, *_ in marks))
    return [
        {"ExamTemplateBasicItemId": items.index(item), "ExamTemplateBasicItemName": item,
         "ExamTemplateBasicItemMark": float(maximum), "AssessNo": test, "Marks": mark,
         "ExamMarkTypeId": 1 if mark else 2,
         "CalculationType": "Best 3 (Three)" if item == "Class Tests" and not test else "",
         "TotalClass": 24, "PresentCount": 21}
        for item, test, maximum, mark in marks
    ]


def _attendance(number, date, entered, status, punched="") -> dict:
    return {"SL": number, "AttendanceDate": date and f"{date}T00:00:00",
            "EntryDate": entered and f"{entered}T00:00:00", "Status": status,
            "PhotoPath": punched}


def slot(day: str, start: str, minutes: int, kind: str, details: str) -> dict:
    return {"ID": "C_1", "Day": day, "StartTimeStr": start, "DurationMin": minutes,
            "Type": kind, "Details": details, "IsLocked": True}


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
                {"NoticeId": 7, "NoticeTitle": "Exam", "NoticeDescription": "d",
                 "Type": "General", "PostedBy": "Office",
                 "PostedDate": "/Date(1719000000000)/", "FilePath": None},
            ]),
        }
        self.method_payloads: list[dict] = []
        self.menu = {hub: list(leaves) for hub, leaves in MENU.items()}
        self.courses = {"261": ["11", "12", "13"], "253": ["21"]}
        self.unmarked: set[str] = set()  # course values with no marks entered
        self.course_details: dict[str, object] = {
            "GetStudentOverviewData": {
                "GradeLabel": "-", "TotalMark": 27.5, "TotalPossible": 50.0, "Rank": 4,
                "TotalStudents": 38, "SectionAverage": 24.1, "SectionHighest": 41.0,
                "TeacherName": "Dr. Teacher", "TeacherCode": "DrT", "TeacherDesig": "DrT",
                "TeacherEmail": "teacher@example.com", "TeacherRoom": "919 (B)",
                "CounselingDays": [{
                    "DayName": "Sunday", "DayOrder": 2, "TimeSlots": ["09:50 AM - 11:10 AM"],
                    "RoomNo": "(Room: 919 (B)) (Room: 919 (B))"}],
            },
            "GetStudentAttendanceData": [
                _attendance(1, "2026-02-01", "2026-02-01", "P", "08:31:07 AM"),
                _attendance(2, "2026-02-03", "2026-02-03", "A"),
                _attendance(3, "2026-02-08", None, ""),  # not held yet
                _attendance(None, None, None, ""),
            ],
            "GetStudentClassSchedule": {
                "Schedule": [
                    {"DayName": "Sunday", "Time": "08:30 AM - 09:50 AM", "RoomNo": "624"}],
                "TeacherInfo": {"TeacherName": "Dr.  Teacher ", "TeacherCode": "DrT"}},
        }
        self.teachers = {"118": {"31": "Dr. Zed  Teacher (DrZT)", "9": "A.B. Teacher (ABT)"}}
        self.weeks: dict[int, list[dict]] = {31: [
            slot("Sunday", "13:51", 80, "Counseling", " (Room: 919 (B)) (Room: 919 (B))"),
            slot("Sunday", "08:30", 79, "Class", "CSE 2217 (A) (Room: 524)"),
            slot("Saturday", "09:51", 50, "Office", "OBE Meeting (Room: 919 B)")]}
        self.balance = "-25"
        self.rejected_tokens: set[str] = set()  # UCAM answers with the login page
        self.redirects: dict[str, str] = {}  # path -> Location
        self.photo_paths = {PHOTO}
        self.photo = b"\xff\xd8\xff photo"
        self.login_redirect = f"{HOME}?mmi=ab12"
        self.last_request: httpx.Request | None = None
        self.roll = ROLL
        self.header = ""  # the ID in the header of each page, if not that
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
        if self.dead or request.url.params.get("mmi") in self.rejected_tokens:
            return httpx.Response(302, headers={"location": LOGIN})
        if path in self.bodies:
            return httpx.Response(200, text=self.bodies[path], headers=HTML)
        if path in self.redirects:
            return httpx.Response(302, headers={"location": self.redirects[path]})
        if path in self.photo_paths:
            return httpx.Response(
                200, content=self.photo, headers={"content-type": "image/jpeg"})
        if path.startswith(MARKS + "/"):
            sent = json.loads(request.content)
            self.method_payloads.append(sent)
            return httpx.Response(
                200, json={"d": self.marks_method(path.rsplit("/", 1)[1], **sent)})
        if path.startswith(HOME + "/"):
            self.method_payloads.append(json.loads(request.content))
            return httpx.Response(200, json={"d": self.methods[path.rsplit("/", 1)[1]]})
        if path == HOME:
            return self._page(self._home())
        if path == EXAM:
            return self._page(self._exam(), header=False)
        if request.method == "GET" and "mmi=" not in str(request.url):
            return self._page("<html>empty shell</html>", header=False)
        if path.startswith(ROUTINES + "/"):
            sent = json.loads(request.content)
            self.method_payloads.append(sent)
            return httpx.Response(
                200, json={"d": self.routine_method(path.rsplit("/", 1)[1], **sent)})
        if request.url.params["mmi"] == SCHEDULER_TOKEN:
            return self._page(
                self.routines_page() if path == ROUTINES
                else _links([ROUTINES] if path == REGISTRATION_HUB else [], SCHEDULER_TOKEN))
        if path in self.menu:
            return self._page(_links([*LEAVES, *self.menu, *self.menu[path]]))
        if path == TRUSTED:
            self.dead = True  # what following its wrong links comes to
            return self._page("<html>your devices</html>")
        if path == HISTORY:
            return self._page(self._history())
        if path == ADVISING:
            return self._page(self._advising())
        if path == BILL:
            return self._page(self._bill())
        if path == MARKS:
            return self._marks(request)
        return self._page("<html>some other page</html>")

    def _page(self, body: str, *, header: bool = True) -> httpx.Response:
        if header:
            body = f'<a id="ctl00_lbtnUserName" href="#">{self.header or self.roll}</a>{body}'
        return httpx.Response(200, text=body, headers=HTML)

    # -- pages -------------------------------------------------------------
    def _login(self, request: httpx.Request) -> httpx.Response:
        if request.method == "GET":
            return self._page(LOGIN_PAGE, header=False)
        form = parse_qs(request.content.decode())
        if form["logMain$Password"] == ["wrong"]:
            return httpx.Response(200, text="1|#||4|9|updatePanel|upMain|bad login|")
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
            + '<tr title="Final Year Design Project - I"><td>CSE 4000A (I)</td>'
              "<td>11:11 AM-01:40 PM</td></tr>"
            + "</table>" + _links([*LEAVES, *self.menu])
            + _links([REGISTRATION_HUB], SCHEDULER_TOKEN)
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
            _span("lblCGPA", "3.29")
            + '<table id="ctl00_MainContainer_gvCoursePreRegistration">'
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
        if request.method != "POST":
            return self._page(self.marks_page("261"))
        form = {k: v[0] for k, v in parse_qs(request.content.decode()).items()}
        if form.get("__VIEWSTATE") not in self.courses:
            return httpx.Response(500, text="Validation of viewstate failed")
        return self._page(self.marks_page(form[_TRIMESTER_FIELD]))

    def marks_page(self, trimester: str) -> str:
        def options(pairs, chosen):
            return '<option value="0">-- Select --</option>' + "".join(
                f'<option value="{v}"{" selected" if v == chosen else ""}>{lbl}</option>'
                for v, lbl in pairs
            )

        ids = self.courses[trimester]
        courses = [(c, f"CSE {c}: Course {c}") for c in ids]
        return (
            f'<input type="hidden" name="__VIEWSTATE" value="{trimester}"/>'
            f'<select name="{_TRIMESTER_FIELD}">{options(TRIMESTERS.items(), trimester)}</select>'
            f'<select name="{_COURSE_FIELD}">{options(courses, ids[0])}</select>'
        )

    def marks_method(self, name: str, sectionId: int) -> str:
        assert isinstance(sectionId, int)
        if name == "GetStudentCourseData":
            rows = [] if str(sectionId) in self.unmarked else mark_rows(
                ("Class Tests", 0, 20, "15.5"), ("Class Tests", 1, 20, "15.5"),
                ("Class Tests", 2, 20, ""), ("Mid-term  Exam", 0, 30, f"{sectionId}.00"))
            return json.dumps(rows)
        return json.dumps(self.course_details[name])

    def routines_page(self) -> str:
        """Opens with the latest trimester, which has no timetables yet."""
        return (
            '<span id="ctl00_lblCurrent">263 - Fall 2026 (Semester), '
            "263 - Fall 2026 (Trimester)</span>"
            '<select name="ctl00$MainContainer$ddlSemester" id="ddlSemester">'
            '<option selected="selected" value="119">271 - Spring 2027</option>'
            '<option value="118">263 - Fall 2026</option>'
            '<option value="116">262 - Summer 2026</option></select>'
        )

    def routine_method(self, name: str, acId: int, targetFacultyID: int | None = None):
        assert isinstance(acId, int)
        if name == "GetFacultyList":
            return [{"__type": "ListItem", "Value": value, "Text": text}
                    for value, text in self.teachers.get(str(acId), {}).items()]
        assert name == "GetRoutineDataForViewer" and isinstance(targetFacultyID, int)
        return self.weeks.get(targetFacultyID, [])
