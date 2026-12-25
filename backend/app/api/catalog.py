"""Section catalog route: the shared, committed course/section catalog.

Unlike the per-student routes, this serves a STATIC file (backend/data/
section_catalog.json) that is the same for everyone and is rebuilt once per
trimester. The file is validated and serialized once, then every request is
answered from those bytes. A rebuilt file is picked up without a restart; a missing
one yields an empty catalog, so the app degrades gracefully. No auth is required.
"""
from __future__ import annotations

import gzip
import hashlib
import logging
from dataclasses import dataclass
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status

from app.auth.rate_limit import SlidingWindowLimiter, rate_limited
from app.schemas.catalog import SectionCatalog

_rate = SlidingWindowLimiter(max_events=60, window_seconds=60)
router = APIRouter(
    prefix="/catalog", tags=["catalog"], dependencies=[Depends(rate_limited(_rate))])
log = logging.getLogger("open_campus.catalog")

_CATALOG_PATH = Path(__file__).resolve().parents[2] / "data" / "section_catalog.json"


@dataclass(frozen=True)
class _Snapshot:
    body: bytes
    gzipped: bytes
    etag: str
    mtime: float | None  # None: there was no file

    @classmethod
    def of(cls, catalog: SectionCatalog, mtime: float | None) -> _Snapshot:
        body = catalog.model_dump_json().encode()
        # Weak, because the plain and gzipped representations share it.
        etag = f'W/"{hashlib.sha256(body).hexdigest()[:16]}"'
        return cls(body, gzip.compress(body, mtime=0), etag, mtime)


_snapshot: _Snapshot | None = None


def _load_catalog() -> _Snapshot:
    """The current snapshot, rebuilt only when the file changes."""
    global _snapshot
    try:
        mtime = _CATALOG_PATH.stat().st_mtime
    except OSError:
        mtime = None
    if _snapshot is not None and mtime in (_snapshot.mtime, None):
        return _snapshot
    try:
        catalog = (
            SectionCatalog.model_validate_json(_CATALOG_PATH.read_bytes())
            if mtime is not None else SectionCatalog()
        )
    except (OSError, ValueError) as exc:
        log.error("section_catalog.json is unreadable: %s", exc)
        if _snapshot is not None:
            return _snapshot
        raise HTTPException(
            status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Section catalog is misconfigured.",
        )
    _snapshot = _Snapshot.of(catalog, mtime)
    return _snapshot


def _matches(if_none_match: str | None, etag: str) -> bool:
    tags = [t.strip() for t in (if_none_match or "").split(",")]
    return "*" in tags or etag in tags or etag.removeprefix("W/") in tags


@router.get("/sections", response_model=SectionCatalog)
async def sections(request: Request) -> Response:
    snapshot = _load_catalog()
    headers = {
        "ETag": snapshot.etag,
        "Cache-Control": "public, max-age=3600",
        "Vary": "Accept-Encoding",
    }
    if _matches(request.headers.get("if-none-match"), snapshot.etag):
        return Response(status_code=status.HTTP_304_NOT_MODIFIED, headers=headers)
    body = snapshot.body
    if "gzip" in request.headers.get("accept-encoding", ""):
        body = snapshot.gzipped
        headers["Content-Encoding"] = "gzip"
    return Response(body, media_type="application/json", headers=headers)
