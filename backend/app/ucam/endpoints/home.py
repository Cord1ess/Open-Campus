"""StudentHome.aspx: identity, terms, quick stats, advisor and class routine,
parsed from the server-rendered dashboard page."""
from __future__ import annotations

import logging
import re
import time

from selectolax.parser import HTMLParser

from app.config import settings
from app.schemas.student import Advisor, ClassSession, HomeSummary, Term
from app.ucam.html import MAIN, attr_by_id, clean, number, parse, text_by_id, web_url
from app.ucam.http import is_ucam_url, with_tls
from app.ucam.navigator import record_links
from app.ucam.session import (
    UcamError,
    UcamSession,
    check_owner,
    ucam_request,
)

# Login already downloads this page. The first /student/home right after it is
# answered from that copy; every later one is fetched live.
_LANDING_MAX_AGE_SECONDS = 30

_MAX_PHOTO_BYTES = 2 * 1024 * 1024

log = logging.getLogger("open_campus.ucam")


# Where the home page shows the student's roll. Only places that name it as such:
# any other number on the page could belong to someone else.
_ROLL_RES = [
    re.compile(pattern, re.IGNORECASE) for pattern in (
        r'id="ctl00_MainContainer_Label1"[^>]{0,200}>\s{0,50}(\d{6,})\s{0,50}<',
        r"lbtnUserName[^>]{0,200}>\s{0,50}(\d{6,})\s{0,50}</a>",
        r"var\s{1,50}roll\s{0,50}=\s{0,50}['\"](\d{6,})['\"]",
        r"roll\s{0,50}:\s{0,50}['\"](\d{6,})['\"]",
    )
]


def extract_roll(home_html: str) -> str | None:
    for pattern in _ROLL_RES:
        if m := pattern.search(home_html):
            return m.group(1)
    return None


def is_home(html: str) -> bool:
    """Not a maintenance notice in place of the page."""
    return MAIN in html


def read_home(session: UcamSession, html: str) -> HomeSummary:
    """Parse a freshly fetched home page and remember on the session what other
    endpoints need from it: program id, photo URL, trimester and menu links.

    A page that names another student, or nobody, is never shown."""
    shown = extract_roll(html)
    if shown is None:
        raise UcamError("the home page doesn't say whose it is")
    check_owner(session, shown)
    summary = parse_home(html)
    summary.roll = session.roll
    session.program_id = summary.program_id
    session.photo_url = summary.photo_url
    session.current_term = summary.current_term
    record_links(session, html, session.landing_url)
    return summary


async def fetch_home(session: UcamSession) -> HomeSummary:
    """Fetch the home page live."""
    session.landing_home = None
    resp = await ucam_request(session, "GET", session.landing_url)
    if not is_home(resp.text):
        raise UcamError("the home page came without its content")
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


async def fetch_photo(session: UcamSession) -> tuple[bytes, str] | None:
    """The student's profile photo and its media type, or None without one."""
    url = session.photo_url
    if not url:
        return None
    if not is_ucam_url(with_tls(url)):
        log.warning("refusing a photo URL outside UCAM")
        return None
    photo = await ucam_request(
        session, "GET", url, max_bytes=_MAX_PHOTO_BYTES,
        label="profile photo")  # the file may be named after the student
    media_type = _image_type(photo.content)
    return (photo.content, media_type) if media_type else None


def _image_type(data: bytes) -> str | None:
    """The media type by file signature. UCAM's own header isn't trusted: whatever
    we label an image is served from our origin."""
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return "image/gif"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    return None


def _parse_terms(label: str | None) -> list[Term]:
    """Parse a term label like
        '261 - Spring 2026 (Semester), 261 - Spring 2026 (Trimester)'
    into one Term per code, collapsing the (Semester)/(Trimester) duplicates."""
    terms: dict[str, Term] = {}
    for piece in (label or "").split(","):
        piece = piece.strip()
        if piece.endswith(")") and "(" in piece:
            piece = piece[:piece.rindex("(")].rstrip()
        code, dash, name = (part.strip() for part in piece.partition("-"))
        if dash and code.isdecimal() and name:
            terms.setdefault(code, Term(code=code, name=name))
        elif piece:
            # No numeric code (other departments may format differently): keep the
            # term by name rather than dropping it.
            terms.setdefault(piece, Term(name=piece))
    return list(terms.values())


_DAYS = {"Saturday", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday"}
# The letter is on courses in parts: the final-year project is CSE 4000A, B and C.
_COURSE_RE = re.compile(r"^([A-Z]{2,5}\s*\d{3,4}[A-Z]?)\s*\(([^)]*)\)$")
_TIME_RE = re.compile(r"^(\d{1,2}:\d{2}\s*[AP]M)\s*-\s*(\d{1,2}:\d{2}\s*[AP]M)$")


def _parse_routine(tree: HTMLParser) -> list[ClassSession]:
    """Parse the Class_Schedule table, whose rows are either a day header (a single
    cell naming a weekday) or a class: 'CSE 3411 (A)' and '08:30 AM-09:50 AM', with the
    course's name as the row's tooltip."""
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
                title=clean(row.attributes.get("title")), start=start, end=end,
            ))
    return sessions


def parse_home(html: str) -> HomeSummary:
    tree = parse(html)

    def text(name: str) -> str | None:
        return text_by_id(tree, MAIN + name)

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
        roll=text("Label1"),
        photo_url=web_url(
            settings.ucam_base_url, attr_by_id(tree, f"{MAIN}SI_Image", "src")),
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
