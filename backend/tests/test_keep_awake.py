"""The server calls itself so that Render doesn't put it to sleep."""
from __future__ import annotations

import asyncio

import httpx
import pytest

from app import main
from app.config import Settings, settings
from app.core import keep_awake


async def test_it_calls_its_public_address_and_sooner_after_a_failure(monkeypatch):
    pauses, calls = [], []

    async def sleep(seconds):
        pauses.append(seconds)
        if len(pauses) == 5:
            raise asyncio.CancelledError

    def answer(request: httpx.Request) -> httpx.Response:
        calls.append(str(request.url))
        if len(calls) == 2:
            raise httpx.ConnectError("down")
        return httpx.Response(429 if len(calls) == 3 else 200)

    monkeypatch.setattr(keep_awake.asyncio, "sleep", sleep)
    with pytest.raises(asyncio.CancelledError):
        await keep_awake.run("https://api.example/", httpx.MockTransport(answer))
    assert calls == ["https://api.example/health"] * 4
    assert pauses == [600, 600, 60, 60, 600]
    assert max(pauses) + 2 * 60 + 60 < 15 * 60, "in time even if two calls fail"


@pytest.mark.parametrize("url,on,expected", [
    ("https://api.example", True, ["https://api.example"]),
    ("https://api.example", False, []),
    (None, True, []),
])
async def test_only_on_render_and_unless_turned_off(monkeypatch, url, on, expected):
    started = []

    async def run(address):
        started.append(address)
        await asyncio.Event().wait()

    monkeypatch.setattr(keep_awake, "run", run)
    monkeypatch.setattr(settings, "debug", True)
    monkeypatch.setattr(settings, "render_external_url", url)
    monkeypatch.setattr(settings, "keep_awake", on)
    async with main.lifespan(main.app):
        await asyncio.sleep(0)
    assert started == expected


def test_the_address_comes_from_render(monkeypatch):
    monkeypatch.setenv("RENDER_EXTERNAL_URL", "https://api.example")
    assert Settings().render_external_url == "https://api.example"
