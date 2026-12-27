"""Shared fixtures: the real app wired to a fake UCAM (no network anywhere)."""
from __future__ import annotations

import httpx
import pytest

from app import main
from app.auth import login_guard, session_store
from app.config import settings
from app.ucam import http as ucam_http
from app.ucam import login as ucam_login, navigator
from app.ucam.endpoints import exam_slots, faculty
from app.ucam.login import login

from .fake_ucam import FakeUcam

CREDENTIALS = {"student_id": "x", "password": "y"}


@pytest.fixture
def ucam(monkeypatch) -> FakeUcam:
    """A fake portal that every UCAM client created during the test talks to. The
    clients are the real ones (hooks included), with only the transport replaced."""
    fake = FakeUcam()
    new_client = ucam_http.new_ucam_client

    def new_fake_client() -> httpx.AsyncClient:
        client = new_client()
        client._transport = httpx.MockTransport(fake)
        client._mounts = {}
        return client

    monkeypatch.setattr(settings, "per_user_min_interval_seconds", 0.0)
    monkeypatch.setattr(ucam_http, "new_ucam_client", new_fake_client)
    monkeypatch.setattr(ucam_login, "_prepared", None)
    monkeypatch.setattr(navigator, "_shortcut_failures", 0)
    faculty._cache.clear()
    exam_slots.clear()
    login_guard.account_limiter._hits.clear()
    login_guard.address_limiter._hits.clear()
    session_store._sessions.clear()
    yield fake
    session_store._sessions.clear()


@pytest.fixture
async def anon():
    """A client of our API that is not logged in."""
    transport = httpx.ASGITransport(app=main.app, raise_app_exceptions=False)
    async with httpx.AsyncClient(transport=transport, base_url="http://api") as c:
        yield c


@pytest.fixture
async def api(ucam, anon):
    """A client of our API holding a fresh login; the login's calls are not logged."""
    r = await anon.post("/auth/login", json=CREDENTIALS)
    assert r.status_code == 200
    anon.headers["Authorization"] = f"Bearer {r.json()['token']}"
    ucam.reset_log()
    return anon


@pytest.fixture
async def session(ucam):
    """A live UcamSession, for tests below the route layer. The home page that
    login downloaded is discarded, so every call the test makes is visible."""
    live = await login("x", "y")
    live.landing_home = None
    ucam.reset_log()
    yield live
    await live.aclose()
