"""
Maps Open Campus tokens <-> live UCAM sessions.

The app never sees UCAM cookies. Flow:
  - login() -> we hold the UcamSession (httpx client + cookie jar) under a random
    session id, and hand the app a signed JWT whose subject is that id.
  - each app request -> verify JWT -> look up the live UcamSession -> fetch live.

Sessions are evicted when their TTL passes (their httpx client is closed, freeing
sockets + the in-memory UCAM cookies) — lazily on access and via a periodic sweep
started at app startup. This bounds memory and avoids leaking authenticated UCAM
sessions for users who never explicitly log out.

In-memory store: single-process only. A multi-worker deployment would keep cookie
*values* in Redis and rebuild the httpx client per worker (the live client object
can't be shared across processes).
"""
from __future__ import annotations

import asyncio
import logging
import secrets
import time
from dataclasses import dataclass

import jwt

from app.config import settings
from app.ucam.session import UcamSession

log = logging.getLogger("open_campus.session")

_ALGORITHM = "HS256"


@dataclass
class _Entry:
    session: UcamSession
    expires_at: float  # monotonic seconds


# session_id -> entry
_sessions: dict[str, _Entry] = {}


def _ttl_seconds() -> float:
    return settings.session_ttl_minutes * 60


async def create_session(ucam_session: UcamSession) -> str:
    """Store the UCAM session; return a signed Open Campus JWT for the app."""
    session_id = secrets.token_urlsafe(24)
    expires_at = time.monotonic() + _ttl_seconds()
    evicted = _make_room(ucam_session.roll)
    _sessions[session_id] = _Entry(ucam_session, expires_at)
    await _close(evicted)

    # JWT exp uses wall-clock; the store uses monotonic — both ~= ttl from now.
    now = int(time.time())
    payload = {
        "sub": session_id,
        "roll": ucam_session.roll,  # convenience only; not security-bearing
        "exp": now + int(_ttl_seconds()),
        "iat": now,
    }
    return jwt.encode(payload, settings.session_secret, algorithm=_ALGORITHM)


def _make_room(roll: str) -> list[_Entry]:
    """Drop the oldest sessions (dict order) so one more fits both limits."""
    own = [sid for sid, e in _sessions.items() if e.session.roll == roll]
    excess = own[: max(0, len(own) - settings.max_sessions_per_student + 1)]
    evicted = [_sessions.pop(sid) for sid in excess]
    while len(_sessions) >= settings.max_sessions:
        evicted.append(_sessions.pop(next(iter(_sessions))))
    return evicted


def _decode(token: str, *, verify_exp: bool = True) -> dict | None:
    try:
        return jwt.decode(
            token, settings.session_secret, algorithms=[_ALGORITHM],
            options={"verify_exp": verify_exp, "require": ["exp", "sub"]},
        )
    except jwt.PyJWTError:
        return None


def resolve(token: str) -> UcamSession | None:
    """Verify a token and return the live UCAM session, or None if invalid/expired.

    Note: a past-TTL entry is treated as absent here (returns None). Its actual
    eviction + client close happens in the async sweep / on logout, because we
    can't await aclose() from this sync path.
    """
    payload = _decode(token)
    if not payload:
        return None
    entry = _sessions.get(payload.get("sub", ""))
    if entry is None:
        return None
    if entry.expires_at <= time.monotonic():
        return None  # expired; sweeper will close + remove it
    return entry.session


async def destroy(token: str) -> None:
    """Log out: drop the UCAM session and close its client."""
    payload = _decode(token, verify_exp=False)  # allow logout of an expired token
    if not payload:
        return
    entry = _sessions.pop(payload.get("sub", ""), None)
    if entry is not None:
        await _close([entry])


async def _close(entries: list[_Entry]) -> None:
    """Close the sessions' clients; one that fails must not leave the rest open."""
    outcomes = await asyncio.gather(
        *(e.session.aclose() for e in entries), return_exceptions=True)
    for outcome in outcomes:
        if isinstance(outcome, Exception):
            log.warning("closing a session failed: %r", outcome)


async def sweep_expired() -> int:
    """Evict and close all past-TTL sessions. Returns count evicted."""
    now = time.monotonic()
    expired = [sid for sid, e in _sessions.items() if e.expires_at <= now]
    await _close([_sessions.pop(sid) for sid in expired])
    return len(expired)


async def close_all() -> None:
    """Close every session (app shutdown)."""
    entries = list(_sessions.values())
    _sessions.clear()
    await _close(entries)


async def run_sweeper(interval_seconds: float = 300.0) -> None:
    """Background loop: periodically evict expired sessions. Started at startup."""
    while True:
        await asyncio.sleep(interval_seconds)
        try:
            await sweep_expired()
        except Exception:  # never let the sweeper die silently-and-permanently
            log.exception("sweep failed")
