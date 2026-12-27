"""Many students at once: each gets their own data and nobody else's."""
from __future__ import annotations

import asyncio
import random
from urllib.parse import parse_qs

import httpx
import pytest

from app import main
from app.auth import session_store
from app.ucam import http as ucam_http

from .fake_ucam import LOGIN, FakeUcam

STUDENTS = [f"01123{n:05}" for n in range(40)]
_PAGES = ("/student/home", "/student/bill", "/student/course-history", "/auth/me")


class _Portal(FakeUcam):
    """One portal for everyone, which goes by the login cookie alone, as UCAM does.
    Its answers take a random while, so that the students' requests interleave."""

    async def __call__(self, request: httpx.Request) -> httpx.Response:
        await asyncio.sleep(random.random() / 500)
        if request.url.path == LOGIN and request.method == "POST":
            who = parse_qs(request.content.decode())["logMain$UserName"][0]
            answer = await super().__call__(request)
            answer.headers["set-cookie"] = f".ASPXAUTH={who}; path=/; secure"
            return answer
        # No await between here and the page that is made for this student.
        cookie = request.headers.get("cookie", "")
        self.roll = cookie.partition(".ASPXAUTH=")[2].partition(";")[0]
        self.balance = f"-{self.roll.lstrip('0')}"
        return await super().__call__(request)


@pytest.fixture
def portal(ucam, monkeypatch):
    shared = _Portal()
    make = ucam_http.new_ucam_client

    def client():
        made = make()
        made._transport = httpx.MockTransport(shared)
        return made

    monkeypatch.setattr(ucam_http, "new_ucam_client", client)
    return shared


async def _visit(roll: str) -> None:
    transport = httpx.ASGITransport(app=main.app)
    async with httpx.AsyncClient(transport=transport, base_url="http://api") as app:
        r = await app.post("/auth/login", json={
            "student_id": roll, "password": "pw", "preload": True})
        assert r.status_code == 200, r.text
        assert r.json()["roll"] == r.json()["home"]["roll"] == roll
        app.headers["Authorization"] = f"Bearer {r.json()['token']}"
        for _ in range(3):
            answers = await asyncio.gather(*(app.get(p) for p in _PAGES))
            assert [a.status_code for a in answers] == [200] * len(_PAGES)
            home, _bill, _history, me = (a.json() for a in answers)
            assert home["roll"] == me["roll"] == roll
            others = set(STUDENTS) - {roll}
            for answer in answers:
                assert not any(other.lstrip("0") in answer.text for other in others)
        await app.post("/auth/logout")
        assert (await app.get("/student/home")).status_code == 401


async def test_students_at_the_same_time_never_see_each_other(portal):
    await asyncio.gather(*(_visit(roll) for roll in STUDENTS))
    assert not session_store._sessions
