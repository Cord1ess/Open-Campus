"""Brute-force protection for /auth/login.

Only rejected credentials count, in two windows: a strict one per student ID, and a
loose one per client address. The address window has to be loose because many
students can share one address (a campus network), and one person's typos must not
lock out the rest. It is off while OC_TRUSTED_PROXY_HOPS is unset: everyone may then
look like one address, and anybody could lock all students out with wrong logins.
"""
from __future__ import annotations

import asyncio
import hashlib
import hmac
import re
from collections import Counter
from contextlib import asynccontextmanager

from fastapi import HTTPException, status

from app.auth.rate_limit import SlidingWindowLimiter, too_many_requests
from app.config import settings
from app.ucam.session import UcamLoginError

account_limiter = SlidingWindowLimiter(max_events=5, window_seconds=300)
address_limiter = SlidingWindowLimiter(max_events=100, window_seconds=300)

# Logins in progress against UCAM at any time, across all users. Even if UCAM takes
# seconds to answer, that is about as many as this server's processor can serve.
MAX_CONCURRENT_LOGINS = 12
_MAX_WAIT_SECONDS = 30
_slots = asyncio.Semaphore(MAX_CONCURRENT_LOGINS)

# Those and the ones waiting for a slot. More could not be served in time and would only
# use up memory.
_MAX_LOGINS = 100
# So that one client can't take all the places. A whole campus can share one address.
_MAX_LOGINS_PER_ADDRESS = 60
_logins: Counter[str] = Counter()  # by address

_ID_RE = re.compile(r"[A-Za-z0-9._@-]{1,64}")


def clean_student_id(typed: str) -> str | None:
    """The ID as it is counted and sent to UCAM, or None if it can't be one. Look-alike
    spellings (full-width digits, invisible characters) are refused, since each would
    get its own allowance of guesses."""
    student_id = typed.strip()
    return student_id if _ID_RE.fullmatch(student_id) else None


def _account_key(student_id: str) -> str:
    """An opaque key, so the limiter never holds student IDs."""
    normalised = student_id.casefold().encode()
    return hmac.new(settings.session_secret.encode(), normalised, hashlib.sha256).hexdigest()


@asynccontextmanager
async def login_attempt(student_id: str, address: str):
    """Wrap one upstream login of a clean_student_id(). Raises 429 when either window
    is full.

    For the ID the attempt is counted up front, so parallel guesses can't slip through
    before the first one fails, and taken back unless UCAM rejects the credentials. For
    the address only rejections are counted, so a rush of valid logins from one campus
    network is never refused; the few already in a slot may overrun the limit."""
    account = _account_key(student_id)
    if not account_limiter.check(account):
        raise too_many_requests(
            account_limiter, account,
            "Too many failed attempts for this ID. Please wait a few minutes and try again.")
    rejected = False
    try:
        _check_address(address)  # don't even queue
        async with _slot(address):
            _check_address(address)  # may have filled up while queued
            yield
    except UcamLoginError:
        rejected = True
        if settings.trusted_proxy_hops:
            address_limiter.check(address)
        raise
    finally:
        if not rejected:
            account_limiter.forget(account)


def _check_address(address: str) -> None:
    if settings.trusted_proxy_hops and address_limiter.is_full(address):
        raise too_many_requests(
            address_limiter, address,
            "Too many login attempts. Please wait a few minutes and try again.")


@asynccontextmanager
async def _slot(address: str):
    if _logins.total() >= _MAX_LOGINS or (
            settings.trusted_proxy_hops and _logins[address] >= _MAX_LOGINS_PER_ADDRESS):
        raise _busy()
    _logins[address] += 1
    try:
        try:
            await asyncio.wait_for(_slots.acquire(), _MAX_WAIT_SECONDS)
        except TimeoutError:
            raise _busy() from None
        try:
            yield
        finally:
            _slots.release()
    finally:
        _logins[address] -= 1
        if not _logins[address]:
            del _logins[address]


def _busy() -> HTTPException:
    return HTTPException(
        status.HTTP_503_SERVICE_UNAVAILABLE,
        detail="Many students are logging in right now. Please try again in a moment.",
    )
