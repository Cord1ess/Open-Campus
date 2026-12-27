"""Small helpers for reading pages."""
from __future__ import annotations

import re
from urllib.parse import urljoin, urlparse

from selectolax.parser import HTMLParser

from app.ucam.session import UcamError

# What the ids used below start with.
MAIN = "ctl00_MainContainer_"

# Limits for one page. A deeply nested one takes long to read, and everybody waits meanwhile.
_MAX_TAGS = 30_000
_MAX_DEPTH = 100
_TAG_RE = re.compile(r"<[a-zA-Z]")


class UnreadablePage(UcamError):
    """Not a page that can be read safely."""


def parse(html: str) -> HTMLParser:
    """The page, unless it is made up in a way that would keep the server busy."""
    # Counting "<" is much cheaper, and enough for every ordinary page.
    if html.count("<") > _MAX_TAGS and len(_TAG_RE.findall(html)) > _MAX_TAGS:
        raise UnreadablePage("too many tags on the page")
    tree = HTMLParser(html)
    _check_depth(tree)
    return tree


def _check_depth(tree: HTMLParser) -> None:
    # Each step makes a new object, so none is asked for twice.
    node, depth = tree.root, 0
    while node is not None:
        if (child := node.child) is not None:
            node, depth = child, depth + 1
            if depth > _MAX_DEPTH:
                raise UnreadablePage("the page is nested too deeply")
            continue
        while node is not None and (after := node.next) is None:
            node, depth = node.parent, depth - 1
        if node is not None:
            node = after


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
    """The texts of a table's rows, without its header."""
    table = tree.css_first(f"#{table_id}")
    if table is None:
        return []
    rows = ([c.text(strip=True) for c in tr.css("td")] for tr in table.css("tr"))
    return [cells for cells in rows if cells]


def hidden_fields(tree: HTMLParser) -> dict[str, str]:
    """Name and value of every hidden field."""
    return {
        name: node.attributes.get("value") or ""
        for node in tree.css("input[type=hidden]")
        if (name := node.attributes.get("name"))
    }


def clean(value: str | None) -> str | None:
    """The text, or None for an empty value or a dash."""
    text = " ".join((value or "").split())
    return text if text.strip("-") else None


def room(value: str | None) -> str | None:
    """'(Room: 919 (B)) (Room: 919 (B))' -> '919 (B)'"""
    text = clean(value)
    if text is None or "(Room:" not in text:
        return text
    rooms = [part.strip().removesuffix(")").strip() for part in text.split("(Room:")[1:]]
    return ", ".join(dict.fromkeys(filter(None, rooms))) or None
