"""Student data routes.

STATELESS: every response is fetched live from the student's own UCAM session and
nothing is stored. The one exception holds no student data: the teachers' timetables,
which are the same for everyone and stay in memory for a few hours. (The Flutter app may cache the last view on the user's own
device; that's client-side only.) UCAM failures are mapped to 409/502 centrally,
see errors.py.
"""
from __future__ import annotations

import logging
from typing import Annotated

from fastapi import APIRouter, HTTPException, Path, Query, Response, status

from app.auth.deps import CurrentSession
from app.schemas.student import (
    AdvisingResponse,
    AttendanceResponse,
    BillResponse,
    CourseDetails,
    CourseHistoryResponse,
    CourseMarks,
    ExamRoutineResponse,
    FacultyList,
    FacultyWeek,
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
    faculty,
    home,
    marks,
    notices,
    results,
)
from app.ucam.http import is_ucam_url, with_tls
from app.ucam.session import ucam_request

router = APIRouter(prefix="/student", tags=["student"])
log = logging.getLogger("open_campus.student")

_MAX_PHOTO_BYTES = 2 * 1024 * 1024

# A dropdown value from UCAM, always taken from an earlier response of ours.
OptionValue = Annotated[str, Query(min_length=1, max_length=64)]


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


@router.get("/avatar")
async def get_avatar(session: CurrentSession) -> Response:
    """Proxy the student's profile photo: it sits behind the UCAM session on
    another origin, so the app can't fetch it directly."""
    photo_url = await home.get_photo_url(session)
    if photo_url and not is_ucam_url(with_tls(photo_url)):
        log.warning("avatar: refusing a photo URL outside UCAM")
        photo_url = None
    if photo_url:
        photo = await ucam_request(
            session, "GET", photo_url, max_bytes=_MAX_PHOTO_BYTES)
        media_type = _image_type(photo.content)
        if media_type:
            return Response(photo.content, media_type=media_type)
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
    session: CurrentSession, trimester: OptionValue
) -> list[dict[str, str]]:
    """A trimester's courses without their marks, as [{value, label}], so the app
    can list them at once and fetch each one's marks on demand."""
    return _options(await marks.fetch_course_options(session, trimester))


@router.get("/marks/course", response_model=CourseMarks | None)
async def get_mark_course(
    session: CurrentSession, trimester: OptionValue, course: OptionValue
):
    """One course's item-wise marks; null if none are entered yet."""
    return await marks.fetch_marks_for_course(session, trimester, course)


@router.get("/marks/details", response_model=CourseDetails)
async def get_mark_details(
    session: CurrentSession, trimester: OptionValue, course: OptionValue
):
    """One course's rank in the class, attendance dates, class times and teacher."""
    return await marks.fetch_course_details(session, trimester, course)


def _options(options: list[tuple[str, str]]) -> list[dict[str, str]]:
    return [{"value": value, "label": label} for value, label in options]


@router.get("/exam-routine", response_model=ExamRoutineResponse)
async def get_exam_routine(session: CurrentSession):
    """Published exam-routine links (Google Sheets) by program."""
    return await exam_routine.fetch_exam_routine(session)


@router.get("/faculty", response_model=FacultyList)
async def get_faculty(session: CurrentSession):
    """This trimester's teachers."""
    return await faculty.fetch_faculty(session)


@router.get("/faculty/{teacher}", response_model=FacultyWeek)
async def get_faculty_week(
    session: CurrentSession, teacher: Annotated[str, Path(max_length=16)]
):
    """A teacher's week: classes, counselling and office hours, with rooms."""
    return await faculty.fetch_week(session, teacher)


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
