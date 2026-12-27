"""The courses on offer for next trimester, and the ones already taken."""
from __future__ import annotations

from app.schemas.student import AdvisingResponse, OfferedCourse
from app.ucam.html import MAIN, grid_rows, number, parse
from app.ucam.navigator import fetch_page
from app.ucam.session import UcamSession

_PATH = "/Registration/PreAdvising.aspx"


async def fetch_advising(session: UcamSession) -> AdvisingResponse:
    return parse_advising(await fetch_page(session, _PATH, landmark="lblCGPA"))


def _group(text: str) -> str | None:
    return text if text not in ("--", "") else None


def parse_advising(html: str) -> AdvisingResponse:
    tree = parse(html)
    offered = [
        OfferedCourse(
            code=r[1] or None, title=r[2] or None, credit=number(r[3]),
            group=_group(r[4]), offered_trimester=r[5] or None, mandatory=bool(r[6]),
        )
        for r in grid_rows(tree, f"{MAIN}gvCoursePreRegistration")
        if len(r) >= 7
    ]
    taken = [
        OfferedCourse(
            code=r[1] or None, title=r[2] or None, credit=number(r[3]),
            group=_group(r[5]), offered_trimester=r[6] or None,
        )
        for r in grid_rows(tree, f"{MAIN}gvTakenCourse")
        if len(r) >= 7
    ]
    return AdvisingResponse(offered=offered, taken=taken)
