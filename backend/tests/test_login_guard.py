"""Brute-force protection: strict per student ID, loose per address."""
from __future__ import annotations

import asyncio
import gc
from types import SimpleNamespace

import httpx
import pytest
from starlette.datastructures import Headers

from app.auth import login_guard, rate_limit
from app.config import settings

from app.api.auth import LoginRequest

from .fake_ucam import LOGIN


async def _login(anon, student_id="0112330000", password="y"):
    return await anon.post(
        "/auth/login", json={"student_id": student_id, "password": password})


async def test_repeated_failures_lock_one_id_only(ucam, anon):
    for _ in range(5):
        assert (await _login(anon, password="wrong")).status_code == 401
    ucam.reset_log()
    # However the ID is typed, and even with the right password.
    for same_id in ("0112330000", " 0112330000 "):
        r = await _login(anon, same_id)
        assert r.status_code == 429
        assert 0 < int(r.headers["retry-after"]) <= 301
    assert ucam.calls == 0
    ucam.roll = "0112330001"
    assert (await _login(anon, "0112330001")).status_code == 200


async def test_success_and_outages_do_not_count(ucam, anon):
    for _ in range(10):
        assert (await _login(anon)).status_code == 200
    ucam.failing.add(LOGIN)
    for _ in range(10):
        assert (await _login(anon)).status_code == 502
    assert not any(login_guard.account_limiter._hits.values())
    assert not any(login_guard.address_limiter._hits.values())


@pytest.mark.parametrize("spelling", [
    "\uff10112330000", "0112330\u200b000", "0112330000\x00", "01123 30000", "  "])
async def test_other_spellings_of_an_id_never_reach_ucam(ucam, anon, spelling):
    ucam.reset_log()
    assert (await _login(anon, spelling)).status_code == 401
    assert ucam.calls == 0


async def test_parallel_guesses_cannot_outrun_the_limit(ucam, anon, monkeypatch):
    monkeypatch.setattr(login_guard, "_slots", asyncio.Semaphore(8))
    ucam.latency = 0.01
    codes = [r.status_code for r in await asyncio.gather(
        *(_login(anon, password="wrong") for _ in range(30)))]
    assert codes.count(401) == 5
    assert codes.count(429) == 25


async def test_nobody_can_lock_out_everyone_behind_an_unknown_proxy(ucam, anon):
    for i in range(110):
        assert (await _login(anon, f"id{i}", "wrong")).status_code == 401
    assert (await _login(anon)).status_code == 200


async def test_a_rush_of_valid_logins_from_one_address_is_served(ucam, anon, monkeypatch):
    monkeypatch.setattr(settings, "trusted_proxy_hops", 1)
    monkeypatch.setattr(login_guard, "_slots", asyncio.Semaphore(8))
    ucam.latency = 0.01
    results = await asyncio.gather(*(_login(anon, f"id{i}") for i in range(30)))
    assert {r.status_code for r in results} == {200}


@pytest.mark.parametrize("hops, served", [(1, 60), (0, 100)])
async def test_only_so_many_logins_can_wait(ucam, anon, monkeypatch, hops, served):
    monkeypatch.setattr(settings, "trusted_proxy_hops", hops)
    monkeypatch.setattr(login_guard, "_slots", asyncio.Semaphore(8))
    ucam.latency = 0.01
    codes = [r.status_code for r in await asyncio.gather(
        *(_login(anon, f"id{i}") for i in range(130)))]
    assert codes.count(200) == served
    assert codes.count(503) == 130 - served
    assert not login_guard._logins
    assert (await _login(anon)).status_code == 200


async def test_a_rejected_password_is_not_left_in_memory(ucam, anon):
    await _login(anon)
    gc.collect()
    gc.disable()  # which would clean up sooner or later
    try:
        assert (await _login(anon, password="wrong")).status_code == 401
        ucam.last_request = None
        left = [o for o in gc.get_objects() if isinstance(o, LoginRequest)
                or isinstance(o, httpx.Request) and o.url.host != "api"
                and b"wrong" in o.content]
    finally:
        gc.enable()
    assert left == []


async def test_queued_guesses_barely_overrun_the_address_limit(ucam, anon, monkeypatch):
    monkeypatch.setattr(settings, "trusted_proxy_hops", 1)
    monkeypatch.setattr(login_guard, "_slots", asyncio.Semaphore(8))
    monkeypatch.setattr(login_guard, "_MAX_LOGINS", 1000)
    monkeypatch.setattr(login_guard, "_MAX_LOGINS_PER_ADDRESS", 1000)
    codes = [r.status_code for r in await asyncio.gather(
        *(_login(anon, f"id{i}", "wrong") for i in range(150)))]
    assert 100 <= codes.count(401) <= 107
    assert codes.count(401) + codes.count(429) == 150


async def test_many_ids_from_one_address_are_limited_in_the_end(ucam, anon, monkeypatch):
    monkeypatch.setattr(settings, "trusted_proxy_hops", 1)
    codes = [(await _login(anon, f"id{i}", "wrong")).status_code for i in range(101)]
    assert codes == [401] * 100 + [429]
    # Being refused by address leaves that ID's own allowance untouched.
    key = login_guard._account_key("id100")
    assert not login_guard.account_limiter._hits[key]


async def test_student_ids_are_not_kept(ucam, anon):
    await _login(anon, "0112330000", "wrong")
    assert "0112330000" not in repr(login_guard.account_limiter._hits)


async def test_concurrent_upstream_logins_are_capped(ucam, anon, monkeypatch):
    monkeypatch.setattr(login_guard, "_slots", asyncio.Semaphore(2))
    ucam.latency = 0.01
    active = peak = 0
    real = ucam._login

    def tracking(request):
        nonlocal active, peak
        active += 1 if request.method == "GET" else -1
        peak = max(peak, active)
        return real(request)

    monkeypatch.setattr(ucam, "_login", tracking)
    results = await asyncio.gather(*(_login(anon, f"id{i}") for i in range(8)))
    assert {r.status_code for r in results} == {200}
    assert peak == 2


async def test_waiting_too_long_for_a_slot_is_503(ucam, anon, monkeypatch):
    monkeypatch.setattr(login_guard, "_slots", asyncio.Semaphore(0))
    monkeypatch.setattr(login_guard, "_MAX_WAIT_SECONDS", 0.01)
    assert (await _login(anon)).status_code == 503
    assert not any(login_guard.account_limiter._hits.values())


# --- the client address -----------------------------------------------------

def _request(*xff: str):
    headers = Headers(raw=[(b"x-forwarded-for", v.encode()) for v in xff])
    return SimpleNamespace(headers=headers, client=SimpleNamespace(host="10.0.0.1"))


@pytest.mark.parametrize("hops, xff, expected", [
    (0, ["203.0.113.9"], "10.0.0.1"),
    (1, ["203.0.113.9"], "203.0.113.9"),
    (1, ["6.6.6.6, 203.0.113.9"], "203.0.113.9"),
    (2, ["6.6.6.6, 203.0.113.9, 172.16.0.1"], "203.0.113.9"),
    (2, ["6.6.6.6, 203.0.113.9", "172.16.0.1"], "203.0.113.9"),  # repeated header
    (2, ["203.0.113.9"], "10.0.0.1"),  # didn't pass through the proxies
    (1, [], "10.0.0.1"),
    (1, [" , "], "10.0.0.1"),
])
def test_client_ip_counts_hops_from_the_right(monkeypatch, hops, xff, expected):
    monkeypatch.setattr(settings, "trusted_proxy_hops", hops)
    assert rate_limit.client_ip(_request(*xff)) == expected


def test_entry_count_is_logged_once_without_addresses(monkeypatch, caplog):
    monkeypatch.setattr(rate_limit, "_xff_logged", False)
    with caplog.at_level("INFO", logger="open_campus.rate_limit"):
        for _ in range(3):
            rate_limit.client_ip(_request("203.0.113.9, 172.16.0.1"))
    assert len(caplog.records) == 1
    assert "2 entries" in caplog.text
    assert "203.0.113.9" not in caplog.text
