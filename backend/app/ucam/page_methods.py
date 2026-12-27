"""Requests that are answered with data instead of a page."""
from __future__ import annotations

import json
import logging
import re
from typing import TypeVar

from pydantic import BaseModel, ValidationError

from app.config import settings
from app.ucam.session import UcamError, UcamSession, ucam_request

log = logging.getLogger("open_campus.ucam")

Row = TypeVar("Row", bound=BaseModel)


async def call_page_method(
    session: UcamSession, method: str, payload: dict,
    *, page: str | None = None, referer: str | None = None,
) -> object:
    """Send `body` to a method and return its answer."""
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", method):
        raise UcamError(f"Refusing to call invalid PageMethod name: {method!r}")
    resp = await ucam_request(
        session,
        "POST",
        f"{page or settings.ucam_home_path}/{method}",
        content=json.dumps(payload),
        headers={
            "Content-Type": "application/json; charset=UTF-8",
            "X-Requested-With": "XMLHttpRequest",
            "Accept": "application/json, text/javascript, */*; q=0.01",
            "Referer": referer or session.landing_url,
        },
    )
    # Not an expiry, only a hiccup.
    if "json" not in resp.headers.get("content-type", "").lower():
        raise UcamError(f"PageMethod {method} returned non-JSON")
    try:
        data = resp.json()
    except ValueError as exc:
        raise UcamError(f"PageMethod {method} returned invalid JSON") from exc
    return data.get("d") if isinstance(data, dict) and "d" in data else data


def parse_rows(model: type[Row], rows: object) -> list[Row]:
    """Validate rows, skipping (and logging) malformed ones so a single odd row can't take
    down the whole list. If NO row fits, raise rather than report an empty list."""
    if not rows:
        return []
    if not isinstance(rows, list):
        raise UcamError(f"the {model.__name__} rows had an unexpected format")
    parsed: list[Row] = []
    for row in rows:
        try:
            parsed.append(model.model_validate(row))
        except ValidationError as exc:
            # Field names only: the values are the student's data.
            fields = sorted({".".join(map(str, e["loc"])) for e in exc.errors()})
            log.warning("%s: skipped a malformed row (%s)", model.__name__, fields)
    if rows and not parsed:
        raise UcamError(f"no {model.__name__} row had the expected format")
    return parsed
