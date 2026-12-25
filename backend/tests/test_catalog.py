"""Section-catalog loading + shape tests (offline, no live calls).

Verifies the committed catalog file parses into the schema, and that the
loader's mtime-based memoization reloads a changed file. Also guards the
privacy contract: the served catalog must NOT contain live-occupancy or
per-student fields.
"""
from __future__ import annotations

import gzip
import json

import pytest

from app.schemas.catalog import SectionCatalog


def test_committed_catalog_parses_and_is_clean():
    from app.api import catalog

    if not catalog._CATALOG_PATH.exists():
        pytest.skip("no committed catalog file in this tree")

    raw = catalog._CATALOG_PATH.read_text(encoding="utf-8")
    model = SectionCatalog.model_validate(json.loads(raw))
    assert model.courses, "catalog should have courses"

    # Every section is classified and structural-only.
    for course in model.courses:
        for sec in course.sections:
            assert sec.kind in {"theory", "lab", "unscheduled", "other"}

    # Privacy contract: none of these live/personal fields may ship.
    for banned in (
        "seats_taken", "seat_info", "is_enrolled", "isMapped",
        "section_id", "ucam_ref", "faculty_email",
    ):
        assert banned not in raw, f"{banned} leaked into the committed catalog"


def test_loader_memoizes_and_reloads_on_mtime(tmp_path, monkeypatch):
    from app.api import catalog

    f = tmp_path / "section_catalog.json"
    f.write_text(json.dumps({
        "trimester": "t1",
        "courses": [{"formal_code": "CSE 1111", "sections": [
            {"section": "A", "kind": "theory",
             "schedule": [{"day": "Saturday", "start": "08:30", "end": "09:50"}]}
        ]}],
    }), encoding="utf-8")

    monkeypatch.setattr(catalog, "_CATALOG_PATH", f)
    monkeypatch.setattr(catalog, "_snapshot", None)

    first = catalog._load_catalog()
    assert json.loads(first.body)["trimester"] == "t1"
    # Same object returned while the file is unchanged (memoized).
    assert catalog._load_catalog() is first

    # Rewrite with a newer mtime -> loader must pick up the new content.
    import os
    st = f.stat()
    f.write_text(json.dumps({"trimester": "t2", "courses": []}), encoding="utf-8")
    os.utime(f, (st.st_atime, st.st_mtime + 10))
    second = catalog._load_catalog()
    assert json.loads(second.body)["trimester"] == "t2"


def test_missing_file_yields_empty_catalog(tmp_path, monkeypatch):
    from app.api import catalog

    monkeypatch.setattr(catalog, "_CATALOG_PATH", tmp_path / "does_not_exist.json")
    monkeypatch.setattr(catalog, "_snapshot", None)

    assert json.loads(catalog._load_catalog().body)["courses"] == []


async def test_route_serves_the_file_with_validators(anon):
    from app.api import catalog

    r = await anon.get("/catalog/sections", headers={"Accept-Encoding": "identity"})
    assert r.status_code == 200
    assert "content-encoding" not in r.headers
    expected = SectionCatalog.model_validate_json(catalog._CATALOG_PATH.read_bytes())
    assert r.json() == expected.model_dump(mode="json")
    assert "max-age" in r.headers["cache-control"]
    assert "accept-encoding" in r.headers["vary"].lower()


async def test_route_compresses_exactly_once(anon):
    plain = await anon.get("/catalog/sections", headers={"Accept-Encoding": "identity"})
    async with anon.stream("GET", "/catalog/sections") as r:
        raw = b"".join([chunk async for chunk in r.aiter_raw()])
    assert r.headers.get_list("content-encoding") == ["gzip"]
    assert int(r.headers["content-length"]) == len(raw) < len(plain.content) / 5
    assert gzip.decompress(raw) == plain.content


@pytest.mark.parametrize("form", ["{}", '"other", {}', "*"])
async def test_route_answers_304_when_unchanged(anon, form):
    etag = (await anon.get("/catalog/sections")).headers["etag"]
    r = await anon.get(
        "/catalog/sections", headers={"If-None-Match": form.replace("{}", etag)})
    assert r.status_code == 304
    assert r.content == b""
    assert r.headers["etag"] == etag


async def test_route_resends_on_a_stale_etag(anon):
    r = await anon.get("/catalog/sections", headers={"If-None-Match": 'W/"old"'})
    assert r.status_code == 200
