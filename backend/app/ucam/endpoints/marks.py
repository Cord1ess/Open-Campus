"""ItemWiseDetailsMarksForStudentV2.aspx: marks, class standing and attendance dates.

The page itself only provides the dropdowns: the trimesters and, for the one that is
selected, its courses. It opens with the latest trimester selected, and picking
another is a postback. Everything about a course then comes from PageMethods that take
the course's section number, one small JSON answer each.

A course is only looked up if UCAM's own dropdown offered it to this student.
"""
from __future__ import annotations

import json
import logging
import re

import httpx
from pydantic import BaseModel, Field
from selectolax.parser import HTMLParser

from app.schemas.student import (
    ClassMeeting,
    ClassTime,
    Counselling,
    CourseDetails,
    CourseMarks,
    CourseTimes,
    MarkComponent,
    MarksOverview,
    Option,
    Teacher,
)
from app.ucam.html import clean, number, parse, room
from app.ucam.navigator import fetch_page, page_url
from app.ucam.page_methods import call_page_method, parse_rows
from app.ucam.postback import form_fields, postback, select_options
from app.ucam.session import (
    UcamError,
    UcamSession,
    UcamSessionExpired,
    UcamUnknownOption,
)

log = logging.getLogger("open_campus.marks")

_PATH = "/Result/ItemWiseDetailsMarksForStudentV2.aspx"
_TRIMESTER = "ctl00$MainContainer$ddlAcaCalBatch"
_COURSE = "ctl00$MainContainer$ddlCourse"

_ABSENT_FROM_EXAM = 2  # ExamMarkTypeId

# As the page's own script reads them.
_STATUS = {"P": "present", "R": "present", "A": "absent", "L": "late"}

_CLOCK_RE = re.compile(r"(\d{1,2}:\d{2})(?::\d{2})?\s*([AP]M)?", re.IGNORECASE)


async def fetch_overview(session: UcamSession) -> MarksOverview:
    """The trimesters with a marks view, and the courses of the one UCAM opens with."""
    async with session.marks.lock:
        tree = await _open(session)
        state = session.marks
        shown = state.form.get(_TRIMESTER, "")
        return MarksOverview(
            trimesters=options(select_options(tree, _TRIMESTER)),
            selected=shown if shown in state.courses else None,
            courses=options(state.courses.get(shown, [])))


def options(pairs: list[tuple[str, str]]) -> list[Option]:
    return [Option(value=value, label=label) for value, label in pairs]


async def fetch_course_options(
    session: UcamSession, trimester: str
) -> list[tuple[str, str]]:
    """[(value, label)] of a trimester's courses, without reading any marks."""
    async with session.marks.lock:
        return await _courses(session, trimester)


async def fetch_marks_for_course(
    session: UcamSession, trimester: str, course: str
) -> CourseMarks | None:
    """One course's marks, or None if it has none entered yet."""
    async with session.marks.lock:
        label = await _label(session, trimester, course)
    return parse_marks(await _lookup(session, "GetStudentCourseData", course), label)


async def fetch_course_details(
    session: UcamSession, trimester: str, course: str
) -> CourseDetails:
    """How the course stands in the class, its classes so far, and its teacher."""
    async with session.marks.lock:
        await _label(session, trimester, course)
    return parse_details(
        overview=await _lookup(session, "GetStudentOverviewData", course),
        attendance=await _lookup(session, "GetStudentAttendanceData", course),
        schedule=await _lookup(session, "GetStudentClassSchedule", course),
    )


async def fetch_class_times(session: UcamSession) -> list[CourseTimes]:
    """The rooms and teachers of this trimester's courses. A course UCAM has no answer
    for is left out."""
    times: list[CourseTimes] = []
    failure: UcamError | None = None
    for value, label in await _current_courses(session):
        if not value.isdecimal():
            continue
        try:
            answer = await _lookup(session, "GetStudentClassSchedule", value)
            times.append(_course_times(label, answer))
        except UcamSessionExpired:
            raise
        except UcamError as exc:
            if isinstance(exc.__cause__, httpx.HTTPError):
                raise  # the portal doesn't answer, so the others won't come either
            failure = exc
    if failure and not times:
        raise failure
    return times


async def _current_courses(session: UcamSession) -> list[tuple[str, str]]:
    """The courses of the trimester the home page names. The marks page opens with the
    latest one, which may not have begun."""
    overview = await fetch_overview(session)
    term = session.current_term
    if term is not None:
        for option in overview.trimesters:
            if term.code and term.code in re.findall(r"\d+", option.label) or (
                    term.name and term.name in option.label):
                if option.value != overview.selected:
                    return await fetch_course_options(session, option.value)
                break
    return [(course.value, course.label) for course in overview.courses]


# --- the dropdowns ----------------------------------------------------------


async def _open(session: UcamSession) -> HTMLParser:
    """Load the page afresh and note what its dropdowns offer."""
    tree = parse(await fetch_page(session, _PATH, landmark="ddlAcaCalBatch"))
    if tree.css_first(f'select[name="{_TRIMESTER}"]') is None:
        raise UcamError("the marks page came without its trimester list")
    session.marks.trimesters = {value for value, _ in select_options(tree, _TRIMESTER)}
    _remember(session, tree)
    return tree


def _remember(session: UcamSession, tree: HTMLParser) -> str:
    """Keep the page's form and course list. Returns the trimester it shows."""
    if tree.css_first(f'select[name="{_COURSE}"]') is None:
        raise UcamError("the marks page came without its course list")
    state = session.marks
    state.form = form_fields(tree)
    shown = state.form.get(_TRIMESTER, "")
    courses = select_options(tree, _COURSE)
    if shown in state.trimesters and courses:
        state.courses[shown] = courses
    return shown


async def _courses(session: UcamSession, trimester: str) -> list[tuple[str, str]]:
    state = session.marks
    if state.form is not None:
        _check_trimester(session, trimester)
        try:
            return await _select(session, trimester)
        except UcamSessionExpired:
            raise
        except UcamError as exc:
            log.info("marks: remembered form state rejected (%s); starting over", exc)
    await _open(session)
    _check_trimester(session, trimester)
    return await _select(session, trimester)


async def _select(session: UcamSession, trimester: str) -> list[tuple[str, str]]:
    state = session.marks
    if trimester not in state.courses:
        url = await page_url(session, _PATH)
        tree = await postback(
            session, url, state.form, control=_TRIMESTER, value=trimester)
        if _remember(session, tree) != trimester:
            state.form = None
            raise UcamError("the marks page came back with a different selection")
    return state.courses.get(trimester, [])


def _check_trimester(session: UcamSession, trimester: str) -> None:
    if trimester not in session.marks.trimesters:
        raise UcamUnknownOption("No such trimester.")


async def _label(session: UcamSession, trimester: str, course: str) -> str:
    """The course's name in the dropdown, which also proves it is the student's."""
    label = dict(await _courses(session, trimester)).get(course)
    if label is None or not course.isdecimal():
        raise UcamUnknownOption("No such course in that trimester.")
    return label


# --- the lookups ------------------------------------------------------------


async def _lookup(session: UcamSession, method: str, course: str) -> object:
    """Call one of the page's PageMethods. They answer with JSON inside a string."""
    data = await call_page_method(
        session, method, {"sectionId": int(course)},
        page=_PATH, referer=await page_url(session, _PATH))
    if isinstance(data, str) and data.strip():
        try:
            data = json.loads(data)
        except ValueError as exc:
            raise UcamError(f"{method} returned invalid JSON") from exc
    return data or None


class _Row(BaseModel):
    model_config = {"coerce_numbers_to_str": True}


class _MarkRow(_Row):
    """One mark. Number 0 of an item is its result, 1.. are the tests behind it."""

    item: str = Field(alias="ExamTemplateBasicItemName")
    item_id: int = Field(alias="ExamTemplateBasicItemId")
    test: int = Field(alias="AssessNo")
    maximum: float | None = Field(alias="ExamTemplateBasicItemMark")
    marks: str | None = Field(alias="Marks")
    kind: int | None = Field(alias="ExamMarkTypeId")
    rule: str | None = Field(alias="CalculationType")
    total_class: int | None = Field(alias="TotalClass")
    present: int | None = Field(alias="PresentCount")


class _AttendanceRow(_Row):
    number: int | None = Field(alias="SL")
    date: str | None = Field(alias="AttendanceDate")
    entered: str | None = Field(alias="EntryDate")
    status: str | None = Field(alias="Status")
    punched: str | None = Field(alias="PhotoPath")  # UCAM's name for the punch time


class _CounsellingRow(_Row):
    day: str = Field(alias="DayName")
    times: list[str] = Field(alias="TimeSlots")
    room: str | None = Field(alias="RoomNo")


class _TimeRow(_Row):
    day: str = Field(alias="DayName")
    time: str = Field(alias="Time")
    room: str | None = Field(alias="RoomNo")


class _Overview(_Row):
    grade: str | None = Field(alias="GradeLabel")
    rank: int | None = Field(alias="Rank")
    students: int | None = Field(alias="TotalStudents")
    average: float | None = Field(alias="SectionAverage")
    highest: float | None = Field(alias="SectionHighest")
    teacher: str | None = Field(alias="TeacherName")
    initials: str | None = Field(alias="TeacherCode")
    designation: str | None = Field(alias="TeacherDesig")
    email: str | None = Field(alias="TeacherEmail")
    room: str | None = Field(alias="TeacherRoom")
    counselling: list[dict] | None = Field(alias="CounselingDays")


def _component(row: _MarkRow, name: str) -> MarkComponent:
    return MarkComponent(
        name=name, obtained=number(row.marks), max=row.maximum,
        absent=row.kind == _ABSENT_FROM_EXAM, rule=clean(row.rule))


def parse_marks(data: object, course: str | None = None) -> CourseMarks | None:
    """The course's marks, or None without any."""
    rows = parse_rows(_MarkRow, data)
    if not rows:
        return None
    items: dict[int, list[_MarkRow]] = {}
    for row in rows:
        items.setdefault(row.item_id, []).append(row)

    components = []
    for group in items.values():
        result = min(group, key=lambda row: row.test)
        component = _component(result, " ".join(result.item.split()))
        component.tests = [
            _component(row, f"{component.name} {row.test}")
            for row in group if row is not result]
        components.append(component)
    entered = [c.obtained for c in components if c.obtained is not None]
    return CourseMarks(
        course=course, total_class=rows[0].total_class, present=rows[0].present,
        components=components,
        total_obtained=round(sum(entered), 2) if entered else None,
        total_max=round(sum(c.max or 0 for c in components), 2) or None)


def _schedule(answer: object) -> list[ClassTime]:
    if answer and not isinstance(answer, dict):
        raise UcamError("the class times had an unexpected format")
    rows = answer.get("Schedule") if isinstance(answer, dict) else None
    return [ClassTime(day=row.day, time=row.time, room=room(row.room))
            for row in parse_rows(_TimeRow, rows)]


def _course_times(course: str, answer: object) -> CourseTimes:
    info = answer.get("TeacherInfo") if isinstance(answer, dict) else None
    name = clean(str(info.get("TeacherName") or "")) if isinstance(info, dict) else None
    return CourseTimes(
        course=course, schedule=_schedule(answer),
        teacher=name, initials=clean(str(info.get("TeacherCode") or "")) if name else None)


def parse_details(overview: object, attendance: object, schedule: object) -> CourseDetails:
    found = parse_rows(_Overview, [overview] if overview else [])
    about = found[0] if found else None
    details = CourseDetails(
        # The page lists every planned class; those not held yet have no entry date.
        classes=[
            ClassMeeting(
                date=row.date[:10],
                status=_STATUS.get((row.status or "").strip().upper(), "unknown"),
                punched_at=_clock(row.punched))
            for row in parse_rows(_AttendanceRow, attendance)
            if row.number is not None and row.date and row.entered],
        schedule=_schedule(schedule),
    )
    details.classes.sort(key=lambda meeting: meeting.date, reverse=True)
    if about is None:
        return details
    details.grade = clean(about.grade)
    if about.rank and about.students:  # 0 until there are marks to rank by
        details.rank, details.students = about.rank, about.students
        details.average, details.highest = about.average, about.highest
    if name := clean(about.teacher):
        initials, designation = clean(about.initials), clean(about.designation)
        details.teacher = Teacher(
            name=name, initials=initials,
            # UCAM repeats the initials where it knows no designation.
            designation=designation if designation != initials else None,
            email=clean(about.email), room=room(about.room),
            counselling=[
                Counselling(day=row.day, times=row.times, room=room(row.room))
                for row in parse_rows(_CounsellingRow, about.counselling)])
    return details


def _clock(value: str | None) -> str | None:
    """'01:32:11 PM' -> '01:32 PM'"""
    match = _CLOCK_RE.match((value or "").strip())
    return " ".join(filter(None, match.groups())).upper() if match else None
