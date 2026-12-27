"""UCAM login.

It is an ASP.NET AJAX async (UpdatePanel) postback, not a plain form POST:

  1. GET  /Security/Login.aspx
       -> session cookies + the hidden ViewState fields
  2. POST /Security/Login.aspx with those fields, the credentials and the async
     markers (ScriptManager field, __ASYNCPOST=true, __EVENTTARGET/__EVENTARGUMENT)
       -> text/plain in the pipe-delimited async format; on success it carries a
          pageRedirect to StudentHome.aspx
  3. GET  the redirect target
       -> the authenticated landing page, which we read the student's roll from

Step 1 needs nothing from the student, so prepare() can do it while they are typing.

The password is used only here and never stored.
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
from selectolax.parser import HTMLParser

from app.config import settings
from app.ucam import http
from app.ucam.endpoints import home
from app.ucam.html import hidden_fields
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

# Shorter than UCAM keeps the connection open, so a prepared login can still use it.
_PREPARED_SECONDS = 80


def _find_scriptmanager_field(html: str) -> str | None:
    """The ScriptManager field's NAME, from the first argument of
    Sys.WebForms.PageRequestManager._initialize('scMgtMas', ...)."""
    m = re.search(r"PageRequestManager\._initialize\(\s*'([^']+)'", html)
    return m.group(1) if m else None


def _find_update_panel(html: str) -> str:
    """The id of the UpdatePanel that owns the login postback: 'upMain' if the page
    has it, else the innermost (last) panel of the PageRequestManager init array,
    else the first id starting with 'up'."""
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
    """The target of the 'pageRedirect' record in an async-postback response, e.g.
    '123|pageRedirect||%2fSecurity%2fStudentHome.aspx%3fmmi%3d...|' (UCAM
    percent-encodes it). None if absent: bad credentials re-render the panel."""
    m = re.search(r"\|pageRedirect\|\|([^|]+)\|", text) or re.search(
        r"pageRedirect\|\|?([^|]+)\|", text
    )
    if not m:
        return None
    target = unquote(m.group(1).strip())
    return target if target.startswith(("/", "http")) else None


def _is_form_answer(text: str) -> bool:
    """Whether an async postback was answered as such, e.g. with the form and its
    message for wrong credentials ('1|#||4|5091|updatePanel|upMain|...'). A
    maintenance page isn't, and neither is '0|error|500|...|': the password may have
    been right."""
    record = re.match(r"\s*\d+\|[^|<]+\|", text)
    return record is not None and "|error|" not in text


# Where the landing page shows the student's roll. Only places that name it as such:
# any other number on the page could belong to someone else.
_ROLL_RES = [
    re.compile(pattern, re.IGNORECASE) for pattern in (
        r'id="ctl00_MainContainer_Label1"[^>]{0,200}>\s{0,50}(\d{6,})\s{0,50}<',
        r"lbtnUserName[^>]{0,200}>\s{0,50}(\d{6,})\s{0,50}</a>",
        r"var\s{1,50}roll\s{0,50}=\s{0,50}['\"](\d{6,})['\"]",
        r"roll\s{0,50}:\s{0,50}['\"](\d{6,})['\"]",
    )
]


def _extract_roll(home_html: str) -> str | None:
    for pattern in _ROLL_RES:
        if m := pattern.search(home_html):
            return m.group(1)
    return None


@dataclass
class _LoginForm:
    """An unused login page and the client (cookies, connection) that fetched it."""

    client: httpx.AsyncClient
    html: str
    fields: dict[str, str]
    url: str


async def _open_form() -> _LoginForm:
    client = http.new_ucam_client()
    try:
        page = await http.fetch(client, "GET", settings.ucam_login_path)
        page.raise_for_status()
        fields = hidden_fields(HTMLParser(page.text))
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

    Raises UcamLoginError on bad credentials, UcamError on transport or layout
    problems."""
    try:
        if form := await _take_prepared():
            try:
                return await _submit(form, student_id, password)
            except (httpx.NetworkError, httpx.ProtocolError, httpx.HTTPStatusError) as exc:
                log.info("login: prepared form failed (%s); starting over", type(exc).__name__)
        return await _submit(await _open_form(), student_id, password)
    # ValueError: a malformed redirect target or link on the page.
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

    # The roll is the trusted identity for every data call. If the authenticated
    # page doesn't show it, refuse: falling back to the typed id would trust
    # client-supplied input.
    roll = _extract_roll(landing.text)
    if roll is None:
        raise UcamError("no roll on the landing page; UCAM's layout may have changed")
    # UCAM must have opened the account that was asked for. Only comparable if an ID was
    # typed the way UCAM writes them.
    if student_id.isdecimal() and len(student_id) == len(roll) and student_id != roll:
        raise UcamError("the landing page belongs to another student")

    session = UcamSession(client=client, roll=roll, landing_url=landing_url)
    if home.is_home(landing.text):
        session.landing_home = home.read_home(session, landing.text)
    return session
