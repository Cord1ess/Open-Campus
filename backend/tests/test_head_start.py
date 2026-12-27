"""What the server does before it is asked: a login form that is ready when the student
is, and the dashboard's data on its way while the app still draws. Neither may ever mix
up two students."""
from __future__ import annotations

import asyncio
import gc
import weakref

import pytest

from app.auth import session_store
from app.ucam import head_start, http, login as ucam_login
from app.ucam.session import UcamLoginError

from .conftest import CREDENTIALS
from .fake_ucam import BILL, HOME, LOGIN, PHOTO

FORM, SUBMIT = f"GET {LOGIN}", f"POST {LOGIN}"
WITH_DASHBOARD = CREDENTIALS | {"preload": True}


@pytest.fixture
def clients(ucam, monkeypatch):
    """Every UCAM client made during the test."""
    made = []
    new_client = http.new_ucam_client
    monkeypatch.setattr(http, "new_ucam_client", lambda: made.append(new_client()) or made[-1])
    return made


async def _prepared():
    await ucam_login.prepare()
    await asyncio.wait([ucam_login._prepared.form])


# --- the prepared login form ------------------------------------------------


async def test_prepared_form_saves_a_request(ucam, anon):
    assert (await anon.post("/auth/prepare")).status_code == 204
    await _prepared()  # a second screen doesn't fetch another one
    assert ucam.log == [FORM]
    ucam.reset_log()
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 200
    assert ucam.log == [SUBMIT, f"GET {HOME}"]


async def test_a_prepared_form_serves_one_login_only(ucam, clients):
    await _prepared()
    one, two = await asyncio.gather(ucam_login.login("a", "y"), ucam_login.login("b", "y"))
    assert one.client is not two.client
    assert {one.client, two.client} == set(clients)
    assert one.client.cookies.jar is not two.client.cookies.jar


async def test_an_old_form_is_closed_not_used(ucam, clients, monkeypatch):
    monkeypatch.setattr(ucam_login, "_PREPARED_SECONDS", 0)
    await _prepared()
    await _prepared()
    live = await ucam_login.login("x", "y")
    assert live.client is clients[2]
    assert [c.is_closed for c in clients] == [True, True, False]


async def test_unused_form_is_closed_at_shutdown(ucam, clients):
    await _prepared()
    await ucam_login.discard_prepared()
    assert clients[0].is_closed


async def test_login_survives_a_failed_preparation(ucam, clients):
    ucam.failing.add(LOGIN)
    await _prepared()
    ucam.failing.clear()
    assert await ucam_login.login("x", "y")
    assert [c.is_closed for c in clients] == [True, False]


async def test_prepared_form_that_ucam_turns_down_is_replaced(ucam, clients, monkeypatch):
    await _prepared()
    answers = iter([500])
    respond = type(ucam)._login

    def once_broken(request):
        if request.method == "POST" and next(answers, None):
            return http.httpx.Response(500)
        return respond(ucam, request)

    monkeypatch.setattr(ucam, "_login", once_broken)
    assert await ucam_login.login("x", "y")
    assert ucam.log == [FORM, SUBMIT, FORM, SUBMIT, f"GET {HOME}"]
    assert [c.is_closed for c in clients] == [True, False]


async def test_wrong_password_is_sent_to_ucam_once(ucam, clients):
    await _prepared()
    with pytest.raises(UcamLoginError):
        await ucam_login.login("x", "wrong")
    assert ucam.log == [FORM, SUBMIT]
    assert clients[0].is_closed


# --- the dashboard's head start ---------------------------------------------


async def _login(anon, body) -> dict:
    r = await anon.post("/auth/login", json=body)
    anon.headers["Authorization"] = f"Bearer {r.json()['token']}"
    return r.json()


async def test_dashboard_is_read_once_and_later_requests_are_live(ucam, anon):
    login = await _login(anon, WITH_DASHBOARD)
    assert login["home"]["name"] == "Test Student"
    ucam.reset_log()
    paths = ["results", "attendance", "notices", "avatar"]
    first = await asyncio.gather(*(anon.get(f"/student/{p}") for p in paths))
    assert [r.status_code for r in first] == [200] * 4
    assert ucam.calls == 4
    second = await asyncio.gather(*(anon.get(f"/student/{p}") for p in paths))
    assert [r.content for r in second] == [r.content for r in first]
    assert ucam.calls == 8
    await anon.get("/student/home")
    assert ucam.log[-1] == f"GET {HOME}"


async def test_without_preload_nothing_is_read_ahead(ucam, anon):
    login = await _login(anon, CREDENTIALS)
    assert login["home"] is None
    await asyncio.sleep(0.01)
    assert ucam.log == [FORM, SUBMIT, f"GET {HOME}"]


async def test_a_tap_waits_for_one_read_at_most(ucam, anon):
    ucam.latency = 0.01
    await _login(anon, WITH_DASHBOARD)
    ucam.reset_log()
    await anon.get("/student/bill")
    assert ucam.log.index(f"GET {BILL}") <= 1


async def test_what_nobody_asks_for_is_dropped(ucam, anon, monkeypatch):
    monkeypatch.setattr(head_start, "_KEEP_SECONDS", 0.02)
    await _login(anon, WITH_DASHBOARD)
    session = next(iter(session_store._sessions.values())).session
    assert session.early
    await asyncio.sleep(0.05)
    assert not session.early


async def test_logout_stops_the_head_start(ucam, anon):
    ucam.latency = 0.02
    await _login(anon, WITH_DASHBOARD)
    session = next(iter(session_store._sessions.values())).session
    waiting = list(session.early.values())
    await anon.post("/auth/logout")
    await asyncio.wait(waiting)
    assert all(task.cancelled() for task in waiting)
    assert f"GET {PHOTO}" not in ucam.log


async def test_a_failed_read_is_reported_and_then_tried_again(ucam, anon):
    path = f"{HOME}/GetStudentResultSummary"
    ucam.failing.add(path)
    await _login(anon, WITH_DASHBOARD)
    assert (await anon.get("/student/results")).status_code == 502
    ucam.failing.clear()
    assert (await anon.get("/student/results")).status_code == 200


async def test_nothing_of_a_student_stays_in_memory_after_logging_out(ucam, anon):
    r = await anon.post("/auth/login", json=WITH_DASHBOARD)
    entry, = session_store._sessions.values()
    left = weakref.ref(entry.session)
    del entry
    await anon.post("/auth/logout", headers={"Authorization": f"Bearer {r.json()['token']}"})
    await asyncio.sleep(0.01)
    gc.collect()
    assert left() is None
