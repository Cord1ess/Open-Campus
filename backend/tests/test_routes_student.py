"""Route-level tests for /student/*: response shapes the Flutter models read, and
the status-code contract (409 = UCAM session dead, 502 = portal unreachable)."""
from __future__ import annotations

import pytest

from .fake_ucam import (
    ADVISING, BILL, HISTORY, HOME, LOGIN, MARKS, PHOTO, ROLL)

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
    "/student/faculty": {
        "trimester": "Fall 2026",
        "teachers": [{"id": "9", "name": "A.B. Teacher", "initials": "ABT"},
                     {"id": "31", "name": "Dr. Zed Teacher", "initials": "DrZT"}],
    },
    "/student/faculty/31": {"slots": [
        {"day": "Saturday", "time": "09:51 AM - 10:41 AM", "kind": "office",
         "title": "OBE Meeting", "room": "919 B"},
        {"day": "Sunday", "time": "08:30 AM - 09:50 AM", "kind": "class",
         "title": "CSE 2217 (A)", "room": "524"},
        {"day": "Sunday", "time": "01:51 PM - 03:11 PM", "kind": "counselling",
         "title": None, "room": "919 (B)"}]},
    "/student/marks": {
        "trimesters": [{"value": "261", "label": "Spring 2026"},
                       {"value": "253", "label": "Fall 2025"}],
        "selected": "261",
        "courses": [{"value": "11", "label": "CSE 11: Course 11"},
                    {"value": "12", "label": "CSE 12: Course 12"},
                    {"value": "13", "label": "CSE 13: Course 13"}],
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
        "components": [
            {"name": "Class Tests", "obtained": 15.5, "max": 20.0, "absent": False,
             "rule": "Best 3 (Three)", "tests": [
                 {"name": "Class Tests 1", "obtained": 15.5, "max": 20.0,
                  "absent": False, "rule": None, "tests": []},
                 {"name": "Class Tests 2", "obtained": None, "max": 20.0,
                  "absent": True, "rule": None, "tests": []}]},
            {"name": "Mid-term Exam", "obtained": 12.0, "max": 30.0, "absent": False,
             "rule": None, "tests": []}],
        "total_obtained": 27.5, "total_max": 50.0,
    },
    "/student/marks/details?trimester=261&course=12": {
        "grade": None, "rank": 4, "students": 38, "average": 24.1, "highest": 41.0,
        "classes": [
            {"date": "2026-02-03", "status": "absent", "punched_at": None},
            {"date": "2026-02-01", "status": "present", "punched_at": "08:31 AM"}],
        "schedule": [{"day": "Sunday", "time": "08:30 AM - 09:50 AM", "room": "624"}],
        "teacher": {
            "name": "Dr. Teacher", "initials": "DrT", "designation": None,
            "email": "teacher@example.com", "room": "919 (B)", "counselling": [
                {"day": "Sunday", "times": ["09:50 AM - 11:10 AM"], "room": "919 (B)"}]},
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
        "day": "Tuesday", "course_code": "CSE 3411", "title": None, "section": "A",
        "start": "08:30 AM", "end": "09:50 AM",
    }
    # The university assigns this one; its code ends in a letter.
    assert home["routine"][2] == {
        "day": "Tuesday", "course_code": "CSE 4000A",
        "title": "Final Year Design Project - I", "section": "I",
        "start": "11:11 AM", "end": "01:40 PM",
    }


async def test_avatar_proxies_the_photo(api, ucam):
    r = await api.get("/student/avatar")
    assert r.status_code == 200
    assert r.content == ucam.photo
    assert r.headers["content-type"] == "image/jpeg"
    # One browser may be used by several students: never reuse a cached photo.
    assert r.headers["cache-control"] == "no-store"
    assert r.headers["x-content-type-options"] == "nosniff"


@pytest.mark.parametrize("photo, status, media_type", [
    (b"\x89PNG\r\n\x1a\n...", 200, "image/png"),
    (b"GIF89a...", 200, "image/gif"),
    (b"RIFF\0\0\0\0WEBPVP8 ", 200, "image/webp"),
    (b"<svg onload=alert(1)>", 404, None),
    (b"<script>alert(1)</script>", 404, None),
    (b"\xff\xd8\xff" + bytes(2 * 1024 * 1024), 502, None),
], ids=lambda v: f"{v[:12]}" if isinstance(v, bytes) else None)
async def test_avatar_accepts_only_modest_real_images(api, ucam, photo, status, media_type):
    ucam.photo = photo
    r = await api.get("/student/avatar")
    assert r.status_code == status
    if media_type:
        assert r.headers["content-type"] == media_type


@pytest.mark.parametrize("target", [
    "http://169.254.169.254/latest/", "https://evil.test/x.jpg",
    "http://ucam.uiu.ac.bd:8080/x.jpg", "http://[bad",
])
async def test_avatar_redirect_never_leaves_ucam(api, ucam, target):
    ucam.redirects[PHOTO] = target
    r = await api.get("/student/avatar")
    assert r.status_code == 502
    assert ucam.log == [f"GET {PHOTO}"]


@pytest.mark.parametrize("target", [
    "/Upload/photo.jpg", "http://ucam.uiu.ac.bd/Upload/photo.jpg",
])
async def test_avatar_redirect_within_ucam_is_followed(api, ucam, target):
    ucam.redirects["/Images/photo.jpg"] = target
    ucam.photo_paths.add("/Upload/photo.jpg")
    assert (await api.get("/student/avatar")).status_code == 200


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


async def test_dead_session_redirecting_over_plain_http_is_409(api, ucam):
    ucam.redirects[f"{HOME}/GetNotice"] = f"http://ucam.uiu.ac.bd{LOGIN}"
    assert (await api.get("/student/notices")).status_code == 409


@pytest.mark.parametrize("path", ALL_ROUTES)
async def test_dead_session_is_409(api, ucam, path):
    # Consume the landing page so /student/home has to go upstream too.
    await api.get("/student/home")
    ucam.dead = True
    r = await api.get(path)
    assert r.status_code == 409
    assert r.json() == {"detail": "UCAM session expired. Please re-login."}


@pytest.mark.parametrize("path, page", [
    ("/student/home", HOME), ("/student/bill", BILL), ("/student/advising", ADVISING),
    ("/student/course-history", HISTORY), ("/student/marks", MARKS)])
async def test_a_notice_in_place_of_a_page_is_502_not_empty(api, ucam, path, page):
    """The app would replace what it has saved with the empty answer."""
    await api.get("/student/home")
    ucam.bodies[page] = "<html>UCAM is under maintenance</html>"
    assert (await api.get(path)).status_code == 502
    del ucam.bodies[page]
    assert (await api.get(path)).status_code == 200
    assert (await api.get("/student/avatar")).status_code == 200


async def test_an_error_object_is_not_an_empty_list(api, ucam):
    ucam.methods["GetStudentAttendanceSummary"] = {"error": "x"}
    assert (await api.get("/student/attendance")).status_code == 502
    ucam.methods["GetStudentAttendanceSummary"] = None
    assert (await api.get("/student/attendance")).json() == {"courses": []}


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


@pytest.mark.parametrize("query, status", [
    ("courses?trimester=", 422),
    ("courses?trimester=" + "z" * 65, 422),
    ("courses?trimester=999", 404),
    ("course?trimester=261&course=" + "q" * 65, 422),
    ("course?trimester=261&course=999", 404),
    ("course?trimester=253&course=11", 404),  # another trimester's course
])
async def test_marks_reject_unknown_selections(api, ucam, query, status):
    await api.get("/student/marks/trimesters")
    await api.get("/student/marks/courses?trimester=253")
    assert (await api.get(f"/student/marks/{query}")).status_code == status


async def test_student_responses_are_never_cached(api, ucam):
    for path in ("/student/home", "/student/results", "/auth/me"):
        assert (await api.get(path)).headers["cache-control"] == "no-store"
    ucam.dead = True
    assert (await api.get("/student/results")).headers["cache-control"] == "no-store"
