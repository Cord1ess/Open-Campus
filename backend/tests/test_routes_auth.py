"""Route-level tests for /auth/* and the small meta endpoints."""
from __future__ import annotations

import httpx
import pytest

from app.auth import login_guard, session_store
from app.main import app
from app.ucam import http

from .conftest import CREDENTIALS
from .fake_ucam import HOME, LOGIN, ROLL


async def test_login_me_logout(ucam, anon):
    r = await anon.post("/auth/login", json=CREDENTIALS)
    assert r.status_code == 200
    assert r.json()["roll"] == ROLL
    auth = {"Authorization": f"Bearer {r.json()['token']}"}

    assert (await anon.get("/auth/me", headers=auth)).json() == {"roll": ROLL}
    session = next(iter(session_store._sessions.values())).session

    assert (await anon.post("/auth/logout", headers=auth)).status_code == 204
    assert session.client.is_closed
    assert (await anon.get("/auth/me", headers=auth)).status_code == 401


async def test_wrong_password_is_401(ucam, anon):
    r = await anon.post("/auth/login", json={"student_id": "x", "password": "wrong"})
    assert r.status_code == 401
    assert r.json() == {"detail": "Invalid student ID or password."}
    assert not session_store._sessions


async def test_login_with_portal_down_is_502(ucam, anon):
    ucam.failing.add(LOGIN)
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 502


@pytest.mark.parametrize("answer", [
    "0|error|500|Object reference not set|", "<html>under maintenance</html>", ""])
async def test_a_portal_error_is_not_a_wrong_password(ucam, anon, monkeypatch, answer):
    form = ucam._login
    monkeypatch.setattr(ucam, "_login", lambda request: (
        form(request) if request.method == "GET" else httpx.Response(200, text=answer)))
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 502
    assert not any(login_guard.account_limiter._hits.values()), "counted as a guess"


async def test_unreadable_landing_page_is_not_reported_as_bad_credentials(ucam, anon):
    ucam.bodies[HOME] = "<html>redesigned portal</html>"
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 502
    assert not session_store._sessions


@pytest.mark.parametrize("redirect", [
    "http://[bad", "http://evil.test/Security/StudentHome.aspx?mmi=1",
    "http://ucam.uiu.ac.bd:8080/x", "//evil.test/x",
])
async def test_bad_login_redirect_is_502_and_leaks_nothing(ucam, anon, monkeypatch, redirect):
    clients = []
    new_client = http.new_ucam_client
    monkeypatch.setattr(
        http, "new_ucam_client", lambda: clients.append(new_client()) or clients[-1])
    ucam.login_redirect = redirect
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 502
    assert ucam.log == [f"GET {LOGIN}", f"POST {LOGIN}"]  # nothing left for elsewhere
    assert [c.is_closed for c in clients] == [True]


async def test_plain_http_redirect_within_ucam_is_followed_over_tls(ucam, anon):
    ucam.login_redirect = "http://ucam.uiu.ac.bd/Security/StudentHome.aspx?mmi=ab12"
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 200
    # The fake portal refuses anything but https; the login cookie must survive.
    assert ucam.last_request.headers["cookie"] == ".ASPXAUTH=ticket"


@pytest.mark.parametrize("body", [
    {"student_id": "1", "password": "CANARY" * 60},
    {"student_id": "1", "password": ["CANARY"]},
    {"student_id": 1, "password": "CANARY"},
    {"password": "CANARY"},
])
async def test_validation_errors_do_not_echo_the_password(anon, body):
    r = await anon.post("/auth/login", json=body)
    assert r.status_code == 422
    assert "CANARY" not in r.text
    assert set(r.json()["detail"][0]) == {"type", "loc", "msg"}


async def test_meta_endpoints(anon):
    assert (await anon.get("/health")).json() == {
        "status": "ok", "version": app.version}
    assert "unofficial" in (await anon.get("/disclaimer")).json()["disclaimer"]
    assert set((await anon.get("/transparency")).json()) == {
        "we_do_not_store", "how_it_works"}
