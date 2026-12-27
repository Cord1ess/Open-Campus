"""How a UCAM response is classified: only positive evidence of a dead session is
an expiry (-> 409); everything else unusable is transient (-> 502). Calling a
hiccup an expiry would show active users a false re-login prompt."""
from __future__ import annotations

import asyncio
import gzip
import time
import tracemalloc

import httpx
import pytest

from app.config import settings
from app.ucam.page_methods import call_page_method
from app.ucam import http, session as ucam_session
from app.ucam.session import (
    UcamError,
    UcamSession,
    UcamSessionExpired,
    ucam_request,
)

URL = "/Bill/x.aspx?mmi=c0ffee"


def _session(handler) -> UcamSession:
    client = httpx.AsyncClient(
        base_url=settings.ucam_base_url, follow_redirects=True,
        transport=httpx.MockTransport(handler),
    )
    return UcamSession(client=client, roll="0112330000",
                       landing_url="https://ucam.uiu.ac.bd/Security/StudentHome.aspx")


def _answering(status=200, **kwargs) -> UcamSession:
    return _session(lambda request: httpx.Response(status, **kwargs))


@pytest.fixture(autouse=True)
def _no_pacing(monkeypatch):
    monkeypatch.setattr(settings, "per_user_min_interval_seconds", 0.0)


async def test_good_page_is_returned():
    resp = await ucam_request(_answering(text="<table/>"), "GET", URL)
    assert resp.text == "<table/>"


@pytest.mark.parametrize("answer", [
    {"text": '<form name="frmLogIn">...</form>'},
    {"text": '<input name="logMain$UserName">'},
    {"status": 401},
    {"status": 403},
])
async def test_expiry(answer):
    with pytest.raises(UcamSessionExpired):
        await ucam_request(_answering(**answer), "GET", URL)


async def test_redirect_to_login_is_expiry():
    def handler(request):
        if request.url.path.endswith("Login.aspx"):
            return httpx.Response(200, text="ok")
        return httpx.Response(302, headers={"location": "/Security/Login.aspx"})

    with pytest.raises(UcamSessionExpired):
        await ucam_request(_session(handler), "GET", URL)


@pytest.mark.parametrize("status", [400, 404, 429, 500, 503])
async def test_error_status_is_transient(status):
    with pytest.raises(UcamError) as e:
        await ucam_request(_answering(status=status), "GET", URL)
    assert not isinstance(e.value, UcamSessionExpired)


async def test_transport_failure_is_transient_and_hides_the_nav_token():
    def handler(request):
        raise httpx.ConnectError("no route", request=request)

    with pytest.raises(UcamError) as e:
        await ucam_request(_session(handler), "GET", URL)
    assert not isinstance(e.value, UcamSessionExpired)
    assert "c0ffee" not in str(e.value)


@pytest.mark.parametrize("hang_ups, answered", [(1, True), (2, False)])
async def test_a_closed_connection_is_tried_once_more(hang_ups, answered):
    left = [httpx.RemoteProtocolError("closed")] * hang_ups

    def handler(request):
        if left:
            raise left.pop()
        return httpx.Response(200)

    outcome = (await asyncio.gather(
        ucam_request(_session(handler), "GET", URL), return_exceptions=True))[0]
    assert isinstance(outcome, httpx.Response if answered else UcamError)


async def test_page_method_unwraps_the_envelope():
    session = _answering(json={"d": [{"x": 1}]})
    assert await call_page_method(session, "GetX", {}) == [{"x": 1}]


@pytest.mark.parametrize("answer", [
    {"text": "maintenance", "headers": {"content-type": "text/html"}},
    {"text": "{oops", "headers": {"content-type": "application/json"}},
])
async def test_page_method_without_json_is_transient(answer):
    with pytest.raises(UcamError) as e:
        await call_page_method(_answering(**answer), "GetX", {})
    assert not isinstance(e.value, UcamSessionExpired)


async def test_requests_are_serialized_and_spaced(monkeypatch):
    monkeypatch.setattr(settings, "per_user_min_interval_seconds", 0.05)
    starts: list[float] = []

    def handler(request):
        starts.append(time.perf_counter())
        return httpx.Response(200)

    session = _session(handler)
    await asyncio.gather(*(ucam_request(session, "GET", URL) for _ in range(5)))
    gaps = [b - a for a, b in zip(starts, starts[1:])]
    assert len(gaps) == 4
    assert min(gaps) >= 0.045  # timer resolution


async def test_closing_the_session_drops_queued_requests(monkeypatch):
    monkeypatch.setattr(settings, "per_user_min_interval_seconds", 0.05)
    sent: list[str] = []

    def handler(request):
        sent.append(request.url.path)
        return httpx.Response(200)

    session = _session(handler)
    queued = [asyncio.create_task(ucam_request(session, "GET", URL)) for _ in range(5)]
    await asyncio.sleep(0.02)
    await session.aclose()
    outcomes = await asyncio.gather(*queued, return_exceptions=True)
    assert len(sent) == 1
    assert all(isinstance(o, UcamSessionExpired) for o in outcomes[1:])


async def test_closing_the_session_during_a_request_is_an_expiry():
    arrived = asyncio.Event()

    async def handler(request):
        arrived.set()
        await asyncio.sleep(0.01)
        raise httpx.ReadError("closed", request=request)

    session = _session(handler)
    running = asyncio.create_task(ucam_request(session, "GET", URL))
    queued = asyncio.create_task(ucam_request(session, "GET", URL))
    await arrived.wait()
    await session.aclose()
    for task in (running, queued):
        with pytest.raises(UcamSessionExpired):
            await task


async def test_a_request_does_not_wait_for_its_turn_forever(monkeypatch):
    monkeypatch.setattr(ucam_session, "_MAX_WAIT_SECONDS", 0.02)
    go = asyncio.Event()

    async def handler(request):
        await go.wait()
        return httpx.Response(200, text="ok")

    session = _session(handler)
    slow = asyncio.create_task(ucam_request(session, "GET", URL))
    await asyncio.sleep(0)
    with pytest.raises(UcamError):
        await ucam_request(session, "GET", URL)
    go.set()
    assert (await slow).text == "ok"
    assert (await ucam_request(session, "GET", URL)).text == "ok"
    assert session._queued == 0


async def test_a_session_cannot_pile_up_requests():
    async def handler(request):
        await asyncio.sleep(0.001)
        return httpx.Response(200, text="ok")

    session = _session(handler)
    results = await asyncio.gather(
        *(ucam_request(session, "GET", URL) for _ in range(40)), return_exceptions=True)
    assert sum(isinstance(r, httpx.Response) for r in results) == 30
    assert sum(isinstance(r, UcamError) for r in results) == 10
    assert (await ucam_request(session, "GET", URL)).text == "ok"


async def test_a_label_replaces_the_path_in_errors():
    with pytest.raises(UcamError) as e:
        await ucam_request(_answering(status=500), "GET", "/Photo/me.jpg", label="photo")
    assert "GET photo" in str(e.value)
    assert "me.jpg" not in str(e.value)


async def test_an_answer_compressed_twice_is_refused():
    body = gzip.compress(gzip.compress(b"x" * 50_000_000))

    async def handler(request):
        return httpx.Response(
            200, headers={"content-encoding": "gzip, gzip"}, stream=httpx.ByteStream(body))

    tracemalloc.start()
    with pytest.raises(UcamError):
        await ucam_request(_session(handler), "GET", URL)
    peak = tracemalloc.get_traced_memory()[1]
    tracemalloc.stop()
    assert peak < 5_000_000


async def test_an_answer_that_trickles_in_is_given_up(monkeypatch):
    class Trickle(httpx.AsyncByteStream):
        async def __aiter__(self):
            while True:
                await asyncio.sleep(0.01)
                yield b"x"

    async def handler(request):
        return httpx.Response(200, stream=Trickle())

    monkeypatch.setattr(http, "MAX_SECONDS", 0.1)
    with pytest.raises(UcamError):
        await asyncio.wait_for(ucam_request(_session(handler), "GET", URL), 3)
