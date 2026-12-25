"""Route-level tests for the public routes: calendar, notice board, headers, CORS."""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

import httpx
import pytest

from app import main
from app.api import calendar, catalog
from app.auth.deps import current_session
from app.auth.rate_limit import public_data_limiter
from app.config import settings
from app.ucam import http as ucam_http

BACKEND = Path(__file__).resolve().parents[1]

CALENDAR_HTML = """
<p>Spring 2026 Trimester Undergraduate Programs</p>
<table><tr><th>Date</th><th>Day</th><th>Event</th></tr>
<tr><td>Jul 4 - 6, 2026</td><td>Sat-Mon</td><td>Advising</td></tr></table>"""
NOTICES_HTML = """
<div class="notice"><div class="details">
  <div class="date-container"><span class="date">June 30, 2026</span></div>
  <div class="title"><a href="https://www.uiu.ac.bd/notice/x/">Holiday  notice</a></div>
</div></div>
<div class="notice"><div class="title"><a href="">no link</a></div></div>
<a href="https://www.uiu.ac.bd/notice/page/61/">Last</a>"""


class Site:
    def __init__(self):
        self.log: list[str] = []
        self.down = False
        self.maintenance = False

    async def __call__(self, request: httpx.Request) -> httpx.Response:
        self.log.append(request.url.path)
        if self.down:
            raise httpx.ConnectError("down", request=request)
        if self.maintenance:
            return httpx.Response(200, text="<h1>Back soon</h1>")
        page = NOTICES_HTML if "/notice/" in request.url.path else CALENDAR_HTML
        return httpx.Response(200, text=page)


@pytest.fixture(autouse=True)
def site(monkeypatch):
    site = Site()
    monkeypatch.setattr(
        ucam_http, "_public_client",
        httpx.AsyncClient(transport=httpx.MockTransport(site)))
    for module in (calendar, catalog):
        module._rate._hits.clear()
    calendar._notice_fetches._hits.clear()
    calendar._calendar_cache.clear()
    calendar._notices_cache.clear()
    yield site
    calendar._calendar_cache.clear()
    calendar._notices_cache.clear()


async def test_calendar(anon, site):
    for _ in range(2):
        r = await anon.get("/calendar/academic")
    assert r.status_code == 200
    assert r.json()["fetched_at"]
    assert r.json()["calendars"] == [{
        "title": "Spring 2026 Trimester Undergraduate Programs",
        "term": "Spring 2026", "program": "Undergraduate", "revised": False,
        "events": [{"date_text": "Jul 4 - 6, 2026", "day": "Sat-Mon",
                    "event": "Advising", "start_date": "2026-07-04",
                    "end_date": "2026-07-06"}],
    }]
    assert len(site.log) == 1


async def test_notice_board(anon, site):
    r = await anon.get("/calendar/notices/uiu?page=2")
    assert r.status_code == 200
    body = r.json()
    assert body.pop("fetched_at")
    assert body == {
        "notices": [{"title": "Holiday notice", "url": "https://www.uiu.ac.bd/notice/x/",
                     "date_text": "June 30, 2026"}],
        "page": 2, "total_pages": 61,
    }
    assert (await anon.get("/calendar/notices/uiu")).json()["page"] == 1
    assert site.log == ["/notice/page/2/", "/notice/"]


@pytest.mark.parametrize("page", ["0", "-3", "501", "9" * 4000, "x"])
async def test_notice_board_page_bounds(anon, site, page):
    assert (await anon.get(f"/calendar/notices/uiu?page={page}")).status_code == 422
    assert not site.log


async def test_notice_board_does_not_repeat_failures(anon, site):
    site.down = True
    for _ in range(20):
        await anon.get("/calendar/notices/uiu?page=77")
    assert len(site.log) == 1


async def test_no_visitor_can_take_the_first_page_from_the_others(anon, site):
    for page in range(2, 120):  # uses up the allowance, then fails
        await anon.get(f"/calendar/notices/uiu?page={page}")
    assert (await anon.get("/calendar/notices/uiu")).status_code == 200
    for page in range(120, 501):
        await anon.get(f"/calendar/notices/uiu?page={page}")
    site.down = True
    assert (await anon.get("/calendar/notices/uiu")).status_code == 200  # still cached


async def test_oversized_source_page_is_refused(anon, site, monkeypatch):
    monkeypatch.setattr(ucam_http.fetch, "__kwdefaults__", {"max_bytes": 100})
    assert (await anon.get("/calendar/academic")).status_code == 502


@pytest.mark.parametrize("path", ["/calendar/academic", "/calendar/notices/uiu"])
@pytest.mark.parametrize("trouble", ["down", "maintenance"])
async def test_source_trouble_is_502_never_an_empty_list(anon, site, path, trouble):
    setattr(site, trouble, True)
    r = await anon.get(path)
    assert r.status_code == 502
    assert isinstance(r.json()["detail"], str)


async def test_maintenance_page_does_not_replace_a_good_calendar(anon, site):
    await anon.get("/calendar/academic")
    calendar._calendar_cache._entries["calendar"].fetched_at -= 10 * 24 * 3600
    site.maintenance = True
    r = await anon.get("/calendar/academic")
    assert len(site.log) == 2
    assert r.status_code == 200
    assert len(r.json()["calendars"]) == 1


async def test_walking_the_notice_board_does_not_flood_the_source(anon, site):
    codes = [
        (await anon.get(f"/calendar/notices/uiu?page={page}")).status_code
        for page in range(2, 42)
    ]
    assert codes == [200] * 30 + [502] * 10
    assert len(site.log) == 30
    assert (await anon.get("/calendar/notices/uiu?page=30")).status_code == 200  # cached


@pytest.mark.parametrize("hops, allowance", [(0, 1200), (1, 60)])
def test_public_allowance_is_shared_until_visitors_can_be_told_apart(
    monkeypatch, hops, allowance
):
    monkeypatch.setattr(settings, "trusted_proxy_hops", hops)
    assert public_data_limiter()._max == allowance


async def test_public_routes_are_rate_limited(anon, monkeypatch):
    monkeypatch.setattr(calendar._rate, "_max", 60)
    for _ in range(60):
        await anon.get("/calendar/academic")
    r = await anon.get("/calendar/notices/uiu")
    assert r.status_code == 429
    assert "retry-after" in r.headers


async def test_large_json_is_compressed_but_auth_is_not(monkeypatch, anon, site):
    monkeypatch.setitem(
        main.app.dependency_overrides, current_session,
        lambda: type("S", (), {"roll": "9" * 5000})())
    assert "content-encoding" not in (await anon.get("/auth/me")).headers
    monkeypatch.setattr(sys.modules[__name__], "CALENDAR_HTML", CALENDAR_HTML.replace(
        "<tr><td>", "<tr><td>" + "Jan 1, 2026</td><td>Thu</td><td>x</td></tr><tr><td>" * 50))
    assert (await anon.get("/calendar/academic")).headers["content-encoding"] == "gzip"


async def test_security_headers_everywhere(anon):
    for path in ("/health", "/student/home", "/nope", "/catalog/sections"):
        headers = (await anon.get(path)).headers
        assert headers["x-content-type-options"] == "nosniff"
        assert headers["referrer-policy"] == "no-referrer"
        assert "max-age" in headers["strict-transport-security"]


# --- behaviour that depends on configuration read at import time ------------

_PROBE = """
import json
from starlette.testclient import TestClient
from app.main import app
client = TestClient(app)
def preflight(method, header):
    r = client.options("/auth/login", headers={
        "Origin": "https://web", "Access-Control-Request-Method": method,
        "Access-Control-Request-Headers": header})
    return r.status_code, r.headers.get("access-control-max-age")
web = {"Origin": "https://web"}
catalog = client.get("/catalog/sections", headers=web)
cached = client.get("/catalog/sections", headers={
    **web, "If-None-Match": catalog.headers["etag"]})
big = client.post("/auth/login", headers=web, content=b"x" * 20000)
print("RESULT", json.dumps({
    "docs": [client.get(p).status_code for p in ("/docs", "/redoc", "/openapi.json")],
    "ok": preflight("POST", "authorization,content-type"),
    "method": preflight("DELETE", "authorization")[0],
    "header": preflight("GET", "x-anything")[0],
    "status": [catalog.status_code, cached.status_code, big.status_code],
    "origins": [r.headers.get("access-control-allow-origin")
                for r in (catalog, cached, big)],
    "expose": catalog.headers["access-control-expose-headers"],
    "vary": catalog.headers["vary"],
    "evil": client.get("/health", headers={"Origin": "https://evil"})
            .headers.get("access-control-allow-origin"),
}))
"""


@pytest.fixture(scope="module")
def fresh_apps():
    """What _PROBE finds in freshly imported apps, by OC_DEBUG. Starting Python is
    slow, so both start together and are shared."""
    started = {
        debug: subprocess.Popen(
            [sys.executable, "-c", _PROBE], cwd=BACKEND, text=True,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1", "OC_DEBUG": debug,
                 "OC_SESSION_SECRET": "x" * 48, "OC_CORS_ORIGINS": '["https://web"]'})
        for debug in ("false", "true")
    }
    results = {}
    for debug, process in started.items():
        out, err = process.communicate(timeout=60)
        assert process.returncode == 0, err
        results[debug] = json.loads(out.split("RESULT ")[1].splitlines()[0])
    return results


def test_docs_exist_only_in_debug(fresh_apps):
    assert fresh_apps["false"]["docs"] == [404, 404, 404]
    assert fresh_apps["true"]["docs"] == [200, 404, 200]


def test_cors(fresh_apps):
    result = fresh_apps["false"]
    assert result["ok"] == [200, "7200"]
    assert result["method"] == result["header"] == 400
    assert result["status"] == [200, 304, 413]
    assert result["origins"] == ["https://web"] * 3
    assert result["expose"] == "Retry-After"
    assert "Origin" in result["vary"] and "Accept-Encoding" in result["vary"]
    assert result["evil"] is None


@pytest.fixture
def production(monkeypatch):
    monkeypatch.setattr(settings, "debug", False)
    monkeypatch.setattr(settings, "session_secret", "x" * 48)
    monkeypatch.setattr(settings, "cors_origins", ["https://web"])


def _start():
    return main.app.router.lifespan_context(main.app)


async def test_starts_and_warns_about_the_replaced_setting(production, monkeypatch, caplog):
    monkeypatch.setattr(settings, "trust_forwarded_for", "true")
    async with _start():
        pass
    assert "OC_TRUST_FORWARDED_FOR is ignored" in caplog.text


@pytest.mark.parametrize("name, value", [
    ("session_secret", "change-me-to-a-long-random-string"),
    ("session_secret", "CHANGE-ME-dev-only-secret"),
    ("cors_origins", ["*"]),
])
async def test_refuses_to_start_with_unsafe_settings(production, monkeypatch, name, value):
    monkeypatch.setattr(settings, name, value)
    with pytest.raises(RuntimeError, match="Unsafe production config"):
        async with _start():
            pass


async def test_lifespan_closes_everything(ucam, monkeypatch, site):
    monkeypatch.setattr(settings, "debug", True)
    from app.auth import session_store
    from app.ucam.login import login

    public = ucam_http._public_client
    async with main.lifespan(main.app):
        live = await login("x", "y")
        await session_store.create_session(live)
    assert live.client.is_closed
    assert public.is_closed
