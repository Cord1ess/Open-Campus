"""The menu crawl: finding a page's tokenized URL with as few requests as possible,
and never mistaking a portal hiccup for "no such page"."""
from __future__ import annotations

import asyncio

import pytest

from app.ucam import navigator
from app.ucam.navigator import fetch_page, resolve_page_url
from app.ucam.session import UcamError, UcamSessionExpired

from .fake_ucam import ADVISING, BILL, HISTORY, HOME, MARKS

LIBRARY_HUB = "/Library/LibraryHome.aspx"
BILL_HUB = "/Bill/BillHome.aspx"


async def test_opens_only_the_hub_of_the_pages_own_section(session, ucam):
    assert await resolve_page_url(session, BILL) == f"https://ucam.uiu.ac.bd{BILL}?mmi=ab12"
    assert ucam.log == [f"GET {BILL_HUB}"]


async def test_resolved_urls_are_remembered(session, ucam):
    await resolve_page_url(session, BILL)
    ucam.reset_log()
    await resolve_page_url(session, BILL)
    assert ucam.calls == 0


async def test_page_in_another_sections_hub_is_found(session, ucam):
    ucam.menu["/Library/LibraryHome.aspx"].append("/Misc/Odd.aspx")
    assert await resolve_page_url(session, "/Misc/Odd.aspx")


async def test_concurrent_searches_share_the_crawl(session, ucam):
    await asyncio.gather(*(resolve_page_url(session, BILL) for _ in range(5)))
    assert ucam.calls == 1


async def test_missing_page_is_searched_once_then_remembered(session, ucam, monkeypatch):
    ucam.menu[BILL_HUB] = []
    assert await resolve_page_url(session, BILL) is None
    assert len(set(ucam.log)) == len(ucam.log)  # nothing opened twice
    ucam.reset_log()
    assert "empty shell" in await fetch_page(session, BILL)
    assert ucam.log == [f"GET {BILL}"]
    # Once the memory lapses the menu is searched again, and finds a page that was
    # only missing for a while.
    monkeypatch.setattr(navigator, "_MISSING_TTL_SECONDS", 0)
    ucam.menu[BILL_HUB] = [BILL]
    assert await resolve_page_url(session, BILL)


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


async def test_an_unrelated_broken_hub_does_not_matter(session, ucam):
    ucam.status[LIBRARY_HUB] = 500
    for page in (HISTORY, ADVISING, BILL, MARKS):
        assert await resolve_page_url(session, page)


@pytest.mark.parametrize("trouble", ["timeout", "leaves UCAM"])
async def test_an_unusable_menu_page_does_not_block_the_rest(session, ucam, trouble):
    # The page sits in a hub that is only reached after the broken one.
    ucam.menu[LIBRARY_HUB].append("/Misc/Odd.aspx")
    broken = "/Student/StudentHub.aspx"
    if trouble == "timeout":
        ucam.failing.add(broken)
    else:
        ucam.redirects[broken] = "https://elsewhere.test/"
    assert await resolve_page_url(session, "/Misc/Odd.aspx")
    assert f"GET {broken}" in ucam.log


async def test_a_portal_that_is_down_is_not_searched_page_by_page(session, ucam):
    session.nav.visited.clear()
    await resolve_page_url(session, BILL)
    ucam.reset_log()
    ucam.failing.add("*")
    with pytest.raises(UcamError):
        await resolve_page_url(session, "/Misc/Odd.aspx")
    assert ucam.calls == 2


async def test_hub_the_student_may_not_open_is_not_an_expiry(session, ucam):
    ucam.status[BILL_HUB] = 403
    assert await resolve_page_url(session, BILL) is None
    assert ucam.log.count(f"GET {HOME}") == 1  # confirmed once that we're logged in


async def test_dead_session_stops_the_crawl(session, ucam):
    ucam.dead = True
    with pytest.raises(UcamSessionExpired):
        await fetch_page(session, BILL)
    # The hub, then the home page to confirm; each bounces to the login page.
    assert [c for c in ucam.log if "Login" not in c] == [f"GET {BILL_HUB}", f"GET {HOME}"]


async def test_never_follows_login_or_logout_links(session, ucam):
    ucam.menu["/Security/Logout.aspx"] = []
    ucam.menu[BILL_HUB] = []
    await session.aclose()
    from app.ucam.login import login

    fresh = await login("x", "y")
    await resolve_page_url(fresh, BILL)
    assert not any("Logout" in c for c in ucam.log)
    await fresh.aclose()
