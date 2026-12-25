"""Offline parsing tests using the exact JSON shapes captured from UCAM (HAR,
2026-06-28). No live network — these guard against parser regressions and act as
documentation of the upstream format.
"""
from __future__ import annotations

import pytest

from app.schemas.student import CourseAttendance, SemesterResult
from app.ucam.endpoints.notices import parse_notices
from app.ucam.page_methods import parse_rows
from app.ucam.session import UcamError

# Real shapes from GetStudentResultSummary (values anonymized but structure exact).
RESULTS_D = [
    {"__type": "ParentalPortal.ViewModels.StudentResultSummary",
     "AcademicCalenderID": 113, "Year": 2025, "TypeName": "Fall",
     "GPA": 3.85, "TranscriptCGPA": 3.29},
    {"__type": "ParentalPortal.ViewModels.StudentResultSummary",
     "AcademicCalenderID": 112, "Year": 2025, "TypeName": "Summer",
     "GPA": 2.54, "TranscriptCGPA": 3.18},
]

ATTENDANCE_D = [
    {"__type": "ParentalPortal.ViewModels.StudentAttendanceSummary",
     "StudentID": 50000, "FormalCode": "CSE 3411",
     "Title": "System Analysis and Design", "SectionName": "A",
     "AbsentCount": 3, "PresentCount": 21, "TotalClassHeld": 24, "RemainClass": 0},
    {"__type": "ParentalPortal.ViewModels.StudentAttendanceSummary",
     "StudentID": 50000, "FormalCode": "MATH 2205",
     "Title": "Probability and Statistics", "SectionName": "O",
     "AbsentCount": 0, "PresentCount": 24, "TotalClassHeld": 24, "RemainClass": 0},
]


def test_results_map_ucam_keys():
    fall = parse_rows(SemesterResult, RESULTS_D)[0]
    assert (fall.year, fall.semester, fall.gpa) == (2025, "Fall", 3.85)
    assert fall.cgpa == 3.29  # TranscriptCGPA


def test_attendance_maps_ucam_keys():
    cse = parse_rows(CourseAttendance, ATTENDANCE_D)[0]
    assert (cse.course_code, cse.section) == ("CSE 3411", "A")
    assert (cse.present, cse.total_held) == (21, 24)


@pytest.mark.parametrize("payload", [[], None, "", {}])
def test_empty_payloads_are_empty_lists(payload):
    assert parse_rows(SemesterResult, payload) == []


def test_a_malformed_row_is_skipped_without_logging_its_values(caplog):
    rows = [{**RESULTS_D[0], "GPA": None, "Year": "secret"}, RESULTS_D[1]]
    assert [r.semester for r in parse_rows(SemesterResult, rows)] == ["Summer"]
    assert "GPA" in caplog.text
    assert "secret" not in caplog.text


def test_a_wholly_unknown_format_is_an_error_not_an_empty_list():
    with pytest.raises(UcamError):
        parse_rows(SemesterResult, [{"new": "format"}])


@pytest.mark.parametrize("raw", ["", "  ", "not json", "[]", None])
def test_notices_without_content(raw):
    assert parse_notices(raw) == []
