"""Route-level tests for the public routes: calendar, notice board, CORS, gzip."""
from __future__ import annotations

import httpx
import pytest

from app import main
from app.api import calendar, catalog
from app.auth.deps import current_session
from app.config import settings
from app.ucam import http as ucam_http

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
    assert (await anon.get("/calendar/notices/uiu?page=-3")).json()["page"] == 1
    assert site.log == ["/notice/page/2/", "/notice/"]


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


async def test_public_routes_are_rate_limited(anon):
    for _ in range(60):
        await anon.get("/calendar/academic")
    r = await anon.get("/calendar/notices/uiu")
    assert r.status_code == 429
    assert "retry-after" in r.headers


async def test_large_json_is_compressed_but_auth_is_not(monkeypatch, anon):
    monkeypatch.setitem(
        main.app.dependency_overrides, current_session,
        lambda: type("S", (), {"roll": "9" * 5000})())
    assert "content-encoding" not in (await anon.get("/auth/me")).headers
    openapi = await anon.get("/openapi.json")
    assert openapi.headers["content-encoding"] == "gzip"


async def test_cors_headers_on_the_catalog(monkeypatch):
    # The middleware is only installed when origins are configured at import time.
    from fastapi.middleware.cors import CORSMiddleware

    app = CORSMiddleware(main.app, allow_origins=["https://web"], allow_methods=["*"],
                         allow_headers=["*"], max_age=7200)
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://api") as web:
        origin = {"Origin": "https://web"}
        r = await web.get("/catalog/sections", headers=origin)
        assert r.headers["access-control-allow-origin"] == "https://web"
        assert {"origin", "accept-encoding"} <= {
            v.strip().lower() for v in r.headers["vary"].split(",")}
        r = await web.get(
            "/catalog/sections", headers={**origin, "If-None-Match": r.headers["etag"]})
        assert r.status_code == 304
        assert r.headers["access-control-allow-origin"] == "https://web"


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
