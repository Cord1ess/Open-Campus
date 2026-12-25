"""StudentCourseHistory.aspx: full course history + per-trimester GPA.

Grid columns:
  gvRegisteredCourse: Trimester | Course ID | Course Name | Credit | Grade | Point | Status
  gvResult: Trimester | Credit(Prob) | TermGPA(Prob) | CGPA(Prob) | Credit(Tx) | GPA(Tx) | CGPA(Tx)
"""
from __future__ import annotations

from selectolax.parser import HTMLParser

from app.schemas.student import CourseHistoryResponse, HistoryCourse, TrimesterGpa
from app.ucam.html import MAIN, grid_rows, number, text_by_id
from app.ucam.navigator import fetch_page
from app.ucam.session import UcamSession

_PATH = "/Student/StudentCourseHistory.aspx"


async def fetch_course_history(session: UcamSession) -> CourseHistoryResponse:
    return parse_course_history(await fetch_page(session, _PATH, landmark="lblCGPA"))


def parse_course_history(html: str) -> CourseHistoryResponse:
    tree = HTMLParser(html)

    def text(name: str) -> str | None:
        return text_by_id(tree, MAIN + name)

    courses: list[HistoryCourse] = []
    for r in grid_rows(tree, f"{MAIN}gvRegisteredCourse"):
        if len(r) < 7:
            continue
        running = "running" in r[6].lower()
        courses.append(HistoryCourse(
            trimester=r[0] or None,
            course_code=r[1] or None,
            course_name=r[2] or None,
            credit=number(r[3]),
            grade=None if running else (r[4] or None),
            point=None if running else number(r[5]),
            is_running=running,
        ))

    # Columns 4-6 are the transcript figures, the official GPA/CGPA.
    gpas = [
        TrimesterGpa(
            trimester=r[0] or None, credit=number(r[4]), gpa=number(r[5]), cgpa=number(r[6]),
        )
        for r in grid_rows(tree, f"{MAIN}gvResult")
        if len(r) >= 7
    ]

    return CourseHistoryResponse(
        program=text("lblStudentProgram"),
        batch=text("lblStudentBatch"),
        cgpa=number(text("lblCGPA")),
        degree_requirement=number(text("lblDegreeReq")),
        completed_credits=number(text("lblCompletedCr")),
        attempted_credits=number(text("lblAttemptedCr")),
        waived_credits=number(text("lblWaivedTransferCr")),
        probation=text("lblProbation"),
        courses=courses,
        trimester_gpas=gpas,
    )
