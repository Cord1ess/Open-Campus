"""In-memory sliding-window rate limiting. Process-local, matching the
single-process design: a multi-instance deployment would move it to Redis, as it
would session_store.
"""
from __future__ import annotations

import logging
import time
from collections import deque
from collections.abc import Awaitable, Callable

from fastapi import HTTPException, Request, status

from app.config import settings

log = logging.getLogger("open_campus.rate_limit")


class SlidingWindowLimiter:
    def __init__(self, max_events: int, window_seconds: float) -> None:
        self._max = max_events
        self._window = window_seconds
        self._hits: dict[str, deque[float]] = {}
        # Stale buckets are swept every N checks, so one-off keys don't pile up.
        self._checks_since_sweep = 0
        self._sweep_every = 256

    def check(self, key: str) -> bool:
        """Record an event for [key]. Returns True if allowed; False (recording
        nothing) if the key already has max_events within the window."""
        now = time.monotonic()
        self._checks_since_sweep += 1
        if self._checks_since_sweep >= self._sweep_every:
            self._sweep(now)
            self._checks_since_sweep = 0

        hits = self._hits.setdefault(key, deque())
        while hits and hits[0] < now - self._window:
            hits.popleft()
        if len(hits) >= self._max:
            return False
        hits.append(now)
        return True

    def is_full(self, key: str) -> bool:
        """Whether [key] has used up its window. Records nothing."""
        cutoff = time.monotonic() - self._window
        return sum(hit >= cutoff for hit in self._hits.get(key, ())) >= self._max

    def forget(self, key: str) -> None:
        """Take back the latest event for [key]."""
        hits = self._hits.get(key)
        if hits:
            hits.pop()

    def _sweep(self, now: float) -> None:
        cutoff = now - self._window
        for key in [k for k, q in self._hits.items() if not q or q[-1] < cutoff]:
            del self._hits[key]

    def retry_after(self, key: str) -> int:
        """Seconds until the oldest in-window event for [key] expires."""
        hits = self._hits.get(key)
        if not hits:
            return 0
        return max(0, int(self._window - (time.monotonic() - hits[0])) + 1)


def public_data_limiter() -> SlidingWindowLimiter:
    """Per address, for routes answered from memory: far above what one visitor
    needs. While OC_TRUSTED_PROXY_HOPS is unset all visitors may look like a single
    address, so the allowance has to do for everyone."""
    per_minute = 60 if settings.trusted_proxy_hops else 1200
    return SlidingWindowLimiter(max_events=per_minute, window_seconds=60)


_xff_logged = False


def client_ip(request: Request) -> str:
    """The client address used as the per-IP rate-limit key.

    Each proxy APPENDS the address it saw to X-Forwarded-For, so with N trusted
    proxies in front of us the client is the Nth entry from the right; anything
    further left was supplied by the client itself and proves nothing. With no
    trusted proxies, or fewer entries than expected, it is the direct peer.
    """
    global _xff_logged
    entries = [
        e.strip()
        for e in ",".join(request.headers.getlist("x-forwarded-for")).split(",")
        if e.strip()
    ]
    if not _xff_logged:
        # Lets the operator find OC_TRUSTED_PROXY_HOPS (see README.md).
        _xff_logged = True
        log.info("first rate-limited request: X-Forwarded-For has %d entries, "
                 "OC_TRUSTED_PROXY_HOPS is %d", len(entries), settings.trusted_proxy_hops)
    hops = settings.trusted_proxy_hops
    if 0 < hops <= len(entries):
        return entries[-hops]
    return request.client.host if request.client else "unknown"


def too_many_requests(limiter: SlidingWindowLimiter, key: str, detail: str) -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_429_TOO_MANY_REQUESTS,
        detail=detail,
        headers={"Retry-After": str(limiter.retry_after(key))},
    )


def rate_limited(limiter: SlidingWindowLimiter) -> Callable[[Request], Awaitable[None]]:
    """A route dependency answering 429 once the client IP exceeds `limiter`."""

    async def enforce(request: Request) -> None:
        ip = client_ip(request)
        if not limiter.check(ip):
            raise too_many_requests(limiter, ip, "Too many requests. Please slow down.")

    return enforce
