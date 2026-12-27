"""Signs a student in.

The password is used only here and never stored. What is needed before it can be
used holds nothing about a student, so prepare() gets that while they are typing.
"""
from __future__ import annotations

import asyncio
import logging
import re
import time
from contextlib import suppress
from dataclasses import dataclass
from urllib.parse import unquote, urljoin

import httpx
from app.config import settings
from app.ucam import http
from app.ucam.endpoints import home
from app.ucam.html import hidden_fields, parse
from app.ucam.session import (
    FIELD_USERNAME,
    UcamError,
    UcamLoginError,
    UcamSession,
    is_login_url,
    looks_like_login_page,
)

log = logging.getLogger("open_campus.ucam")

_FIELD_PASSWORD = "logMain$Password"
_LOGIN_BUTTON = "logMain$Button1"
_LOGIN_BUTTON_VALUE = "LOG IN"
_DEFAULT_SCRIPT_MANAGER = "scMgtMas"
_DEFAULT_UPDATE_PANEL = "upMain"

# After that a prepared form is not used any more.
_PREPARED_SECONDS = 80


def _find_scriptmanager_field(html: str) -> str | None:
    m = re.search(r"PageRequestManager\._initialize\(\s*'([^']+)'", html)
    return m.group(1) if m else None


def _find_update_panel(html: str) -> str:
    if f'id="{_DEFAULT_UPDATE_PANEL}"' in html:
        return _DEFAULT_UPDATE_PANEL
    init = html.partition("PageRequestManager._initialize(")[2][:2000]
    m = re.match(r"[^)\[]*\[([^\]]*)\]", init)
    if m:
        ids = re.findall(r"'([^']+)'", m.group(1))
        if _DEFAULT_UPDATE_PANEL in ids:
            return _DEFAULT_UPDATE_PANEL
        if ids:
            return ids[-1]
    m = re.search(r'id="(up[A-Za-z0-9]+)"', html)
    return m.group(1) if m else _DEFAULT_UPDATE_PANEL


def _parse_async_redirect(text: str) -> str | None:
    """Where a successful login leads, or None."""
    m = re.search(r"\|pageRedirect\|\|([^|]+)\|", text) or re.search(
        r"pageRedirect\|\|?([^|]+)\|", text
    )
    if not m:
        return None
    target = unquote(m.group(1).strip())
    return target if target.startswith(("/", "http")) else None


def _is_form_answer(text: str) -> bool:
    """Whether this is a real answer to the login. If not, the password may have been right,
    so it must not count as wrong."""
    record = re.match(r"\s*\d+\|[^|<]+\|", text)
    return record is not None and "|error|" not in text


@dataclass
class _LoginForm:
    """An unused form and the client that fetched it."""

    client: httpx.AsyncClient
    html: str
    fields: dict[str, str]
    url: str


async def _open_form() -> _LoginForm:
    client = http.new_ucam_client()
    try:
        page = await http.fetch(client, "GET", settings.ucam_login_path)
        page.raise_for_status()
        fields = hidden_fields(parse(page.text))
        if "__VIEWSTATE" not in fields:
            raise UcamError("login page has no __VIEWSTATE; UCAM's layout may have changed")
        return _LoginForm(client, page.text, fields, str(page.url))
    except BaseException:
        await client.aclose()
        raise


@dataclass
class _Prepared:
    form: asyncio.Task[_LoginForm]
    since: float

    @property
    def fresh(self) -> bool:
        return time.monotonic() - self.since < _PREPARED_SECONDS


# The next login's form. It holds nothing of any student, and exactly one login takes it.
_prepared: _Prepared | None = None


async def prepare() -> None:
    """Have a login form on its way for whoever logs in next."""
    global _prepared
    if _prepared is None or not _prepared.fresh:
        old, _prepared = _prepared, _Prepared(
            asyncio.create_task(_open_form()), time.monotonic())
        await _discard(old)


async def discard_prepared() -> None:
    global _prepared
    old, _prepared = _prepared, None
    await _discard(old)


async def _discard(prepared: _Prepared | None) -> None:
    if prepared and (form := await _form_of(prepared)):
        await form.client.aclose()


async def _form_of(prepared: _Prepared) -> _LoginForm | None:
    with suppress(httpx.HTTPError, httpx.InvalidURL, UcamError):
        return await prepared.form
    return None


async def _take_prepared() -> _LoginForm | None:
    global _prepared
    taken, _prepared = _prepared, None
    if taken and taken.fresh:
        return await _form_of(taken)
    await _discard(taken)
    return None


async def login(student_id: str, password: str) -> UcamSession:
    """Log in and return the live session.

    Raises UcamLoginError on bad credentials, UcamError on any other trouble."""
    try:
        if form := await _take_prepared():
            try:
                return await _submit(form, student_id, password)
            except (httpx.NetworkError, httpx.ProtocolError, httpx.HTTPStatusError) as exc:
                log.info("login: prepared form failed (%s); starting over", type(exc).__name__)
        return await _submit(await _open_form(), student_id, password)
    # ValueError: a malformed address.
    except (httpx.HTTPError, httpx.InvalidURL, ValueError) as exc:
        raise UcamError(f"login request failed: {type(exc).__name__}") from exc


async def _submit(form: _LoginForm, student_id: str, password: str) -> UcamSession:
    """Log in through `form`, whose client becomes the session's (or is closed)."""
    try:
        return await _authenticate(form, student_id, password)
    except BaseException:
        await form.client.aclose()
        raise


async def _authenticate(form: _LoginForm, student_id: str, password: str) -> UcamSession:
    client, html = form.client, form.html
    script_manager = _find_scriptmanager_field(html) or _DEFAULT_SCRIPT_MANAGER
    data = form.fields | {
        FIELD_USERNAME: student_id,
        _FIELD_PASSWORD: password,
        _LOGIN_BUTTON: _LOGIN_BUTTON_VALUE,
        script_manager: f"{_find_update_panel(html)}|{_LOGIN_BUTTON}",
        "__EVENTTARGET": form.fields.get("__EVENTTARGET", ""),
        "__EVENTARGUMENT": form.fields.get("__EVENTARGUMENT", ""),
        "__ASYNCPOST": "true",
    }
    answer = await http.fetch(
        client,
        "POST",
        settings.ucam_login_path,
        data=data,
        headers={
            "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
            "X-Requested-With": "XMLHttpRequest",
            "X-MicrosoftAjax": "Delta=true",
            "Referer": form.url,
            "Origin": settings.ucam_base_url,
        },
    )
    answer.raise_for_status()

    redirect = _parse_async_redirect(answer.text)
    if redirect is None and not _is_form_answer(answer.text):
        raise UcamError("the login was answered with something else than its form")
    if redirect is None or is_login_url(redirect):
        raise UcamLoginError("UCAM did not authenticate")

    landing = await http.fetch(
        client, "GET", urljoin(settings.ucam_base_url, redirect))
    landing.raise_for_status()
    if looks_like_login_page(landing.text):
        raise UcamLoginError("login appeared to succeed but landed back on login")

    if client.cookies.get(".ASPXAUTH") is None:
        log.warning("login: no .ASPXAUTH cookie after landing on %s", landing.url.path)
    landing_url = str(landing.url)
    if "mmi=" not in landing_url:
        log.warning("login: landing URL has no mmi token; PageMethods may fail")

    # The ID that UCAM shows is the trusted identity for every request. Without it, refuse:
    # the typed one is only what somebody claims.
    roll = home.extract_roll(landing.text)
    if roll is None:
        raise UcamError("no roll on the landing page; UCAM's layout may have changed")
    # It must be the account that was asked for.
    if student_id.isdecimal() and student_id.lstrip("0") != roll.lstrip("0"):
        raise UcamError("the landing page belongs to another student")

    session = UcamSession(client=client, roll=roll, landing_url=landing_url)
    if home.is_home(landing.text):
        session.landing_home = home.read_home(session, landing.text)
    return session
