"""Pydantic response models for student data.

PageMethod rows are mapped from UCAM's own keys via aliases. These shapes are a
contract with the Flutter app's models.
"""
from __future__ import annotations

from pydantic import BaseModel, Field


class SemesterResult(BaseModel):
    """One row of GetStudentResultSummary."""

    academic_calendar_id: int = Field(alias="AcademicCalenderID")
    year: int = Field(alias="Year")
    semester: str = Field(alias="TypeName")          # e.g. "Fall", "Spring"
    gpa: float = Field(alias="GPA")
    cgpa: float = Field(alias="TranscriptCGPA")      # running cumulative CGPA

    model_config = {"populate_by_name": True}


class CourseAttendance(BaseModel):
    """One row of GetStudentAttendanceSummary."""

    course_code: str = Field(alias="FormalCode")     # e.g. "CSE 3411"
    title: str = Field(alias="Title")
    section: str = Field(alias="SectionName")
    absent: int = Field(alias="AbsentCount")
    present: int = Field(alias="PresentCount")
    total_held: int = Field(alias="TotalClassHeld")
    remaining: int = Field(alias="RemainClass")

    model_config = {"populate_by_name": True}


# --- Envelopes returned to the app (all data is live) ---

class ResultsResponse(BaseModel):
    semesters: list[SemesterResult]
    latest_cgpa: float | None = None


class AttendanceResponse(BaseModel):
    courses: list[CourseAttendance]


class Notice(BaseModel):
    """One notice from GetNotice (d is a JSON string of these)."""

    notice_id: str | None = Field(default=None, alias="NoticeId")
    title: str | None = Field(default=None, alias="NoticeTitle")
    description: str | None = Field(default=None, alias="NoticeDescription")
    type: str | None = Field(default=None, alias="Type")
    program: str | None = Field(default=None, alias="Program")
    posted_by: str | None = Field(default=None, alias="PostedBy")
    posted_date: str | None = Field(default=None, alias="PostedDate")
    file_path: str | None = Field(default=None, alias="FilePath")

    # UCAM has sent NoticeId both as text and as a number.
    model_config = {
        "populate_by_name": True, "extra": "ignore", "coerce_numbers_to_str": True}


class NoticesResponse(BaseModel):
    notices: list[Notice] = []


# --- Home summary (parsed from StudentHome.aspx HTML, server-rendered) ---

class Term(BaseModel):
    """A semester/trimester reference, e.g. code=261, name='Spring 2026'."""

    code: str | None = None
    name: str | None = None


class Advisor(BaseModel):
    name: str | None = None
    initial: str | None = None
    room: str | None = None
    email: str | None = None
    phone: str | None = None


class ClassSession(BaseModel):
    """One entry from the server-rendered weekly class routine table."""

    day: str
    course_code: str
    title: str | None = None
    section: str | None = None
    start: str | None = None      # e.g. "08:30 AM"
    end: str | None = None        # e.g. "09:50 AM"


class HomeSummary(BaseModel):
    """Everything the home page needs, parsed from StudentHome.aspx in one shot:
    identity, current/next term, quick academic + financial stats, advisor, and
    today's/this-week's class routine."""

    name: str | None = None
    roll: str | None = None
    photo_url: str | None = None
    program_id: int | None = None
    # Personal bio (server-rendered on StudentHome).
    dob: str | None = None
    blood_group: str | None = None
    phone: str | None = None
    father_name: str | None = None
    mother_name: str | None = None
    current_term: Term | None = None
    next_terms: list[Term] = []
    cgpa: float | None = None
    completed_credits: float | None = None
    current_balance: float | None = None     # negative => advance (no due)
    total_billed: float | None = None
    total_paid: float | None = None
    total_waived: float | None = None
    advisor: Advisor | None = None
    routine: list[ClassSession] = []


# --- Course history (parsed from StudentCourseHistory.aspx) ---

class HistoryCourse(BaseModel):
    trimester: str | None = None      # e.g. "233"
    course_code: str | None = None    # e.g. "CSE 2213"
    course_name: str | None = None
    credit: float | None = None
    grade: str | None = None          # None while running
    point: float | None = None
    is_running: bool = False


class TrimesterGpa(BaseModel):
    trimester: str | None = None
    credit: float | None = None
    gpa: float | None = None
    cgpa: float | None = None


class CourseHistoryResponse(BaseModel):
    program: str | None = None
    batch: str | None = None
    cgpa: float | None = None
    degree_requirement: float | None = None
    completed_credits: float | None = None
    attempted_credits: float | None = None
    waived_credits: float | None = None
    probation: str | None = None
    courses: list[HistoryCourse] = []
    trimester_gpas: list[TrimesterGpa] = []


# --- Bill (parsed from StudentGeneralBillV2.aspx) ---

class BillItem(BaseModel):
    fee_type: str | None = None       # "Tuition Fee", "Student Payment", ...
    course_code: str | None = None
    credit: float | None = None
    amount: float | None = None       # charged
    discount: float | None = None
    payment: float | None = None      # received
    trimester: str | None = None
    date: str | None = None           # raw "25-Feb-26"
    remark: str | None = None


class PaymentMethod(BaseModel):
    """An online-payment method UCAM accepts (display only; the app deep-links to
    UCAM's own payment page rather than handling money)."""

    code: str                          # "bk", "vs", "ms", "nx", "mx"
    name: str                          # "bKash", "Visa", ...


class BillResponse(BaseModel):
    total_billed: float | None = None
    total_discount: float | None = None
    total_paid: float | None = None
    balance: float | None = None      # >0 due, <0 advance
    items: list[BillItem] = []
    payment_methods: list[PaymentMethod] = []


# --- Pre-advising (parsed from PreAdvising.aspx) ---

class OfferedCourse(BaseModel):
    code: str | None = None
    title: str | None = None
    credit: float | None = None
    group: str | None = None
    offered_trimester: str | None = None   # e.g. "7th"
    mandatory: bool = False


class AdvisingResponse(BaseModel):
    # Courses available to register for next term, and courses already taken.
    offered: list[OfferedCourse] = []
    taken: list[OfferedCourse] = []


# --- Item-wise marks (parsed from ItemWiseDetailsMarksForStudent.aspx) ---

class Option(BaseModel):
    """An entry of one of UCAM's dropdowns."""

    value: str
    label: str


class MarksOverview(BaseModel):
    trimesters: list[Option] = []
    selected: str | None = None     # the trimester `courses` belong to: the latest
    courses: list[Option] = []


class MarkComponent(BaseModel):
    name: str                       # e.g. "Attendance", "Class Tests", "Mid-term Exam"
    obtained: float | None = None
    max: float | None = None
    absent: bool = False
    rule: str | None = None         # how the tests count, e.g. "Best 3 (Three)"
    tests: list[MarkComponent] = []  # the single tests behind this result


class CourseMarks(BaseModel):
    course: str | None = None       # e.g. "CSE 2217: Data Structure..."
    trimester: str | None = None
    total_class: int | None = None
    present: int | None = None
    components: list[MarkComponent] = []
    total_obtained: float | None = None
    total_max: float | None = None


class ClassMeeting(BaseModel):
    """One class that was held."""

    date: str                       # "2026-11-03"
    status: str                     # present | absent | late | unknown
    punched_at: str | None = None   # "08:31 AM", if the card reader noted it


class ClassTime(BaseModel):
    day: str
    time: str                       # "08:30 AM - 09:50 AM"
    room: str | None = None


class Counselling(BaseModel):
    day: str
    times: list[str]
    room: str | None = None


class Teacher(BaseModel):
    name: str
    initials: str | None = None
    designation: str | None = None
    email: str | None = None
    room: str | None = None
    counselling: list[Counselling] = []


class CourseDetails(BaseModel):
    """A course beyond its marks. Standing is None until there are marks to rank by."""

    grade: str | None = None
    rank: int | None = None
    students: int | None = None
    average: float | None = None    # of the class, in the same marks as the total
    highest: float | None = None
    classes: list[ClassMeeting] = []  # newest first
    schedule: list[ClassTime] = []
    teacher: Teacher | None = None


class CourseTimes(BaseModel):
    """Where a course meets, and with whom."""

    course: str                     # as in MarksOverview: "CSE 2217: ... (A) 3.00"
    schedule: list[ClassTime] = []
    teacher: str | None = None
    initials: str | None = None


# --- Faculty timetables ---

class FacultyMember(BaseModel):
    id: str
    name: str
    initials: str | None = None


class FacultyList(BaseModel):
    trimester: str                  # "Fall 2026"
    teachers: list[FacultyMember] = []


class FacultySlot(BaseModel):
    day: str
    time: str                       # "08:30 AM - 09:50 AM"
    kind: str                       # class | counselling | office | other
    title: str | None = None        # "CSE 2217 (A)", or a note on the other kinds
    room: str | None = None


class FacultyWeek(BaseModel):
    slots: list[FacultySlot] = []   # Saturday first, then by time


# --- Exam routine (links to published Google-Sheet routines, by program) ---

class ExamRoutineLink(BaseModel):
    label: str                      # e.g. "Exam Routine BSCSE, BSDS Summer 2026"
    url: str                        # the published Google-Sheet URL


class ExamRoutineResponse(BaseModel):
    routines: list[ExamRoutineLink] = []


# --- Exam slots (what those sheets say) ---

class ExamSlot(BaseModel):
    day: int                        # exam day 1-7, not a date
    slot: int                       # 1-3 on that day


class ExamCourse(BaseModel):
    code: str                       # "CSE 4509"
    slots: list[ExamSlot] = []      # several: it depends on the section
    only_final: bool = False        # no mid-term exam


class ExamTime(BaseModel):
    start: int                      # minutes since midnight
    end: int


class ExamSheet(ExamRoutineLink):
    label: str = ""
    url: str = ""
    trimester: str | None = None    # "Spring 2027", from the sheet itself
    times: list[ExamTime] = []      # of slots 1-3, except on a Friday; empty if not given
    courses: list[ExamCourse] = []  # empty if the sheet couldn't be read for certain
    read_at: str | None = None      # ISO 8601


class ExamSlotsResponse(BaseModel):
    sheets: list[ExamSheet] = []
