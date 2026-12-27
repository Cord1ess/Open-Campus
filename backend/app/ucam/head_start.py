"""Reads the dashboard's data as soon as a student has logged in, instead of waiting
for the app to receive the login, draw its first screen and ask.

Each answer is handed out once, to the first request for it, and is dropped if none
comes within seconds; every later request is live. The reads go out one after another,
so anything the student opens meanwhile waits for one of them at most.
"""
from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable

from app.ucam.endpoints import attendance, home, notices, results
from app.ucam.session import UcamSession

_KEEP_SECONDS = 30

# In the order in which the dashboard shows them.
_READS: dict[str, Callable[[UcamSession], Awaitable]] = {
    "results": results.fetch_results,
    "attendance": attendance.fetch_attendance,
    "notices": notices.fetch_notices,
    "photo": home.fetch_photo,
}


def start(session: UcamSession) -> None:
    turn = asyncio.Lock()

    async def read(fetch: Callable[[UcamSession], Awaitable]):
        async with turn:
            return await fetch(session)

    for name, fetch in _READS.items():
        task = session.early[name] = asyncio.create_task(read(fetch))
        task.add_done_callback(_note_failure)
    session.early_end = asyncio.get_running_loop().call_later(
        _KEEP_SECONDS, session.drop_early)


def _note_failure(task: asyncio.Task) -> None:
    """Look at the outcome, so that asyncio doesn't log a failure nobody asked about."""
    if not task.cancelled():
        task.exception()


async def fetch(session: UcamSession, name: str):
    """What `name` stands for in _READS: from the head start if it has it, else live."""
    if task := session.early.pop(name, None):
        return await task
    return await _READS[name](session)
