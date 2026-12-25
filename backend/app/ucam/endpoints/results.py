"""GetStudentResultSummary: per-semester GPA + running CGPA.

{"roll": "<id>"} -> [{AcademicCalenderID, Year, TypeName, GPA, TranscriptCGPA}, ...]
"""
from __future__ import annotations

from app.schemas.student import SemesterResult
from app.ucam.page_methods import call_page_method, parse_rows
from app.ucam.session import UcamSession


async def fetch_results(session: UcamSession) -> list[SemesterResult]:
    rows = await call_page_method(
        session, "GetStudentResultSummary", {"roll": session.roll})
    return parse_rows(SemesterResult, rows)
