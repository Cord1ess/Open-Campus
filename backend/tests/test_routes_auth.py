"""Route-level tests for /auth/* and the small meta endpoints."""
from __future__ import annotations

from app.auth import session_store

from .fake_ucam import HOME, LOGIN, ROLL

CREDENTIALS = {"student_id": "x", "password": "y"}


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


async def test_unreadable_landing_page_is_not_reported_as_bad_credentials(ucam, anon):
    ucam.bodies[HOME] = "<html>redesigned portal</html>"
    assert (await anon.post("/auth/login", json=CREDENTIALS)).status_code == 502
    assert not session_store._sessions


async def test_login_is_rate_limited(ucam, anon):
    for _ in range(8):
        await anon.post("/auth/login", json=CREDENTIALS)
    r = await anon.post("/auth/login", json=CREDENTIALS)
    assert r.status_code == 429
    assert int(r.headers["retry-after"]) > 0


async def test_meta_endpoints(anon):
    assert (await anon.get("/health")).json() == {"status": "ok"}
    assert "unofficial" in (await anon.get("/disclaimer")).json()["disclaimer"]
    assert set((await anon.get("/transparency")).json()) == {
        "we_do_not_store", "how_it_works"}
