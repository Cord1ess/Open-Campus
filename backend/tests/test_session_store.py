"""Tests for the in-memory session store: token round-trip, TTL eviction, and
client cleanup. Uses a fake UcamSession (no real network)."""
from __future__ import annotations

import time

import jwt
import pytest

from app.auth import session_store


class _FakeUcamSession:
    def __init__(self, roll="0112330000"):
        self.roll = roll
        self.closed = False

    async def aclose(self):
        self.closed = True


@pytest.fixture(autouse=True)
def _clear_store():
    session_store._sessions.clear()
    yield
    session_store._sessions.clear()


@pytest.mark.asyncio
async def test_create_and_resolve():
    sess = _FakeUcamSession()
    token = await session_store.create_session(sess)
    assert session_store.resolve(token) is sess


@pytest.mark.asyncio
async def test_resolve_rejects_garbage_token():
    assert session_store.resolve("not-a-jwt") is None


@pytest.mark.asyncio
async def test_destroy_closes_client():
    sess = _FakeUcamSession()
    token = await session_store.create_session(sess)
    await session_store.destroy(token)
    assert sess.closed is True
    assert session_store.resolve(token) is None


@pytest.mark.asyncio
async def test_expired_entry_not_resolved_and_swept():
    sess = _FakeUcamSession()
    token = await session_store.create_session(sess)
    # Force expiry by rewriting the entry's deadline into the past.
    sid = next(iter(session_store._sessions))
    session_store._sessions[sid].expires_at = time.monotonic() - 1
    # resolve() treats it as absent...
    assert session_store.resolve(token) is None
    # ...and sweep_expired() closes + removes it.
    evicted = await session_store.sweep_expired()
    assert evicted == 1
    assert sess.closed is True
    assert sid not in session_store._sessions


@pytest.mark.asyncio
async def test_close_all_closes_every_session():
    s1, s2 = _FakeUcamSession("a"), _FakeUcamSession("b")
    await session_store.create_session(s1)
    await session_store.create_session(s2)
    await session_store.close_all()
    assert s1.closed and s2.closed
    assert not session_store._sessions


@pytest.mark.asyncio
async def test_close_all_survives_a_client_that_fails_to_close():
    class _Broken(_FakeUcamSession):
        async def aclose(self):
            raise RuntimeError("boom")

    for close in (session_store.close_all, session_store.sweep_expired):
        ok = _FakeUcamSession()
        await session_store.create_session(_Broken())
        await session_store.create_session(ok)
        for entry in session_store._sessions.values():
            entry.expires_at = 0
        await close()
        assert ok.closed
        assert not session_store._sessions


async def test_oldest_session_of_a_student_gives_way():
    other = _FakeUcamSession("other")
    await session_store.create_session(other)
    mine = [_FakeUcamSession("me") for _ in range(6)]
    tokens = [await session_store.create_session(s) for s in mine]
    assert [s.closed for s in mine] == [True, True, False, False, False, False]
    assert not other.closed
    assert session_store.resolve(tokens[0]) is None
    assert session_store.resolve(tokens[-1]) is mine[-1]


async def test_total_sessions_are_capped(monkeypatch):
    monkeypatch.setattr(session_store.settings, "max_sessions", 3)
    sessions = [_FakeUcamSession(str(i)) for i in range(5)]
    for s in sessions:
        await session_store.create_session(s)
    assert len(session_store._sessions) == 3
    assert [s.closed for s in sessions] == [True, True, False, False, False]


@pytest.mark.parametrize("missing", ["exp", "sub"])
async def test_tokens_must_carry_exp_and_sub(missing):
    session = _FakeUcamSession()
    await session_store.create_session(session)
    claims = {"sub": next(iter(session_store._sessions)), "exp": time.time() + 60}
    del claims[missing]
    token = jwt.encode(claims, session_store.settings.session_secret, algorithm="HS256")
    assert session_store.resolve(token) is None
    await session_store.destroy(token)
    assert not session.closed
