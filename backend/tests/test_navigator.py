"""The menu crawl: finding a page's tokenized URL with as few requests as possible,
and never mistaking a portal hiccup for "no such page"."""
from __future__ import annotations

import asyncio
from contextlib import suppress

import httpx
import pytest

from app.ucam import navigator
from app.ucam.login import login
from app.ucam.navigator import fetch_page, resolve_page_url
from app.ucam.session import NavState, UcamError, UcamSessionExpired

from .fake_ucam import ADVISING, BILL, HISTORY, HOME, MARKS, REGISTRATION_HUB, ROUTINES

ADMIN_HUB = "/Admin/AdminHome.aspx"
BILL_HUB = "/Bill/BillHome.aspx"


@pytest.fixture
def long_way(monkeypatch):
    monkeypatch.setattr(navigator, "_MAX_SHORTCUT_FAILURES", 0)


@pytest.mark.parametrize("page", [BILL, ADVISING, HISTORY, MARKS])
async def test_shortcut_gives_the_address_in_the_menu_without_a_request(
        session, ucam, page, monkeypatch):
    url = await resolve_page_url(session, page)
    assert ucam.calls == 0
    session.nav = NavState()
    monkeypatch.setattr(navigator, "_MAX_SHORTCUT_FAILURES", 0)
    assert await resolve_page_url(session, page) == url


async def test_rejected_shortcut_finds_the_page_the_long_way(session, ucam, monkeypatch):
    monkeypatch.setitem(navigator._SHORTCUTS, BILL.lower(), "/nowhere/home.aspx")
    session.nav.urls["/nowhere/home.aspx"] = "https://ucam.uiu.ac.bd/Nowhere/Home.aspx?mmi=bad"
    ucam.rejected_tokens.add("bad")
    assert "gvStudentBillView" in await fetch_page(session, BILL)
    ucam.reset_log()
    assert "gvStudentBillView" in await fetch_page(session, BILL)
    assert ucam.log == [f"GET {BILL}"]


@pytest.mark.parametrize("answer", [404, 500, "another page"])
async def test_a_shortcut_that_leads_elsewhere_is_replaced(session, ucam, monkeypatch, answer):
    odd = "/Nowhere/Odd.aspx"
    monkeypatch.setattr(navigator, "urljoin", lambda *_: f"https://ucam.uiu.ac.bd{odd}?mmi=x")
    if answer == "another page":
        ucam.bodies[odd] = "<html>elsewhere</html>"
    else:
        ucam.status[odd] = answer
    for _ in range(2):
        assert "gvStudentBillView" in await fetch_page(session, BILL, landmark="txtBalance")
    assert ucam.log == [f"GET {odd}", f"GET {BILL_HUB}", f"GET {BILL}", f"GET {BILL}"]
    assert navigator._shortcut_failures == (1 if answer == 404 else 0)


async def test_two_requests_on_one_wrong_shortcut_both_find_the_page(session, ucam, monkeypatch):
    monkeypatch.setitem(navigator._SHORTCUTS, BILL.lower(), "/nowhere/home.aspx")
    session.nav.urls["/nowhere/home.aspx"] = "https://ucam.uiu.ac.bd/Nowhere/Home.aspx?mmi=bad"
    ucam.rejected_tokens.add("bad")
    pages = await asyncio.gather(*(fetch_page(session, BILL) for _ in range(3)))
    assert all("gvStudentBillView" in page for page in pages)
    assert navigator._shortcut_failures == 1


@pytest.mark.usefixtures("long_way")
async def test_one_bounce_to_the_login_page_hides_nothing(session, ucam, monkeypatch):
    page, bounced = type(ucam).__call__, []

    async def bounce_once(self, request):
        if request.url.path == BILL_HUB and not bounced:
            bounced.append(request)
            return httpx.Response(302, headers={"location": "/Security/Login.aspx"})
        return await page(self, request)

    monkeypatch.setattr(type(ucam), "__call__", bounce_once)
    assert await resolve_page_url(session, BILL)
    assert bounced


async def test_shortcuts_pause_after_failing_in_a_row(ucam, monkeypatch):
    async def open_bill(*, dead: bool) -> list[str]:
        live = await login("x", "y")
        ucam.reset_log()
        ucam.dead = dead
        with suppress(UcamSessionExpired):
            await fetch_page(live, BILL)
        await live.aclose()
        return ucam.log

    for dead in (True, True, False, True, True):  # one that works starts the count anew
        await open_bill(dead=dead)
    assert await open_bill(dead=False) == [f"GET {BILL}"]
    for _ in range(3):
        await open_bill(dead=True)
    assert await open_bill(dead=False) == [f"GET {BILL_HUB}", f"GET {BILL}"]
    monkeypatch.setattr(navigator, "_SHORTCUT_BREAK_SECONDS", -1)
    assert await open_bill(dead=False) == [f"GET {BILL}"]


async def test_one_dead_session_does_not_stop_the_shortcuts(session, ucam):
    ucam.dead = True
    for page in (BILL, ADVISING, HISTORY, MARKS):
        with suppress(UcamSessionExpired):
            await fetch_page(session, page)
    assert navigator._shortcut_failures == 1


@pytest.mark.usefixtures("long_way")
@pytest.mark.parametrize("page, hub", [
    (BILL, BILL_HUB),
    (ADVISING, "/Registration/RegistrationHome.aspx"),
    (HISTORY, "/Registration/RegistrationHome.aspx"),
    (MARKS, "/GradeSheetAdmin/GradeSheetHome.aspx"),
])
async def test_opens_only_the_hub_that_links_to_the_page(session, ucam, page, hub):
    assert await resolve_page_url(session, page) == f"https://ucam.uiu.ac.bd{page}?mmi=ab12"
    assert ucam.log == [f"GET {hub}"]


async def test_a_second_menu_entry_on_the_same_page_is_opened_too(session, ucam):
    # "Registration" and "Scheduler" differ in their token only.
    url = await resolve_page_url(session, ROUTINES)
    assert url == f"https://ucam.uiu.ac.bd{ROUTINES}?mmi=cd34"
    assert ucam.log == [f"GET {REGISTRATION_HUB}"] * 2
    assert (await resolve_page_url(session, HISTORY)).endswith("?mmi=ab12")
    assert ucam.calls == 2


@pytest.mark.usefixtures("long_way")
async def test_concurrent_searches_share_the_crawl(session, ucam):
    await asyncio.gather(*(resolve_page_url(session, BILL) for _ in range(5)))
    assert ucam.calls == 1


@pytest.mark.usefixtures("long_way")
async def test_missing_page_is_searched_once_then_remembered(session, ucam, monkeypatch):
    ucam.menu[BILL_HUB] = []
    assert await resolve_page_url(session, BILL) is None
    # Nothing opened twice, but for the page that two menu entries share.
    opened = [call for call in ucam.log if call != f"GET {REGISTRATION_HUB}"]
    assert len(set(opened)) == len(opened) == len(ucam.log) - 2
    ucam.reset_log()
    assert "empty shell" in await fetch_page(session, BILL)
    assert ucam.log == [f"GET {BILL}"]
    # Once the memory lapses the menu is searched again, and finds a page that was
    # only missing for a while.
    monkeypatch.setattr(navigator, "_MISSING_TTL_SECONDS", 0)
    ucam.menu[BILL_HUB] = [BILL]
    assert await resolve_page_url(session, BILL)


@pytest.mark.usefixtures("long_way")
@pytest.mark.parametrize("trouble", ["timeout", 500])
async def test_hub_trouble_is_an_error_not_an_empty_page(session, ucam, trouble):
    if trouble == "timeout":
        ucam.failing.add(BILL_HUB)
    else:
        ucam.status[BILL_HUB] = trouble
    with pytest.raises(UcamError):
        await fetch_page(session, BILL)
    ucam.failing.clear()
    ucam.status.clear()
    assert "gvStudentBillView" in await fetch_page(session, BILL)


@pytest.mark.usefixtures("long_way")
async def test_an_unrelated_broken_hub_does_not_matter(session, ucam):
    ucam.status[ADMIN_HUB] = 500
    for page in (HISTORY, ADVISING, BILL, MARKS):
        assert await resolve_page_url(session, page)


@pytest.mark.parametrize("trouble", ["timeout", "leaves UCAM"])
async def test_an_unusable_menu_page_does_not_block_the_rest(session, ucam, trouble):
    # The page sits in a hub that is only reached after the broken one.
    ucam.menu[ADMIN_HUB].append("/Misc/Odd.aspx")
    broken = "/COE/COEHome.aspx"
    if trouble == "timeout":
        ucam.failing.add(broken)
    else:
        ucam.redirects[broken] = "https://elsewhere.test/"
    assert await resolve_page_url(session, "/Misc/Odd.aspx")
    assert f"GET {broken}" in ucam.log


@pytest.mark.usefixtures("long_way")
async def test_a_portal_that_is_down_is_not_searched_page_by_page(session, ucam):
    session.nav.visited.clear()
    await resolve_page_url(session, BILL)
    ucam.reset_log()
    ucam.failing.add("*")
    with pytest.raises(UcamError):
        await resolve_page_url(session, "/Misc/Odd.aspx")
    assert ucam.calls == 2


@pytest.mark.usefixtures("long_way")
async def test_hub_the_student_may_not_open_is_not_an_expiry(session, ucam):
    ucam.status[BILL_HUB] = 403
    assert await resolve_page_url(session, BILL) is None
    assert ucam.log.count(f"GET {HOME}") == 1  # confirmed once that we're logged in


@pytest.mark.usefixtures("long_way")
async def test_dead_session_stops_the_crawl(session, ucam):
    ucam.dead = True
    with pytest.raises(UcamSessionExpired):
        await fetch_page(session, BILL)
    # The hub, then the home page to confirm; each bounces to the login page.
    assert [c for c in ucam.log if "Login" not in c] == [f"GET {BILL_HUB}", f"GET {HOME}"]


@pytest.mark.usefixtures("long_way")
async def test_searching_for_a_page_that_is_gone_opens_nothing_but_hubs(session, ucam):
    # Opening "Trusted Devices" and following its links would end the session.
    ucam.menu[BILL_HUB] = []
    assert await resolve_page_url(session, BILL) is None
    assert all(call.endswith("Home.aspx") for call in ucam.log)
