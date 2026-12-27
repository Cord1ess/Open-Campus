"""Two made-up students, A and B, and someone without an account, who send the server
what the app never would. Nobody may get at anything but their own data."""
from __future__ import annotations

import asyncio
import base64
import json
import random
import re
import time
from urllib.parse import parse_qs, quote

import httpx
import jwt
import pytest

from app import main
from app.auth import session_store
from app.config import settings
from app.ucam import http as ucam_http
from app.ucam.endpoints import faculty

from .fake_ucam import LOGIN, FakeUcam

A, B = "0112330000", "0112330001"

# Everything else needs a login. A new route fails the first test until it is put here
# on purpose or asks for the token.
PUBLIC = {
    ("GET", "/health"), ("GET", "/disclaimer"), ("GET", "/transparency"),
    ("GET", "/catalog/sections"), ("GET", "/calendar/academic"),
    ("GET", "/calendar/notices/uiu"),
    ("POST", "/auth/login"), ("POST", "/auth/prepare"), ("POST", "/auth/logout"),
}
METHODS = {"GET", "POST", "PUT", "PATCH", "DELETE"}


def _routes() -> dict[str, set[str]]:
    paths = main.app.openapi()["paths"]
    return {path: {m.upper() for m in item} & METHODS for path, item in paths.items()}


PRIVATE = sorted((method, path) for path, methods in _routes().items()
                 for method in methods if (method, path) not in PUBLIC)


def _address(path: str, trimester: str = "261", course: str = "11") -> str:
    path = path.replace("{teacher}", "31")
    return path + (f"?trimester={trimester}&course={course}" if "/marks/" in path else "")


class _Portal:
    """UCAM with an account for each student, told apart by the login cookie alone."""

    def __init__(self) -> None:
        self.mixed_up = False  # answers A with B's pages
        self.accounts = {roll: FakeUcam() for roll in (A, B)}
        for roll, account in self.accounts.items():
            account.roll = roll
        a, b = self.accounts[A], self.accounts[B]
        a.balance, b.balance = "-111", "-222"
        a.photo, b.photo = b"\xff\xd8\xff A", b"\xff\xd8\xff B"
        b.courses = {"261": ["71", "72"], "253": ["73"]}

    async def __call__(self, request: httpx.Request) -> httpx.Response:
        if request.url.path == LOGIN and request.method == "POST":
            who = parse_qs(request.content.decode())["logMain$UserName"][0]
            answer = await self.accounts[who](request)
            answer.headers["set-cookie"] = f".ASPXAUTH={who}; path=/; secure"
            return answer
        cookie = request.headers.get("cookie", "")
        who = cookie.partition(".ASPXAUTH=")[2].partition(";")[0]
        return await self.accounts[B if self.mixed_up else who or A](request)

    def asked_about(self) -> set[object]:
        """Every ID and course number that reached the portal."""
        return {value for account in self.accounts.values()
                for payload in account.method_payloads for value in payload.values()}


@pytest.fixture
def portal(ucam, monkeypatch):
    shared, make = _Portal(), ucam_http.new_ucam_client

    def client():
        made = make()
        made._transport = httpx.MockTransport(shared)
        return made

    monkeypatch.setattr(ucam_http, "new_ucam_client", client)
    return shared


async def _login(anon, who: str) -> dict[str, str]:
    r = await anon.post("/auth/login", json={"student_id": who, "password": "pw"})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['token']}"}


# --- without an account -----------------------------------------------------

def test_every_route_is_either_public_on_purpose_or_private():
    known = {(m, p) for p, methods in _routes().items() for m in methods}
    assert PUBLIC <= known
    assert len(PRIVATE) == 19 and all(p.startswith(("/student/", "/auth/me"))
                                      for _, p in PRIVATE)


def _forged() -> dict[str, str]:
    now = int(time.time())
    claims = {"sub": "x", "exp": now + 3600, "iat": now}

    def part(data: dict) -> str:
        return base64.urlsafe_b64encode(json.dumps(data).encode()).decode().rstrip("=")

    return {
        "unsigned": f"{part({'alg': 'none'})}.{part(claims)}.",
        "other key": jwt.encode(claims, "k" * 40, algorithm="HS256"),
        "other algorithm": jwt.encode(claims, settings.session_secret, algorithm="HS512"),
        "unknown session": jwt.encode(claims, settings.session_secret, algorithm="HS256"),
        "no expiry": jwt.encode({"sub": "x"}, settings.session_secret, algorithm="HS256"),
        "garbage": "a.b.c",
        "empty": "",
    }


@pytest.mark.parametrize("kind", [None, *_forged()])
async def test_no_private_route_answers_without_a_real_session(portal, anon, kind):
    await _login(anon, B)  # somebody is signed in, but not the one who asks
    headers = {} if kind is None else {"Authorization": f"Bearer {_forged()[kind]}"}
    for method, path in PRIVATE:
        r = await anon.request(method, _address(path), headers=headers)
        assert r.status_code == 401, (path, r.text)
        assert B not in r.text


async def test_an_altered_or_expired_token_is_refused(portal, anon):
    token = (await _login(anon, A))["Authorization"].removeprefix("Bearer ")
    head, body, signature = token.split(".")
    claims = jwt.decode(token, options={"verify_signature": False})
    later = base64.urlsafe_b64encode(
        json.dumps(claims | {"exp": claims["exp"] + 9999}).encode()).decode().rstrip("=")
    past = jwt.encode(claims | {"exp": int(time.time()) - 1},
                      settings.session_secret, algorithm="HS256")
    for bad in (f"{head}.{later}.{signature}", f"{head}.{body}.", f"{head}.{body}", past):
        r = await anon.get("/auth/me", headers={"Authorization": f"Bearer {bad}"})
        assert r.status_code == 401


async def test_only_the_documented_methods_work(portal, anon):
    mine = await _login(anon, A)
    for path, allowed in _routes().items():
        for method in METHODS - allowed:
            r = await anon.request(method, _address(path), headers=mine)
            assert r.status_code == 405, (method, path)


@pytest.mark.parametrize("path", [
    "/admin", "/debug", "/metrics", "/docs", "/redoc", "/openapi.json", "/.env",
    "/student", "/student/", "/student/home/", "/STUDENT/HOME", "//student/home",
    f"/student/{B}", f"/student/home/{B}", "/student/../student/home", "/auth/sessions"])
async def test_there_is_nothing_beside_the_known_routes(portal, anon, path):
    r = await anon.get(path)
    assert r.status_code in (401, 404, 307) and B not in r.text


# --- A against B ------------------------------------------------------------

async def test_each_student_gets_their_own_records_on_every_route(portal, anon):
    a, b = await _login(anon, A), await _login(anon, B)
    answers = {}
    for who, headers, course in ((A, a, "11"), (B, b, "71")):
        for method, path in PRIVATE:
            r = await anon.request(method, _address(path, course=course), headers=headers)
            assert r.status_code == 200, (who, path, r.text)
            answers[who, path] = r.content
    for (who, path), body in answers.items():
        assert (B if who == A else A).encode() not in body, path
    assert b"-111" in answers[A, "/student/bill"] and b"-222" in answers[B, "/student/bill"]
    assert answers[A, "/student/avatar"].endswith(b"A")
    assert answers[B, "/student/avatar"].endswith(b"B")


@pytest.mark.parametrize("path", [
    "/student/marks/course", "/student/marks/details"])
@pytest.mark.parametrize("trimester", ["261", "253"])
async def test_a_cannot_open_bs_courses(portal, anon, path, trimester):
    a, b = await _login(anon, A), await _login(anon, B)
    course = {"261": "71", "253": "73"}[trimester]
    assert (await anon.get(_address(path, trimester, course), headers=b)).status_code == 200
    portal.accounts[B].method_payloads.clear()
    r = await anon.get(_address(path, trimester, course), headers=a)
    assert r.status_code == 404
    assert int(course) not in portal.asked_about()  # UCAM is not even asked


async def test_naming_b_in_a_request_changes_nothing(portal, anon):
    a = await _login(anon, A)
    await _login(anon, B)
    names = ("roll", "student_id", "studentId", "id", "user", "sub", "role", "admin")
    query = "&".join(f"{name}={B}" for name in names)
    claims = a | {f"X-{n}": B for n in ("User", "Roll", "Student-Id", "Forwarded-User")} | {
        "X-Original-URL": f"/student/{B}", "X-HTTP-Method-Override": "DELETE",
        "Cookie": f".ASPXAUTH={B}; roll={B}"}
    for method, path in PRIVATE:
        plain = await anon.request(method, _address(path), headers=a)
        address = _address(path)
        r = await anon.request(
            method, address + ("&" if "?" in address else "?") + query, headers=claims)
        assert r.status_code == 200 and r.content == plain.content, path
    assert B not in portal.asked_about()


@pytest.mark.parametrize("path", [
    "/student/home", "/student/bill", "/student/advising", "/student/course-history",
    "/student/class-times", "/student/faculty", "/student/marks", "/student/marks/course",
    "/student/marks/courses", "/student/marks/details", "/student/marks/trimesters"])
@pytest.mark.parametrize("visited", [False, True])
async def test_a_page_of_b_is_never_shown_to_a_even_if_ucam_sends_it(
        portal, anon, path, visited):
    """UCAM names the student on each page. One mix-up ends the session."""
    a = await _login(anon, A)
    await anon.get("/student/home", headers=a)  # the copy from the login
    if visited:
        await anon.get(_address(path), headers=a)
    faculty._cache.clear()  # public timetables, shared by all
    portal.mixed_up = True
    r = await anon.get(_address(path), headers=a)
    if r.status_code == 200:  # from what was read before, or marks of A's own course
        assert visited and path.startswith("/student/marks")
        assert not {"71", "72", "73"} & set(re.findall(r"\d+", r.text))
        return
    assert r.status_code == 409 and B not in r.text and "-222" not in r.text
    portal.mixed_up = False
    assert (await anon.get("/student/bill", headers=a)).status_code == 409


async def test_extra_fields_at_login_are_ignored(portal, anon):
    r = await anon.post("/auth/login", json={
        "student_id": A, "password": "pw", "roll": B, "role": "admin", "sub": B, "ttl": 9e9})
    assert r.status_code == 200 and r.json()["roll"] == A
    claims = jwt.decode(r.json()["token"], options={"verify_signature": False})
    assert claims.keys() == {"sub", "exp", "iat"}
    assert claims["exp"] - claims["iat"] == settings.session_ttl_minutes * 60


# --- sessions ---------------------------------------------------------------

async def test_a_logged_out_token_stays_dead_and_others_live_on(portal, anon):
    a, b, a_again = [await _login(anon, who) for who in (A, B, A)]
    assert len({h["Authorization"] for h in (a, b, a_again)}) == 3
    assert (await anon.post("/auth/logout", headers=a)).status_code == 204
    for _ in range(2):
        for method, path in PRIVATE:
            r = await anon.request(method, _address(path), headers=a)
            assert r.status_code == 401
    assert (await anon.get("/auth/me", headers=b)).json() == {"roll": B}
    assert (await anon.get("/auth/me", headers=a_again)).json() == {"roll": A}
    assert (await anon.post("/auth/logout", headers=a)).status_code == 204  # harmless


async def test_logging_in_and_out_while_answers_are_on_the_way(portal, anon):
    """Overlapping and out of order: an ended session never answers again, and nobody
    gets a word of the other's."""
    for account in portal.accounts.values():
        account.latency = 0.001
    pick = random.Random(5)
    others = {A: (B.encode(), b"-222"), B: (A.encode(), b"-111")}

    async def device(who: str, course: str) -> None:
        headers = await _login(anon, who)
        for _ in range(6):
            asked = [asyncio.create_task(anon.request(
                method, _address(path, course=course), headers=headers))
                for method, path in pick.sample(PRIVATE, 5)]
            await asyncio.sleep(pick.random() * 0.01)
            await anon.post("/auth/logout", headers=headers)
            for r in await asyncio.gather(*asked):
                assert r.status_code in (200, 401, 409), r.text
                assert not any(mark in r.content for mark in others[who])
            assert (await anon.get("/auth/me", headers=headers)).status_code == 401
            headers = await _login(anon, who)

    await asyncio.gather(*(device(*of) for of in ((A, "11"), (B, "71")) * 2))


async def test_switching_accounts_leaves_nothing_of_the_first(portal, anon):
    a = await _login(anon, A)
    for path in ("/student/home", "/student/bill", "/student/marks"):
        await anon.get(path, headers=a)
    await anon.post("/auth/logout", headers=a)
    b = await _login(anon, B)
    for method, path in PRIVATE:
        r = await anon.request(method, _address(path, course="71"), headers=b)
        assert r.status_code == 200 and A not in r.text and "-111" not in r.text
    assert len(session_store._sessions) == 1


# --- odd input --------------------------------------------------------------

ODD = [
    "' OR '1'='1", "1; DROP TABLE x", '{"$ne": null}', "<script>alert(1)</script>",
    "{{7*7}}", "${7*7}", "../../etc/passwd", "..\\..\\win.ini", "%2e%2e%2f", "11 ", " 11",
    "+11", "011", "-11", "11.0", "1e1", "0x0b", "١١", "¹¹", "11\r\nX-Injected: 1",
    "\x00", "null", "9" * 64, "a" * 65, "", "11,71", "[11]",
]


@pytest.mark.parametrize("value", ODD)
async def test_odd_values_are_refused_before_they_reach_ucam(portal, anon, value):
    a = await _login(anon, A)
    odd = quote(value, safe="")
    for address in (
        f"/student/marks/course?trimester=261&course={odd}",
        f"/student/marks/details?trimester=261&course={odd}",
        f"/student/marks/course?trimester={odd}&course=11",
        f"/student/marks/courses?trimester={odd}",
        f"/student/faculty/{odd or '-'}",
    ):
        r = await anon.get(address, headers=a)
        assert r.status_code in (404, 422), (address, r.status_code)
        assert "x-injected" not in r.headers
        assert r.headers["content-type"] == "application/json"
        assert r.headers["x-content-type-options"] == "nosniff"
    assert not {v for v in portal.asked_about() if v not in (A, B, "3 ", 118)}


async def test_repeated_parameters_open_nothing_of_b(portal, anon):
    a = await _login(anon, A)
    for query in ("course=11&course=71", "course=71&course=11"):
        await anon.get(f"/student/marks/course?trimester=261&{query}", headers=a)
    assert 71 not in portal.asked_about()


@pytest.mark.parametrize("body", [
    b"", b"null", b"[]", b"1", b'"x"', b"{", b"\xff\xfe", b"[" * 8000,
    b'{"student_id": "x"}', b'{"student_id": null, "password": "SECRET"}',
    b'{"student_id": ["x"], "password": "SECRET"}',
    b'{"student_id": {"$gt": ""}, "password": "SECRET"}',
    b'{"student_id": 112330000, "password": "SECRET"}',
    b'{"student_id": "x", "password": {"a": "SECRET"}}',
    b'{"student_id": "x", "password": "SECRET", "preload": "perhaps"}',
    b'{"student_id": "", "password": "SECRET"}',
    b'{"student_id": "x\\u0000y", "password": "SECRET"}',
    b'{"student_id": "x\\r\\ny", "password": "SECRET"}',
    '{"student_id": "٠١١٢", "password": "SECRET"}'.encode(),
])
async def test_a_malformed_login_is_refused_without_an_echo(portal, anon, body, caplog):
    r = await anon.post(
        "/auth/login", content=body, headers={"Content-Type": "application/json"})
    assert r.status_code in (400, 401, 422), r.status_code
    assert "SECRET" not in r.text + caplog.text
    assert not session_store._sessions


async def test_random_requests_never_break_the_server(portal, anon):
    """No answer is a server error, whatever is sent."""
    a, pick = await _login(anon, A), random.Random(7)
    letters = "aB0129'\"<>{}[]();:,./\\%&=?#$ \t\r\n\x00é٣😀"

    def text(most: int) -> str:
        return "".join(pick.choice(letters) for _ in range(pick.randrange(most)))

    for _ in range(600):
        method, path = pick.choice(PRIVATE + sorted(PUBLIC - {("GET", "/calendar/academic"), (
            "GET", "/calendar/notices/uiu")}))
        if path == "/auth/logout":
            continue
        address = path.replace("{teacher}", quote(text(20) or "x", safe=""))
        query = {pick.choice(["trimester", "course", "page", "roll"]): text(70)
                 for _ in range(3)}
        r = await anon.request(
            method, address, params=query, headers=a,
            content=text(200).encode() if method == "POST" else None)
        assert r.status_code < 500, (method, address, query, r.status_code)
        assert B not in r.text
