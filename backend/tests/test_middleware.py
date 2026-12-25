"""The request size limit, for bodies that declare their size and ones that don't."""
from __future__ import annotations

import pytest


async def _chunks(total: int):
    for _ in range(total // 1024):
        yield b"a" * 1024


async def test_declared_oversize_is_refused_without_reading(anon):
    r = await anon.post("/auth/login", content=b"a" * (16 * 1024 + 1))
    assert r.status_code == 413
    assert r.json() == {"detail": "Request body too large."}


async def test_streamed_oversize_is_refused(anon):
    r = await anon.post("/auth/login", content=_chunks(1024 * 1024))
    assert r.status_code == 413
    assert r.json() == {"detail": "Request body too large."}


async def test_stream_is_cut_off_at_the_limit(anon):
    sent = 0

    async def endless():
        nonlocal sent
        while sent < 10 * 1024 * 1024:
            sent += 1024
            yield b"a" * 1024

    from app.core.middleware import BodyLimitMiddleware
    from starlette.exceptions import HTTPException

    source = endless()

    async def receive():
        return {"type": "http.request", "body": await anext(source), "more_body": True}

    async def reads_everything(scope, receive, send):
        while (await receive())["more_body"]:
            pass

    app = BodyLimitMiddleware(reads_everything, max_bytes=16 * 1024)
    with pytest.raises(HTTPException):
        await app({"type": "http", "headers": []}, receive, None)
    assert sent == 17 * 1024


@pytest.mark.parametrize("path", ["/auth/logout", "/auth/login"])
async def test_size_is_checked_before_authentication(anon, path):
    r = await anon.post(path, content=b"a" * 20_000)
    assert r.status_code == 413
