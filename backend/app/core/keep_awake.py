"""Keeps the server from falling asleep on Render's free plan.

Render stops a free service after 15 minutes without a request from outside. Waking
it takes about 20 seconds at best; at worst Render answers every request with a 429
for minutes, and the app can't get through. So the server calls its own public address
now and then, which counts as a request. One service running all month needs 744 of
the 750 free hours.
"""
from __future__ import annotations

import asyncio
import logging

import httpx

log = logging.getLogger("open_campus.keep_awake")

_EVERY_SECONDS = 10 * 60
_AGAIN_SECONDS = 60  # after a call that failed; there is time for a few


async def run(url: str, transport: httpx.AsyncBaseTransport | None = None) -> None:
    """Calls /health on [url] until cancelled."""
    pause = _EVERY_SECONDS
    while True:
        await asyncio.sleep(pause)
        try:
            async with httpx.AsyncClient(timeout=30, transport=transport) as client:
                (await client.get(f"{url.rstrip('/')}/health")).raise_for_status()
            pause = _EVERY_SECONDS
        except httpx.HTTPError as e:
            log.warning("couldn't reach the public address: %s", type(e).__name__)
            pause = _AGAIN_SECONDS
