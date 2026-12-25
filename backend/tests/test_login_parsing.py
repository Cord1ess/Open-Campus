"""Offline tests for the UCAM login helpers: hidden-field scraping, ScriptManager
discovery, async-redirect parsing, and roll extraction. No live network.
"""
from __future__ import annotations

import pytest
from selectolax.parser import HTMLParser

from app.ucam.html import hidden_fields
from app.ucam.login import (
    _extract_roll,
    _find_scriptmanager_field,
    _find_update_panel,
    _parse_async_redirect,
)
from app.ucam.session import is_login_url, looks_like_login_page

LOGIN_HTML = """
<form name="frmLogIn" method="post" action="./Login.aspx" id="frmLogIn">
  <input type="hidden" name="__VIEWSTATE" id="__VIEWSTATE" value="ABC123" />
  <input type="hidden" name="__VIEWSTATEGENERATOR" value="A0A15FC2" />
  <input type="hidden" name="__PREVIOUSPAGE" value="PP" />
  <input name="logMain$UserName" type="text" />
  <input name="logMain$Password" type="password" />
  <script>
    Sys.WebForms.PageRequestManager._initialize('scMgtMas', 'frmLogIn', ...);
  </script>
</form>
"""

# A successful async postback response asks the client to redirect.
ASYNC_SUCCESS = (
    "123|pageRedirect||/Security/StudentHome.aspx?mmi=41485d2c6c554d494e63|"
)


def test_hidden_fields():
    fields = hidden_fields(HTMLParser(LOGIN_HTML))
    assert fields["__VIEWSTATE"] == "ABC123"
    assert fields["__VIEWSTATEGENERATOR"] == "A0A15FC2"
    assert "__PREVIOUSPAGE" in fields


def test_find_scriptmanager_field():
    assert _find_scriptmanager_field(LOGIN_HTML) == "scMgtMas"


def test_find_scriptmanager_missing_returns_none():
    assert _find_scriptmanager_field("<html></html>") is None


def test_find_update_panel_prefers_upMain_div():
    assert _find_update_panel('<div id="upMain">...</div>') == "upMain"


def test_find_update_panel_falls_back_to_default():
    # No panel markers at all -> verified default.
    assert _find_update_panel("<html></html>") == "upMain"


def test_find_update_panel_from_the_init_array():
    init = "PageRequestManager._initialize('sm', 'form', [{}], [], [], 90, '')"
    assert _find_update_panel(init.format("'tupMain','upMain'")) == "upMain"
    assert _find_update_panel(init.format("'outer','inner'")) == "inner"


def test_is_login_url_precise():
    assert is_login_url("/Security/Login.aspx") is True
    assert is_login_url("https://ucam.uiu.ac.bd/Security/Login.aspx?x=1") is True
    # A legit post-login URL containing 'login' as a query value must NOT match.
    assert is_login_url("/Security/StudentHome.aspx?ReturnUrl=/Login") is False
    assert is_login_url("/Security/StudentHome.aspx") is False


def test_looks_like_login_page():
    assert looks_like_login_page(LOGIN_HTML) is True
    assert looks_like_login_page("<html>welcome home</html>") is False


def test_parse_async_redirect_success():
    url = _parse_async_redirect(ASYNC_SUCCESS)
    assert url == "/Security/StudentHome.aspx?mmi=41485d2c6c554d494e63"


def test_parse_async_redirect_url_encoded():
    # The live response gives the redirect percent-ENCODED; it must be decoded.
    enc = "123|pageRedirect||%2fSecurity%2fStudentHome.aspx%3fmmi%3dabc123|"
    assert _parse_async_redirect(enc) == "/Security/StudentHome.aspx?mmi=abc123"


def test_parse_async_redirect_none_when_absent():
    assert _parse_async_redirect("123|updatePanel|up1|<div>err</div>|") is None


@pytest.mark.parametrize("html", [
    '<span id="ctl00_MainContainer_Label1">0112330000</span>',
    "<a href=\"javascript:__doPostBack('ctl00$lbtnUserName','')\">0112330000</a>",
    "<script>var roll = '0112330000';</script>",
    "<script>f({roll: '0112330000'})</script>",
])
def test_extract_roll(html):
    assert _extract_roll(html) == "0112330000"


@pytest.mark.parametrize("html", [
    "<html>no id here</html>",
    # A number that isn't labelled as this student's roll proves nothing.
    "<span>Advisor's student: 0112330000 - Fall 2025</span>",
])
def test_extract_roll_refuses_to_guess(html):
    assert _extract_roll(html) is None
