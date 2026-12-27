"""Student data routes.

STATELESS: every response is fetched live from the student's own UCAM session and
nothing is stored. What a login reads ahead waits in that session's memory for seconds
(see head_start.py). The teachers' timetables and the exam routines, which are the same
for everyone, stay in memory for a few hours. (The Flutter app may cache the last view on the user's own
device; that's client-side only.) UCAM failures are mapped to 409/502 centrally,
see errors.py.
"""
from __future__ import annotations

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
    CourseTimes,
    ExamRoutineResponse,
    ExamSlotsResponse,
    FacultyList,
    FacultyWeek,
    HomeSummary,
    MarksOverview,
    NoticesResponse,
    Option,
    ResultsResponse,
)
from app.ucam import head_start
from app.ucam.endpoints import (
    advising,
    bill,
    course_history,
    exam_routine,
    exam_slots,
    faculty,
    home,
    marks,
)

router = APIRouter(prefix="/student", tags=["student"])

# A dropdown value from UCAM, always taken from an earlier response of ours.
OptionValue = Annotated[str, Query(min_length=1, max_length=64)]


@router.get("/avatar")
async def get_avatar(session: CurrentSession) -> Response:
    """Proxy the student's profile photo: it sits behind the UCAM session on
    another origin, so the app can't fetch it directly."""
    photo = await head_start.fetch(session, "photo")
    if photo is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, detail="No profile photo.")
    content, media_type = photo
    return Response(content, media_type=media_type)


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


@router.get("/marks", response_model=MarksOverview)
async def get_marks(session: CurrentSession):
    """The trimesters that have a marks view, and the courses of the latest one."""
    return await marks.fetch_overview(session)


@router.get("/marks/trimesters", response_model=list[Option])
async def get_mark_trimesters(session: CurrentSession):
    """Only the trimesters. For apps from before /marks."""
    return (await marks.fetch_overview(session)).trimesters


@router.get("/marks/courses", response_model=list[Option])
async def get_mark_courses(session: CurrentSession, trimester: OptionValue):
    """A trimester's courses without their marks, as [{value, label}], so the app
    can list them at once and fetch each one's marks on demand."""
    return marks.options(await marks.fetch_course_options(session, trimester))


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


@router.get("/class-times", response_model=list[CourseTimes])
async def get_class_times(session: CurrentSession):
    """The rooms and teachers of this trimester's classes, which the routine on the
    home page doesn't give."""
    return await marks.fetch_class_times(session)


@router.get("/exam-routine", response_model=ExamRoutineResponse)
async def get_exam_routine(session: CurrentSession):
    """Published exam-routine links (Google Sheets) by program."""
    return await exam_routine.fetch_exam_routine(session)


@router.get("/exam-slots", response_model=ExamSlotsResponse)
async def get_exam_slots(session: CurrentSession):
    """What those sheets say: the exam day and slot of each course."""
    return await exam_slots.fetch_exam_slots(session)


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
    semesters = await head_start.fetch(session, "results")
    return ResultsResponse(
        semesters=semesters, latest_cgpa=semesters[0].cgpa if semesters else None)


@router.get(
    "/attendance", response_model=AttendanceResponse, response_model_by_alias=False)
async def get_attendance(session: CurrentSession):
    """Per-course attendance."""
    return AttendanceResponse(courses=await head_start.fetch(session, "attendance"))


@router.get("/notices", response_model=NoticesResponse, response_model_by_alias=False)
async def get_notices(session: CurrentSession):
    """The student's UCAM notices."""
    return NoticesResponse(notices=await head_start.fetch(session, "notices"))
