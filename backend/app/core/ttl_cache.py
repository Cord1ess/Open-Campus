"""A small in-memory cache for public data that is slow to fetch.

- One fetch per key at a time, however many requests are waiting for it.
- An entry past its TTL is still served at once while a refresh runs in the
  background; only one older than twice the TTL makes the caller wait.
- After a failed fetch the old value is kept, and the source is left alone for a
  short while instead of being retried by every request.
"""
from __future__ import annotations

import asyncio
import logging
import time
from collections import OrderedDict
from collections.abc import Awaitable, Callable, Hashable
from dataclasses import dataclass
from typing import Generic, TypeVar, cast

log = logging.getLogger("open_campus.cache")

T = TypeVar("T")


class FetchFailed(Exception):
    """There is no cached value and the source couldn't be read."""


@dataclass
class _Entry(Generic[T]):
    value: T | None = None
    fetched_at: float | None = None  # None: never fetched successfully
    error: str | None = None  # not the exception: it holds on to the whole page
    failed_at: float = 0.0
    refresh: asyncio.Task[None] | None = None


class TtlCache(Generic[T]):
    def __init__(
        self, ttl_seconds: float, *, retry_after_seconds: float = 30, max_entries: int = 64
    ) -> None:
        self._ttl = ttl_seconds
        self._retry_after = retry_after_seconds
        self._max_entries = max_entries
        self._entries: OrderedDict[Hashable, _Entry[T]] = OrderedDict()

    async def get(self, key: Hashable, fetch: Callable[[], Awaitable[T]]) -> T:
        """The value for `key`, calling `fetch` if needed. Raises FetchFailed
        if there is no value at all."""
        entry = self._entries.setdefault(key, _Entry())
        self._entries.move_to_end(key)
        while len(self._entries) > self._max_entries:
            self._entries.popitem(last=False)

        now = time.monotonic()
        age = float("inf") if entry.fetched_at is None else now - entry.fetched_at
        if age >= self._ttl:
            backing_off = entry.error and now - entry.failed_at < self._retry_after
            if entry.refresh is None and not backing_off:
                entry.refresh = asyncio.create_task(self._refresh(key, entry, fetch))
            if entry.refresh is not None and age >= 2 * self._ttl:
                # Shielded: a caller that goes away must not cancel the others' fetch.
                await asyncio.shield(entry.refresh)
        if entry.fetched_at is None:
            raise FetchFailed(f"{key}: {entry.error}")
        return cast(T, entry.value)

    async def _refresh(
        self, key: Hashable, entry: _Entry[T], fetch: Callable[[], Awaitable[T]]
    ) -> None:
        try:
            entry.value = await fetch()
            entry.fetched_at = time.monotonic()
            entry.error = None
        except Exception as exc:
            entry.error = f"{type(exc).__name__}: {exc}"
            log.warning("fetch failed for %s: %s", key, entry.error)
            entry.failed_at = time.monotonic()
        finally:
            entry.refresh = None

    def clear(self) -> None:
        self._entries.clear()
