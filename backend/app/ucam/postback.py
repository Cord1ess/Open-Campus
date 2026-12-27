"""Changes what a page shows, by choosing something else in one of its lists.

Read only: nothing but such a choice is ever sent, never anything that changes a record.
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
    """The current choices on the page."""
    fields = hidden_fields(tree)
    for select in tree.css("select"):
        name = select.attributes.get("name")
        if name:
            fields[name] = _selected_option(select)
    return fields


def select_options(tree: HTMLParser, name: str) -> list[tuple[str, str]]:
    """[(value, label)] of a list, without its placeholder entries."""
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
    """Choose `value` in `control` and return the new page."""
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
