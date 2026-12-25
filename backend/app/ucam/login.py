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

The password is used only here and never stored.
"""
from __future__ import annotations

import logging
import re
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


async def login(student_id: str, password: str) -> UcamSession:
    """Log in and return the live session.

    Raises UcamLoginError on bad credentials, UcamError on transport or layout
    problems."""
    client = http.new_ucam_client()
    try:
        return await _login(client, student_id, password)
    # ValueError: a malformed redirect target or link on the page.
    except (httpx.HTTPError, httpx.InvalidURL, ValueError) as exc:
        await client.aclose()
        raise UcamError(f"login request failed: {type(exc).__name__}") from exc
    except BaseException:
        await client.aclose()
        raise


async def _login(client: httpx.AsyncClient, student_id: str, password: str) -> UcamSession:
    login_page = await http.fetch(client, "GET", settings.ucam_login_path)
    login_page.raise_for_status()
    html = login_page.text
    form = hidden_fields(HTMLParser(html))
    if "__VIEWSTATE" not in form:
        raise UcamError("login page has no __VIEWSTATE; UCAM's layout may have changed")

    script_manager = _find_scriptmanager_field(html) or _DEFAULT_SCRIPT_MANAGER
    form |= {
        FIELD_USERNAME: student_id,
        _FIELD_PASSWORD: password,
        _LOGIN_BUTTON: _LOGIN_BUTTON_VALUE,
        script_manager: f"{_find_update_panel(html)}|{_LOGIN_BUTTON}",
        "__EVENTTARGET": form.get("__EVENTTARGET", ""),
        "__EVENTARGUMENT": form.get("__EVENTARGUMENT", ""),
        "__ASYNCPOST": "true",
    }
    answer = await http.fetch(
        client,
        "POST",
        settings.ucam_login_path,
        data=form,
        headers={
            "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
            "X-Requested-With": "XMLHttpRequest",
            "X-MicrosoftAjax": "Delta=true",
            "Referer": str(login_page.url),
            "Origin": settings.ucam_base_url,
        },
    )
    answer.raise_for_status()

    redirect = _parse_async_redirect(answer.text)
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

    session = UcamSession(client=client, roll=roll, landing_url=landing_url)
    session.landing_home = home.read_home(session, landing.text)
    return session
