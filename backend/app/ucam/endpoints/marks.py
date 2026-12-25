"""ItemWiseDetailsMarksForStudent.aspx: per-course assessment breakdown.

The page is a cascading form: picking a trimester repopulates the course dropdown,
and picking a course renders its marks panel, each through a postback.

ASP.NET keeps that state in the form itself (__VIEWSTATE), so we remember the form
of the page with a trimester selected and post every course from it: one request
per course instead of walking the page again. Courses are deliberately not chained
from one another, since a course without marks could then still show the previous
course's panel. If a remembered form doesn't lead to the page we asked for, it is
dropped and the walk starts over from a fresh page.
"""
from __future__ import annotations

import logging
import re
import time

from selectolax.parser import HTMLParser

from app.schemas.student import CourseMarks, MarkComponent
from app.ucam.html import MAIN, number
from app.ucam.navigator import fetch_page, page_url
from app.ucam.postback import form_fields, is_placeholder, postback, select_options
from app.ucam.session import (
    MarksState,
    UcamError,
    UcamSession,
    UcamSessionExpired,
    UcamUnknownOption,
)

log = logging.getLogger("open_campus.marks")

_PATH = "/Result/ItemWiseDetailsMarksForStudent.aspx"
_TRIMESTER = "ctl00$MainContainer$ddlAcaCalBatch"
_COURSE = "ctl00$MainContainer$ddlCourse"

# Marks may be entered at any time, so "none yet" is only remembered briefly.
_NO_MARKS_TTL_SECONDS = 5 * 60

_MAXIMUM_RE = re.compile(r"\d+(?:\.\d+)?|\.\d+")


async def fetch_trimester_options(session: UcamSession) -> list[tuple[str, str]]:
    """[(value, label)] of the trimesters that have a marks view."""
    async with session.marks.lock:
        return select_options(await _open(session), _TRIMESTER)


async def fetch_course_options(
    session: UcamSession, trimester: str
) -> list[tuple[str, str]]:
    """[(value, label)] of a trimester's courses, without reading any marks."""
    state = session.marks
    async with state.lock:
        if trimester not in state.courses:
            tree, _ = await _go_to(session, trimester)
            return select_options(tree, _COURSE)
        return state.courses[trimester]


async def fetch_marks_for_course(
    session: UcamSession, trimester: str, course: str
) -> CourseMarks | None:
    """One course's marks, or None if it has none entered yet."""
    state = session.marks
    key = (trimester, course)
    async with state.lock:
        if key in state.marks:
            return state.marks[key]
        checked_at = state.no_marks_at.get(key)
        if checked_at is not None and time.monotonic() - checked_at < _NO_MARKS_TTL_SECONDS:
            return None

        tree, confirmed = await _go_to(session, trimester, course)
        label = dict(state.courses.get(trimester, [])).get(course)
        result = parse_course_marks(tree, course_label=label)
        if result.has_marks:
            state.marks[key] = result
            return result
        if confirmed:
            state.no_marks_at[key] = time.monotonic()
        return None


async def _open(session: UcamSession) -> HTMLParser:
    """Load the marks page afresh, with nothing selected."""
    tree = HTMLParser(await fetch_page(session, _PATH))
    session.marks.page_form = form_fields(tree)
    session.marks.trimesters = {value for value, _ in select_options(tree, _TRIMESTER)}
    return tree


def _check_known(state: MarksState, trimester: str, course: str | None) -> None:
    """Reject values that UCAM's own dropdowns, as far as we've seen them, don't offer."""
    if state.trimesters and trimester not in state.trimesters:
        raise UcamUnknownOption("No such trimester.")
    courses = state.courses.get(trimester)
    if course is not None and courses and course not in dict(courses):
        raise UcamUnknownOption("No such course in that trimester.")


async def _go_to(
    session: UcamSession, trimester: str, course: str | None = None
) -> tuple[HTMLParser, bool]:
    """Bring the form to the given selection. Returns the page and whether it
    confirms that selection."""
    state = session.marks
    if state.page_form is not None:
        _check_known(state, trimester, course)
        try:
            tree, confirmed = await _walk(session, trimester, course)
            if confirmed:
                return tree, True
        except (UcamSessionExpired, UcamUnknownOption):
            raise
        except UcamError as exc:
            log.info("marks: remembered form state rejected (%s); starting over", exc)
        state.page_form = state.trimester_form = state.trimester = None
    await _open(session)
    _check_known(state, trimester, course)
    return await _walk(session, trimester, course)


async def _walk(
    session: UcamSession, trimester: str, course: str | None
) -> tuple[HTMLParser, bool]:
    state = session.marks
    if course is not None and state.trimester == trimester:
        form = state.trimester_form
    else:
        tree, confirmed = await _select(
            session, state.page_form, _TRIMESTER, trimester, {_TRIMESTER: trimester})
        form = form_fields(tree)
        if confirmed:
            state.trimester, state.trimester_form = trimester, form
            courses = select_options(tree, _COURSE)
            if courses:
                state.courses[trimester] = courses
            _check_known(state, trimester, course)
        if course is None:
            return tree, confirmed
    return await _select(
        session, form, _COURSE, course, {_TRIMESTER: trimester, _COURSE: course})


async def _select(
    session: UcamSession, form: dict[str, str], control: str, value: str,
    expected: dict[str, str],
) -> tuple[HTMLParser, bool]:
    """Change one dropdown and check the page that comes back: one showing another
    selection than `expected` is an error, one showing none is unconfirmed."""
    url = await page_url(session, _PATH)
    tree = await postback(session, url, form, control=control, value=value)
    shown = form_fields(tree)
    confirmed = True
    for name, wanted in expected.items():
        actual = shown.get(name, "")
        if actual != wanted:
            if not is_placeholder(actual):
                raise UcamError("the marks page came back with a different selection")
            confirmed = False
    return tree, confirmed


def _split_label_max(text: str) -> tuple[str, float | None]:
    """'Attendance(5.00)' -> ('Attendance', 5.0); 'Best 2 (Two)' -> ('Best 2 (Two)', None)."""
    text = text.strip()
    if text.endswith(")"):
        label, paren, maximum = text[:-1].rpartition("(")
        if paren and _MAXIMUM_RE.fullmatch(maximum.strip()):
            return label.strip(), float(maximum)
    return text, None


def _header_and_values(panel) -> tuple[list[str], list[str]] | None:
    """The marks table's header row and value row (the last one), aligned.

    With equal cell counts the two rows line up as they are, so a blank value stays
    under its own header. Otherwise the counts differ because of breakdown columns
    and spacer cells, and blanks are dropped from both."""
    rows = [
        cells for tr in panel.css("tr")
        if any(cells := [c.text(strip=True) for c in tr.css("td, th")])
    ]
    if len(rows) < 2:
        return None
    header, values = rows[0], rows[-1]
    if len(header) == len(values):
        pairs = [(h, v) for h, v in zip(header, values) if h]
        return [h for h, _ in pairs], [v for _, v in pairs]
    return [h for h in header if h], [v for v in values if v]


def parse_course_marks(
    page: HTMLParser | str, *, course_label: str | None = None
) -> CourseMarks:
    """Parse a rendered marks panel. The table is header-driven and differs per
    course, e.g. Total Class | Present | Attendance(5.00) | Class Tests(20.00) |
    Mid-term Exam(30.00) | Out of (60.00). Without a panel, `components` is empty."""
    tree = HTMLParser(page) if isinstance(page, str) else page

    marks = CourseMarks(course=course_label)
    select = tree.css_first(f'select[name="{_COURSE}"]')
    if select is not None:
        for opt in select.css("option"):
            if "selected" in opt.attributes:
                marks.course = opt.text(strip=True) or course_label
                break

    panel = tree.css_first(f"#{MAIN}pnStudentMarkDisEntryView")
    table = _header_and_values(panel) if panel is not None else None
    if table is None:
        return marks

    header, values = table
    for i, text in enumerate(header):
        label, maximum = _split_label_max(text)
        value = number(values[i]) if i < len(values) else None
        kind = label.lower()
        if kind.startswith("total class"):
            marks.total_class = int(value) if value is not None else None
        elif kind == "present":
            marks.present = int(value) if value is not None else None
        elif kind.startswith("out of"):
            # The total is always the last value, whatever columns precede it.
            marks.total_obtained = number(values[-1])
            marks.total_max = maximum
        else:
            marks.components.append(
                MarkComponent(name=label, obtained=value, max=maximum)
            )
    return marks
