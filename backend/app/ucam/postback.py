"""Generic ASP.NET WebForms postback driver.

Some UCAM pages (item-wise marks) reveal data only after a __doPostBack: changing
a dropdown posts the whole form back to the same page, which re-renders with new
content. We echo the page's hidden fields (__VIEWSTATE, ...) and dropdown values,
with __EVENTTARGET naming the dropdown that changed.

Read-only: we only ever change view filters, never submit a state-changing control.
"""
from __future__ import annotations

from selectolax.parser import HTMLParser, Node

from app.config import settings
from app.ucam.html import hidden_fields, parse
from app.ucam.session import UcamSession, ucam_request


def _selected_option(select: Node) -> str:
    for opt in select.css("option"):
        if "selected" in opt.attributes:
            return opt.attributes.get("value") or ""
    return ""


def form_fields(tree: HTMLParser) -> dict[str, str]:
    """The form state a browser would post back: hidden inputs + dropdowns."""
    fields = hidden_fields(tree)
    for select in tree.css("select"):
        name = select.attributes.get("name")
        if name:
            fields[name] = _selected_option(select)
    return fields


def select_options(tree: HTMLParser, name: str) -> list[tuple[str, str]]:
    """[(value, label)] of a dropdown, without its placeholder entries."""
    select = tree.css_first(f'select[name="{name}"]')
    if select is None:
        return []
    return [
        (value, opt.text(strip=True))
        for opt in select.css("option")
        if not is_placeholder(value := opt.attributes.get("value") or "")
    ]


def is_placeholder(value: str) -> bool:
    return value in ("", "0", "-1")


async def postback(
    session: UcamSession, page_url: str, form: dict[str, str], *, control: str, value: str
) -> HTMLParser:
    """Set dropdown `control` to `value`, post the form, return the new page."""
    resp = await ucam_request(
        session,
        "POST",
        page_url,
        data={
            **form,
            control: value,
            "__EVENTTARGET": control,
            "__EVENTARGUMENT": "",
            "__LASTFOCUS": "",
        },
        headers={"Referer": page_url, "Origin": settings.ucam_base_url},
    )
    return parse(resp.text)
