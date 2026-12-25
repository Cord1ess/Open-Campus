"""The public-data cache: single-flight, stale-while-revalidate, failure back-off."""
from __future__ import annotations

import asyncio

import pytest

from app.core import ttl_cache
from app.core.ttl_cache import FetchFailed, TtlCache


class _Source:
    def __init__(self):
        self.calls = 0
        self.fail = False

    async def __call__(self):
        self.calls += 1
        await asyncio.sleep(0)
        if self.fail:
            raise ValueError("down")
        return self.calls


@pytest.fixture
def clock(monkeypatch):
    now = {"t": 1000.0}

    class _Time:
        monotonic = staticmethod(lambda: now["t"])

    monkeypatch.setattr(ttl_cache, "time", _Time)
    return now


@pytest.fixture
def source():
    return _Source()


async def _settle():
    for _ in range(5):
        await asyncio.sleep(0)


async def test_fresh_value_is_reused(clock, source):
    cache = TtlCache(100)
    assert [await cache.get("k", source) for _ in range(3)] == [1, 1, 1]


async def test_concurrent_misses_share_one_fetch(clock, source):
    cache = TtlCache(100)
    assert await asyncio.gather(*(cache.get("k", source) for _ in range(10))) == [1] * 10
    assert source.calls == 1


async def test_failure_is_shared_and_backed_off(clock, source):
    cache = TtlCache(100, retry_after_seconds=30)
    source.fail = True
    outcomes = await asyncio.gather(
        *(cache.get("k", source) for _ in range(10)), return_exceptions=True)
    assert all(isinstance(o, FetchFailed) for o in outcomes)
    with pytest.raises(FetchFailed):
        await cache.get("k", source)
    assert source.calls == 1

    source.fail = False
    clock["t"] += 31
    assert await cache.get("k", source) == 2


async def test_expired_value_is_served_while_refreshing(clock, source):
    cache = TtlCache(100)
    await cache.get("k", source)
    clock["t"] += 150
    assert await cache.get("k", source) == 1
    await _settle()
    assert await cache.get("k", source) == 2


async def test_very_old_value_waits_for_the_refresh(clock, source):
    cache = TtlCache(100)
    await cache.get("k", source)
    clock["t"] += 250
    assert await cache.get("k", source) == 2


async def test_old_value_survives_an_outage(clock, source):
    cache = TtlCache(100)
    await cache.get("k", source)
    source.fail = True
    clock["t"] += 10_000
    assert await cache.get("k", source) == 1


async def test_keys_do_not_block_each_other(source):
    cache = TtlCache(100)
    slow = asyncio.create_task(cache.get("slow", lambda: asyncio.sleep(60)))
    await asyncio.sleep(0)
    assert await asyncio.wait_for(cache.get("fast", source), 1) == 1
    slow.cancel()


async def test_a_departing_caller_does_not_cancel_the_fetch(source):
    cache = TtlCache(100)
    first = asyncio.create_task(cache.get("k", source))
    second = asyncio.create_task(cache.get("k", source))
    await asyncio.sleep(0)
    first.cancel()
    assert await second == 1


async def test_size_is_bounded(source):
    cache = TtlCache(100, max_entries=3)
    for key in range(10):
        await cache.get(key, source)
    assert len(cache._entries) == 3
