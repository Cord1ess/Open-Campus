"""Brute-force protection for /auth/login.

Only rejected credentials count, in two windows: a strict one per student ID, and a
loose one per client address. The address window has to be loose because many
students can share one address (a campus network, or our own proxy while
OC_TRUSTED_PROXY_HOPS is unset), and one person's typos must not lock out the rest.
"""
from __future__ import annotations

import asyncio
import hashlib
import hmac
from contextlib import asynccontextmanager

from fastapi import HTTPException, status

from app.auth.rate_limit import SlidingWindowLimiter, too_many_requests
from app.config import settings
from app.ucam.session import UcamLoginError

account_limiter = SlidingWindowLimiter(max_events=5, window_seconds=300)
address_limiter = SlidingWindowLimiter(max_events=100, window_seconds=300)

# Logins in progress against UCAM at any time, across all users.
MAX_CONCURRENT_LOGINS = 8
_MAX_WAIT_SECONDS = 30
_slots = asyncio.Semaphore(MAX_CONCURRENT_LOGINS)


def _account_key(student_id: str) -> str:
    """An opaque key, so the limiter never holds student IDs."""
    normalised = student_id.strip().casefold().encode()
    return hmac.new(settings.session_secret.encode(), normalised, hashlib.sha256).hexdigest()


@asynccontextmanager
async def login_attempt(student_id: str, address: str):
    """Wrap one upstream login. Raises 429 when either window is full.

    The attempt is counted up front, so parallel guesses can't slip through before
    the first one fails, and taken back unless UCAM rejects the credentials."""
    account = _account_key(student_id)
    if not account_limiter.check(account):
        raise too_many_requests(
            account_limiter, account,
            "Too many failed attempts for this ID. Please wait a few minutes and try again.")
    if not address_limiter.check(address):
        account_limiter.forget(account)
        raise too_many_requests(
            address_limiter, address,
            "Too many login attempts. Please wait a few minutes and try again.")
    rejected = False
    try:
        async with _slot():
            yield
    except UcamLoginError:
        rejected = True
        raise
    finally:
        if not rejected:
            account_limiter.forget(account)
            address_limiter.forget(address)


@asynccontextmanager
async def _slot():
    try:
        await asyncio.wait_for(_slots.acquire(), _MAX_WAIT_SECONDS)
    except TimeoutError:
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Many students are logging in right now. Please try again in a moment.",
        )
    try:
        yield
    finally:
        _slots.release()
