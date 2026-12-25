"""How many UCAM requests each endpoint costs. They go out one by
one with a pause between them, so an extra call is a visible delay for the student."""
from __future__ import annotations

import asyncio

import pytest

from app.ucam.endpoints import home

from .fake_ucam import HOME


@pytest.mark.parametrize("path, calls", [
    ("home", 0),  # answered from the page login just downloaded
    ("results", 1),
    ("attendance", 1),
    ("notices", 1),
    ("avatar", 1),
    ("exam-routine", 1),
    ("course-history", 2),
    ("bill", 2),
    ("advising", 2),
    ("marks/trimesters", 2),
    ("faculty", 4),
    ("marks/details?trimester=261&course=12", 5),
])
async def test_first_call_after_login(api, ucam, path, calls):
    await api.get(f"/student/{path}")
    assert ucam.calls == calls


@pytest.mark.parametrize("path", ["course-history", "bill", "advising", "marks/trimesters"])
async def test_second_visit_goes_straight_to_the_page(api, ucam, path):
    await api.get(f"/student/{path}")
    ucam.reset_log()
    await api.get(f"/student/{path}")
    assert ucam.calls == 1


async def test_faculty_is_read_once_for_everyone(api, ucam):
    await api.get("/student/faculty")
    ucam.reset_log()
    assert (await api.get("/student/faculty")).json()["teachers"]
    assert ucam.calls == 0
    for _ in range(2):
        await api.get("/student/faculty/31")
    assert ucam.calls == 1


async def test_app_bootstrap(api, ucam):
    await asyncio.gather(*(
        api.get(f"/student/{p}")
        for p in ("home", "results", "attendance", "notices", "avatar")))
    assert ucam.calls == 4


async def test_marks_screen(api, ucam):
    ucam.courses["261"] = ["1", "2", "3", "4", "5"]
    await api.get("/student/marks/trimesters")
    await api.get("/student/marks/courses?trimester=261")
    await asyncio.gather(*(
        api.get(f"/student/marks/course?trimester=261&course={i}") for i in range(1, 6)))
    assert ucam.calls == 7


async def test_refreshing_home_is_always_live(api, ucam):
    await api.get("/student/home")
    for _ in range(2):
        ucam.reset_log()
        ucam.bodies[HOME] = '<span id="ctl00_MainContainer_SI_Name">New Name</span>'
        assert (await api.get("/student/home")).json()["name"] == "New Name"
        assert ucam.calls == 1


async def test_old_landing_page_is_not_used(api, ucam, monkeypatch):
    monkeypatch.setattr(home, "_LANDING_MAX_AGE_SECONDS", 0)
    await api.get("/student/home")
    assert ucam.calls == 1
