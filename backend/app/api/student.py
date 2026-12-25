"""Student data routes.

STATELESS: every response is fetched live from the student's own UCAM session and
nothing is stored. (The Flutter app may cache the last view on the user's own
device; that's client-side only.) UCAM failures are mapped to 409/502 centrally,
see errors.py.
"""
from __future__ import annotations

import logging
from urllib.parse import urlparse

from fastapi import APIRouter, HTTPException, Response, status

from app.auth.deps import CurrentSession
from app.config import settings
from app.schemas.student import (
    AdvisingResponse,
    AttendanceResponse,
    BillResponse,
    CourseHistoryResponse,
    CourseMarks,
    ExamRoutineResponse,
    HomeSummary,
    NoticesResponse,
    ResultsResponse,
)
from app.ucam.endpoints import (
    advising,
    attendance,
    bill,
    course_history,
    exam_routine,
    home,
    marks,
    notices,
    results,
)
from app.ucam.session import ucam_request

router = APIRouter(prefix="/student", tags=["student"])
log = logging.getLogger("open_campus.student")

_UCAM_HOST = urlparse(settings.ucam_base_url).netloc.lower()


def _is_ucam_url(url: str) -> bool:
    """SSRF guard: the photo URL is read from UCAM's HTML, so pin it to UCAM's own
    host before fetching it server-side."""
    p = urlparse(url)
    return p.scheme in ("http", "https") and p.netloc.lower() == _UCAM_HOST


@router.get("/avatar")
async def get_avatar(session: CurrentSession) -> Response:
    """Proxy the student's profile photo: it sits behind the UCAM session on
    another origin, so the app can't fetch it directly."""
    photo_url = await home.get_photo_url(session)
    if photo_url and not _is_ucam_url(photo_url):
        log.warning("avatar: refusing a photo URL outside UCAM")
        photo_url = None
    if photo_url:
        img = await ucam_request(session, "GET", photo_url)
        media_type = img.headers.get("content-type", "image/jpeg")
        if media_type.startswith("image/"):
            return Response(
                content=img.content,
                media_type=media_type,
                headers={"Cache-Control": "private, max-age=3600"},
            )
    raise HTTPException(status.HTTP_404_NOT_FOUND, detail="No profile photo.")


# The PageMethod models carry UCAM's key names as aliases, hence
# response_model_by_alias=False on the routes that return them.


@router.get("/home", response_model=HomeSummary)
async def get_home(session: CurrentSession):
    """Identity, terms, quick stats, advisor and class routine."""
    return await home.get_home(session)


@router.get("/course-history", response_model=CourseHistoryResponse)
async def get_course_history(session: CurrentSession):
    """Full course history + per-trimester GPA."""
    return await course_history.fetch_course_history(session)


@router.get("/bill", response_model=BillResponse)
async def get_bill(session: CurrentSession):
    """Itemized bill + UCAM's own totals."""
    return await bill.fetch_bill(session)


@router.get("/advising", response_model=AdvisingResponse)
async def get_advising(session: CurrentSession):
    """Courses offered for next-term registration + courses already taken."""
    return await advising.fetch_advising(session)


@router.get("/marks/trimesters")
async def get_mark_trimesters(session: CurrentSession) -> list[dict[str, str]]:
    """The trimesters that have an item-wise marks view, as [{value, label}]."""
    return _options(await marks.fetch_trimester_options(session))


@router.get("/marks/courses")
async def get_mark_courses(
    session: CurrentSession, trimester: str
) -> list[dict[str, str]]:
    """A trimester's courses without their marks, as [{value, label}], so the app
    can list them at once and fetch each one's marks on demand."""
    return _options(await marks.fetch_course_options(session, trimester))


@router.get("/marks/course", response_model=CourseMarks | None)
async def get_mark_course(session: CurrentSession, trimester: str, course: str):
    """One course's item-wise marks; null if none are entered yet."""
    return await marks.fetch_marks_for_course(session, trimester, course)


def _options(options: list[tuple[str, str]]) -> list[dict[str, str]]:
    return [{"value": value, "label": label} for value, label in options]


@router.get("/exam-routine", response_model=ExamRoutineResponse)
async def get_exam_routine(session: CurrentSession):
    """Published exam-routine links (Google Sheets) by program."""
    return await exam_routine.fetch_exam_routine(session)


@router.get("/results", response_model=ResultsResponse, response_model_by_alias=False)
async def get_results(session: CurrentSession):
    """Per-semester GPA + CGPA, newest first."""
    semesters = await results.fetch_results(session)
    return ResultsResponse(
        semesters=semesters, latest_cgpa=semesters[0].cgpa if semesters else None)


@router.get(
    "/attendance", response_model=AttendanceResponse, response_model_by_alias=False)
async def get_attendance(session: CurrentSession):
    """Per-course attendance."""
    return AttendanceResponse(courses=await attendance.fetch_attendance(session))


@router.get("/notices", response_model=NoticesResponse, response_model_by_alias=False)
async def get_notices(session: CurrentSession):
    """The student's UCAM notices."""
    return NoticesResponse(notices=await notices.fetch_notices(session))
