"""Route-level tests for /student/*: response shapes the Flutter models read, and
the status-code contract (409 = UCAM session dead, 502 = portal unreachable)."""
from __future__ import annotations

import pytest

from .fake_ucam import ROLL

HAPPY = {
    "/student/results": {
        "semesters": [{"academic_calendar_id": 113, "year": 2025,
                       "semester": "Fall", "gpa": 3.85, "cgpa": 3.29}],
        "latest_cgpa": 3.29,
    },
    "/student/attendance": {
        "courses": [{"course_code": "CSE 3411", "title": "System Analysis",
                     "section": "A", "absent": 3, "present": 21,
                     "total_held": 24, "remaining": 0}],
    },
    "/student/notices": {
        "notices": [{"notice_id": "7", "title": "Exam", "description": "d",
                     "type": "General", "program": None, "posted_by": "Office",
                     "posted_date": "/Date(1719000000000)/", "file_path": None}],
    },
    "/student/exam-routine": {
        "routines": [
            {"label": "Exam Routine BSCSE & BSDS Summer 2026",
             "url": "https://docs.google.com/spreadsheets/d/e/one/pubhtml"},
            {"label": "Exam Routine BBA Summer 2026",
             "url": "https://docs.google.com/spreadsheets/d/e/two/pubhtml"},
        ],
    },
    "/student/bill": {
        "total_billed": 19500.0, "total_discount": 0.0, "total_paid": 0.0,
        "balance": -25.0,
        "items": [{"fee_type": "Tuition Fee", "course_code": "CSE 2217",
                   "credit": 3.0, "amount": 19500.0, "discount": 0.0,
                   "payment": 0.0, "trimester": "[261] Spring 2026",
                   "date": "25-Feb-26", "remark": None}],
        "payment_methods": [{"code": "bk", "name": "bKash"}],
    },
    "/student/advising": {
        "offered": [{"code": "CSE 4181", "title": "Mobile Apps", "credit": 3.0,
                     "group": None, "offered_trimester": "10th",
                     "mandatory": True}],
        "taken": [{"code": "CSE 2213", "title": "Discrete Math", "credit": 3.0,
                   "group": "Core", "offered_trimester": "3rd",
                   "mandatory": False}],
    },
    "/student/course-history": {
        "program": "BSCSE", "batch": None, "cgpa": 3.29,
        "degree_requirement": None, "completed_credits": 90.0,
        "attempted_credits": None, "waived_credits": None, "probation": None,
        "courses": [
            {"trimester": "253", "course_code": "CSE 2213",
             "course_name": "Discrete Math", "credit": 3.0, "grade": "A-",
             "point": 3.67, "is_running": False},
            {"trimester": "261", "course_code": "CSE 3411",
             "course_name": "System Analysis", "credit": 3.0, "grade": None,
             "point": None, "is_running": True},
        ],
        "trimester_gpas": [{"trimester": "253", "credit": 12.0, "gpa": 3.85,
                            "cgpa": 3.29}],
    },
    "/student/marks/trimesters": [
        {"value": "261", "label": "Spring 2026"},
        {"value": "253", "label": "Fall 2025"},
    ],
    "/student/marks/courses?trimester=261": [
        {"value": "11", "label": "CSE 11: Course 11"},
        {"value": "12", "label": "CSE 12: Course 12"},
        {"value": "13", "label": "CSE 13: Course 13"},
    ],
    "/student/marks/course?trimester=261&course=12": {
        "course": "CSE 12: Course 12", "trimester": None, "total_class": 24,
        "present": 21,
        "components": [{"name": "Mid-term Exam", "obtained": 12.0, "max": 30.0}],
        "total_obtained": 50.0, "total_max": 60.0,
    },
}
ALL_ROUTES = [*HAPPY, "/student/home", "/student/avatar"]


@pytest.mark.parametrize("path", HAPPY)
async def test_happy_path_shape(api, path):
    r = await api.get(path)
    assert r.status_code == 200
    assert r.json() == HAPPY[path]


async def test_home_shape(api):
    r = await api.get("/student/home")
    assert r.status_code == 200
    home = r.json()
    assert home["name"] == "Test Student"
    assert home["roll"] == ROLL
    assert home["photo_url"] == "https://ucam.uiu.ac.bd/Images/photo.jpg"
    assert home["program_id"] == 3
    assert home["current_term"] == {"code": "261", "name": "Spring 2026"}
    assert [t["code"] for t in home["next_terms"]] == ["262", "263"]
    assert home["cgpa"] == 3.29
    assert home["current_balance"] == -25.0
    assert home["total_billed"] == 455653.0
    assert home["advisor"]["name"] == "Dr. Advisor"
    assert home["routine"][1] == {
        "day": "Tuesday", "course_code": "CSE 3411", "section": "A",
        "start": "08:30 AM", "end": "09:50 AM",
    }


async def test_avatar_proxies_the_photo(api):
    r = await api.get("/student/avatar")
    assert r.status_code == 200
    assert r.content == b"JPEG"
    assert r.headers["content-type"] == "image/jpeg"
    assert r.headers["cache-control"] == "private, max-age=3600"


async def test_notices_use_the_students_program_and_roll(api, ucam):
    await api.get("/student/notices")
    # UCAM's own page sends the program id with a trailing space.
    assert ucam.method_payloads == [{"program": "3 ", "roll": ROLL}]


async def test_course_without_marks_is_null(api, ucam):
    ucam.unmarked.add("12")
    r = await api.get("/student/marks/course?trimester=261&course=12")
    assert r.status_code == 200
    assert r.json() is None


async def test_bill_falls_back_to_home_balance(api, ucam):
    ucam.balance = ""
    assert (await api.get("/student/bill")).json()["balance"] == -25.0


@pytest.mark.parametrize("path", ALL_ROUTES)
async def test_dead_session_is_409(api, ucam, path):
    # Consume the landing page so /student/home has to go upstream too.
    await api.get("/student/home")
    ucam.dead = True
    r = await api.get(path)
    assert r.status_code == 409
    assert r.json() == {"detail": "UCAM session expired. Please re-login."}


@pytest.mark.parametrize("path", ALL_ROUTES)
async def test_unreachable_portal_is_502(api, ucam, path):
    await api.get("/student/home")
    ucam.failing.add("*")
    r = await api.get(path)
    assert r.status_code == 502
    assert r.json() == {
        "detail": "Couldn't reach the university portal. Please try again."}


@pytest.mark.parametrize("path", ALL_ROUTES)
async def test_requires_a_token(anon, path):
    assert (await anon.get(path)).status_code == 401
    r = await anon.get(path, headers={"Authorization": "Bearer nope"})
    assert r.status_code == 401
    assert r.headers["www-authenticate"] == "Bearer"
