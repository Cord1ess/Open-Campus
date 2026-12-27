"""Nothing about a student reaches the server's log, nor the token the app holds."""
from __future__ import annotations

import asyncio
import base64
import json
import logging

import pytest
from pydantic import BaseModel

from app.api import student
from app.core import private_logs

from .conftest import CREDENTIALS
from .fake_ucam import ROLL

ORIGIN = "https://cord1ess.github.io"


class _Marks(BaseModel):
    total: int


def _unexpected(*_):
    _Marks(total="SECRET MARKS")


def _access_line(target: str) -> str:
    record = logging.getLogger("uvicorn.access").makeRecord(
        "uvicorn.access", logging.INFO, "", 0, '%s - "%s %s HTTP/%s" %d',
        ("203.0.113.7:4711", "GET", target, "1.1", 200), None)
    assert all(f(record) for f in logging.getLogger("uvicorn.access").filters)
    return record.getMessage()


@pytest.mark.parametrize("target, shown", [
    ("/student/marks/course?trimester=261&course=99", "/student/marks"),
    ("/student/faculty/31", "/student/faculty"),
    ("/auth/login", "/auth/login"),
    ("/health", "/health"),
    ("/", "/"),
])
def test_requests_are_logged_without_who_and_what(target, shown):
    assert _access_line(target) == f'- - "GET {shown} HTTP/1.1" 200'


async def test_an_unexpected_error_is_answered_and_its_message_kept_out(
        api, monkeypatch, caplog):
    monkeypatch.setattr(student.home, "get_home", _unexpected)
    r = await api.get("/student/home", headers={"Origin": ORIGIN})
    assert r.status_code == 500
    assert r.json() == {"detail": "Something went wrong. Please try again."}
    assert r.headers["cache-control"] == "no-store"
    assert "ValidationError" in caplog.text and "_unexpected" in caplog.text
    assert "SECRET" not in caplog.text


async def test_a_failed_background_task_is_logged_without_its_message(caplog):
    loop = asyncio.get_running_loop()
    task = loop.create_task(asyncio.to_thread(_unexpected))
    await asyncio.wait([task])
    private_logs.background_failure(loop, {
        "message": "Task exception was never retrieved",
        "exception": task.exception(), "future": task})
    assert "never retrieved" in caplog.text and "ValidationError" in caplog.text
    assert "SECRET" not in caplog.text


async def test_a_portal_error_does_not_name_the_teacher(api, ucam, caplog):
    ucam.failing.add("*")
    r = await api.get("/student/faculty/31987")
    assert r.status_code == 502
    assert "/student/faculty/{teacher}" in caplog.text
    assert "31987" not in caplog.text


async def test_a_whole_visit_leaves_no_trace_of_the_student(api, caplog):
    caplog.set_level(logging.DEBUG)
    for path in ("home", "bill", "course-history", "advising", "marks", "avatar"):
        assert (await api.get(f"/student/{path}")).status_code == 200
    ours = "\n".join(r.getMessage() for r in caplog.records
                     if r.name.startswith("open_campus"))
    for private in (ROLL, "Test Student", "3.29", "455,653", "Dr. Advisor"):
        assert private not in ours


async def test_the_token_says_nothing_about_the_student(ucam, anon):
    token = (await anon.post("/auth/login", json=CREDENTIALS)).json()["token"]
    payload = token.split(".")[1]
    claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
    assert claims.keys() == {"sub", "exp", "iat"}
