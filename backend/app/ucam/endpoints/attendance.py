"""GetStudentAttendanceSummary: per-course attendance.

{"roll": "<id>"} -> [{FormalCode, Title, SectionName, AbsentCount, PresentCount,
TotalClassHeld, RemainClass}, ...]
"""
from __future__ import annotations

from app.schemas.student import CourseAttendance
from app.ucam.page_methods import call_page_method, parse_rows
from app.ucam.session import UcamSession


async def fetch_attendance(session: UcamSession) -> list[CourseAttendance]:
    rows = await call_page_method(
        session, "GetStudentAttendanceSummary", {"roll": session.roll})
    return parse_rows(CourseAttendance, rows)
