"""StudentHome.aspx: identity, terms, quick stats, advisor and class routine,
parsed from the server-rendered dashboard page."""
from __future__ import annotations

import re
import time
from urllib.parse import urljoin

from selectolax.parser import HTMLParser

from app.config import settings
from app.schemas.student import Advisor, ClassSession, HomeSummary, Term
from app.ucam.html import MAIN, attr_by_id, number, text_by_id
from app.ucam.navigator import record_links
from app.ucam.session import UcamSession, ucam_request

# Login already downloads this page. The first /student/home right after it is
# answered from that copy; every later one is fetched live.
_LANDING_MAX_AGE_SECONDS = 30


def read_home(session: UcamSession, html: str) -> HomeSummary:
    """Parse a freshly fetched home page and remember on the session what other
    endpoints need from it: program id, photo URL and menu links."""
    summary = parse_home(html, fallback_roll=session.roll)
    session.program_id = summary.program_id
    session.photo_url = summary.photo_url
    record_links(session, html, session.landing_url)
    return summary


async def fetch_home(session: UcamSession) -> HomeSummary:
    """Fetch the home page live."""
    session.landing_home = None
    resp = await ucam_request(session, "GET", session.landing_url)
    return read_home(session, resp.text)


async def get_home(session: UcamSession) -> HomeSummary:
    summary, session.landing_home = session.landing_home, None
    if summary and time.monotonic() - session.landed_at < _LANDING_MAX_AGE_SECONDS:
        return summary
    return await fetch_home(session)


async def get_program_id(session: UcamSession) -> int | None:
    if session.program_id is None:
        await fetch_home(session)
    return session.program_id


async def get_photo_url(session: UcamSession) -> str | None:
    if session.photo_url is None:
        await fetch_home(session)
    return session.photo_url


def _parse_terms(label: str | None) -> list[Term]:
    """Parse a term label like
        '261 - Spring 2026 (Semester), 261 - Spring 2026 (Trimester)'
    into one Term per code, collapsing the (Semester)/(Trimester) duplicates."""
    terms: dict[str, Term] = {}
    for piece in (label or "").split(","):
        piece = piece.strip()
        if not piece:
            continue
        m = re.match(r"(\d+)\s*-\s*(.+?)\s*(?:\(([^)]*)\))?$", piece)
        if m:
            code = m.group(1)
            terms.setdefault(code, Term(code=code, name=m.group(2).strip()))
            continue
        # No numeric code (other departments may format differently): keep the
        # term by name rather than dropping it.
        name = re.sub(r"\s*\([^)]*\)\s*$", "", piece).strip()
        if name:
            terms.setdefault(name, Term(name=name))
    return list(terms.values())


_DAYS = {"Saturday", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday"}
_COURSE_RE = re.compile(r"^([A-Z]{2,4}\s*\d{3,4})\s*\(([^)]*)\)$")
_TIME_RE = re.compile(r"^(\d{1,2}:\d{2}\s*[AP]M)\s*-\s*(\d{1,2}:\d{2}\s*[AP]M)$")


def _parse_routine(tree: HTMLParser) -> list[ClassSession]:
    """Parse the Class_Schedule table, whose rows are either a day header (a single
    cell naming a weekday) or a class: 'CSE 3411 (A)' and '08:30 AM-09:50 AM'."""
    table = tree.css_first(f"#{MAIN}Class_Schedule")
    if table is None:
        return []
    sessions: list[ClassSession] = []
    current_day: str | None = None
    for row in table.css("tr"):
        cells = [t for c in row.css("td") if (t := c.text(strip=True))]
        if len(cells) == 1 and cells[0] in _DAYS:
            current_day = cells[0]
            continue
        course = section = start = end = None
        for cell in cells:
            if m := _COURSE_RE.match(cell):
                course, section = m.group(1).strip(), m.group(2).strip()
            elif m := _TIME_RE.match(cell):
                start, end = m.groups()
        if course and current_day:
            sessions.append(ClassSession(
                day=current_day, course_code=course, section=section,
                start=start, end=end,
            ))
    return sessions


def parse_home(html: str, *, fallback_roll: str | None = None) -> HomeSummary:
    tree = HTMLParser(html)

    def text(name: str) -> str | None:
        return text_by_id(tree, MAIN + name)

    photo_src = attr_by_id(tree, f"{MAIN}SI_Image", "src")
    program_id = attr_by_id(tree, f"{MAIN}hdnProgramId", "value")
    current_terms = _parse_terms(text_by_id(tree, "ctl00_lblCurrent"))
    advisor = Advisor(
        name=text("lblAdvisorName"),
        initial=text("lblAdvisorInitial"),
        room=text("lblAdvisorRoom"),
        email=text("lblAdvisorEmail"),
        phone=text("lblAdvisorPhone"),
    )
    return HomeSummary(
        name=text("SI_Name"),
        roll=text("Label1") or fallback_roll,
        photo_url=urljoin(settings.ucam_base_url, photo_src) if photo_src else None,
        program_id=int(program_id) if program_id and program_id.isdigit() else None,
        dob=text("SI_DOB"),
        blood_group=text("SI_BloodGroup"),
        phone=text("SI_Phone"),
        father_name=text("SI_FatherName"),
        mother_name=text("SI_MotherName"),
        current_term=current_terms[0] if current_terms else None,
        next_terms=_parse_terms(text_by_id(tree, "ctl00_lblRegistration")),
        cgpa=number(text("Status_CGPA")),
        completed_credits=number(text("Status_CompletedCr")),
        current_balance=number(text("FI_CurrentBalance")),
        total_billed=number(text("FI_TotalBilled")),
        total_paid=number(text("FI_TotalPaid")),
        total_waived=number(text("FI_TotalWaved")),
        advisor=advisor if advisor.name else None,
        routine=_parse_routine(tree),
    )
