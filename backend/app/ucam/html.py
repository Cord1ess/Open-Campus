"""Small helpers for reading UCAM's server-rendered ASP.NET pages."""
from __future__ import annotations

import re
from urllib.parse import urljoin, urlparse

from selectolax.parser import HTMLParser

from app.ucam.session import UcamError

# Client-id prefix of every control in a UCAM page's main content area.
MAIN = "ctl00_MainContainer_"

# UCAM's and UIU's largest pages have 3,000 tags, nested 32 deep. Reading takes far longer
# the deeper they go, and everybody waits meanwhile.
_MAX_TAGS = 30_000
_MAX_DEPTH = 100
_TAG_RE = re.compile(r"<[a-zA-Z]")


class UnreadablePage(UcamError):
    """No page that UCAM or UIU would send."""


def parse(html: str) -> HTMLParser:
    """The page, unless it is made up in a way that would keep the server busy."""
    if sum(1 for _ in _TAG_RE.finditer(html)) > _MAX_TAGS:
        raise UnreadablePage("too many tags on the page")
    tree = HTMLParser(html)
    node, depth = tree.root, 0
    while node is not None:
        if node.child is not None:
            node, depth = node.child, depth + 1
            if depth > _MAX_DEPTH:
                raise UnreadablePage("the page is nested too deeply")
            continue
        while node is not None and node.next is None:
            node, depth = node.parent, depth - 1
        node = node.next if node is not None else None
    return tree


_NUMBER_RE = re.compile(r"-?\d[\d,]*(?:\.\d+)?")


def number(text: str | None) -> float | None:
    """The first number in the text: '455,653 Tk.' -> 455653.0, '' -> None."""
    m = _NUMBER_RE.search(text or "")
    return float(m.group(0).replace(",", "")) if m else None


def web_url(base: str, href: str | None) -> str | None:
    """The absolute http(s) URL of a link, or None: the app opens these, so other
    schemes (javascript:, intent:, ...) must not get through."""
    try:
        url = urljoin(base, (href or "").strip())
        parts = urlparse(url)
    except ValueError:
        return None
    return url if href and parts.scheme in ("http", "https") and parts.netloc else None


def text_by_id(tree: HTMLParser, node_id: str) -> str | None:
    node = tree.css_first(f"#{node_id}")
    return (node.text(strip=True) or None) if node is not None else None


def attr_by_id(tree: HTMLParser, node_id: str, attr: str) -> str | None:
    node = tree.css_first(f"#{node_id}")
    return node.attributes.get(attr) if node is not None else None


def grid_rows(tree: HTMLParser, table_id: str) -> list[list[str]]:
    """Cell texts of a GridView's data rows (header rows use <th>, so they have no
    <td> and are skipped)."""
    table = tree.css_first(f"#{table_id}")
    if table is None:
        return []
    rows = ([c.text(strip=True) for c in tr.css("td")] for tr in table.css("tr"))
    return [cells for cells in rows if cells]


def hidden_fields(tree: HTMLParser) -> dict[str, str]:
    """Name/value of every hidden input (ViewState et al.)."""
    return {
        name: node.attributes.get("value") or ""
        for node in tree.css("input[type=hidden]")
        if (name := node.attributes.get("name"))
    }


def clean(value: str | None) -> str | None:
    """UCAM writes "-" where it has nothing."""
    text = " ".join((value or "").split())
    return text if text.strip("-") else None


def room(value: str | None) -> str | None:
    """'(Room: 919 (B)) (Room: 919 (B))' -> '919 (B)'"""
    text = clean(value)
    if text is None or "(Room:" not in text:
        return text
    rooms = [part.strip().removesuffix(")").strip() for part in text.split("(Room:")[1:]]
    return ", ".join(dict.fromkeys(filter(None, rooms))) or None
