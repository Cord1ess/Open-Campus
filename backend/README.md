# Open Campus — Backend

A **stateless** FastAPI proxy that logs into UCAM on a student's behalf and
normalizes its responses to clean JSON. It stores nothing — no database, no copy
of student data; every response is fetched live and forgotten. (Teachers' timetables
and exam routines, the same for every student, stay in memory for a few hours.) The UCAM password is used
once at login and never stored.

## Run locally

```bash
cd backend
python -m venv .venv
.venv/Scripts/python -m pip install --require-hashes -r requirements-dev.txt    # Windows
# source .venv/bin/activate && pip install --require-hashes -r requirements-dev.txt   # macOS/Linux

cp .env.example .env        # then set OC_SESSION_SECRET (see below), or OC_DEBUG=true
uvicorn app.main:app --reload
```

With `OC_DEBUG=true`, http://127.0.0.1:8000/docs has the interactive API. It is not
served otherwise.

### Configuration (`.env`)

| Var | Required | Default | Notes |
|-----|----------|---------|-------|
| `OC_SESSION_SECRET` | yes (prod) | dev placeholder | Random string signing our JWTs. Generate: `python -c "import secrets; print(secrets.token_urlsafe(48))"` |
| `OC_DEBUG` | no | `false` | `true` only for local dev — bypasses the prod-safety gate. Keep `false` anywhere shared. |
| `OC_SESSION_TTL_MINUTES` | no | `60` | App token lifetime. |
| `OC_PER_USER_MIN_INTERVAL_SECONDS` | no | `0.3` | Min spacing between a session's UCAM requests. |
| `OC_TRUSTED_PROXY_HOPS` | no | `0` | Trusted proxies in front of the server; see [Client addresses](#client-addresses). |
| `OC_MAX_SESSIONS_PER_STUDENT` | no | `4` | Beyond this a student's oldest session is dropped. |
| `OC_MAX_SESSIONS` | no | `500` | The same limit across all students. |
| `OC_KEEP_AWAKE` | no | `true` | On Render, calls its own address so as not to fall asleep. |
| `OC_CORS_ORIGINS` | web only | `[]` | JSON list of allowed web origins. Never `"*"`. |

The app refuses to start in non-debug mode with the placeholder secret or a
short key (`require_production_safety` in `config.py`).

### Client addresses

Per-address rate limits need the visitor's address, which behind a proxy is only in
`X-Forwarded-For`. Visitors can put anything in that header, but each proxy appends
the address it saw, so `OC_TRUSTED_PROXY_HOPS=N` reads the Nth entry from the right.
With `0` the header is ignored and everyone behind the proxy shares one allowance, so
the public catalogue and calendar then allow 1200 requests a minute in total instead of
60 per address, wrong passwords are only limited per student ID, and one visitor alone
can fill the queue of logins, so that nobody else gets in. With a number that is too
high, visitors can forge their address. Don't guess it:

1. Restart the service with the variable unset.
2. Straight away open `/calendar/academic` on it in a browser.
3. In the logs, find `X-Forwarded-For has N entries`. It is written once per start, for
   the first rate-limited request, and never contains an address. A browser sends no
   such header itself, so all N entries come from the proxies.
4. Repeat from another network. If both runs agree, set `OC_TRUSTED_PROXY_HOPS` to N.

### Dependencies

`requirements.in` and `requirements-dev.in` list the direct dependencies;
`requirements*.txt` are compiled from them with every transitive version and hash
pinned. To change one, edit the `.in` file and recompile both with
[uv](https://docs.astral.sh/uv/):

```bash
uv pip compile requirements.in --universal --python-version 3.12 --generate-hashes --no-annotate --custom-compile-command "see README.md" -o requirements.txt
uv pip compile requirements-dev.in --universal --python-version 3.12 --generate-hashes --no-annotate --custom-compile-command "see README.md" -o requirements-dev.txt
```

## API

| Method | Path | Purpose |
|--------|------|---------|
| POST | `/auth/prepare` | Someone is at the login screen: fetches UCAM's empty login page ahead of time. Used by one login, dropped after 80 s. |
| POST | `/auth/login` | UCAM login → our JWT + roll. Password never stored. With `"preload": true` it also returns the home data and starts reading the rest of the dashboard. 5 wrong passwords in 5 minutes block that student ID; 100 block the address, once `OC_TRUSTED_PROXY_HOPS` is set. |
| POST | `/auth/logout` | Drop the in-memory UCAM session. |
| GET | `/auth/me` | Current student's roll. |
| GET | `/student/home` | Profile + term + CGPA + balance + advisor + routine. |
| GET | `/student/results` | Per-semester GPA + CGPA. |
| GET | `/student/attendance` | Per-course attendance. |
| GET | `/student/bill` | Fees, payments, waivers, dues. |
| GET | `/student/course-history` | All courses, grades, credits. |
| GET | `/student/advising` | Pre-advising data. |
| GET | `/student/marks` | Trimesters that have item-wise marks, and the courses of the latest. |
| GET | `/student/marks/trimesters` | Only the trimesters (for older apps). |
| GET | `/student/marks/courses?trimester=` | A trimester's courses. |
| GET | `/student/marks/course?trimester=&course=` | One course's item-wise marks (`null` if none yet). |
| GET | `/student/marks/details?trimester=&course=` | One course's rank and class average, attendance dates, class times and teacher. |
| GET | `/student/faculty` | This trimester's teachers (shared between students, 6 h). |
| GET | `/student/faculty/{id}` | A teacher's week: classes, counselling and office hours with rooms (shared, 1 h). |
| GET | `/student/exam-routine` | Published exam routine links. |
| GET | `/student/exam-slots` | The exam day and slot of each course, read from those Google sheets (shared between students, 3 h). A sheet that isn't understood completely has no `courses`. |
| GET | `/student/notices` | The student's UCAM notices. |
| GET | `/student/avatar` | Profile photo (proxied with the session). |
| GET | `/calendar/academic` | UIU's public academic calendar (cached 6 h, no login). |
| GET | `/calendar/notices/uiu?page=` | UIU's public notice board (pages 1–500, cached 15 min, no login). |
| GET | `/catalog/sections` | Shared section catalog (static file, gzip + ETag, no login). |
| GET | `/transparency` | What the server does / doesn't store. |
| GET | `/health`, `/disclaimer` | Meta. The app calls `/disclaimer` to see whether the server is awake, since ad blockers stop `/health` on Render's addresses. |

All student data is live. Data routes return **409** when the UCAM session has
expired, so the app shows a gentle "tap to re-login" prompt instead of a hard logout,
and **502** when the portal is unreachable or answers with something unusable; neither
is ever reported as an empty 200. An unknown trimester or course is **404**, a request
body over 16 KB **413**, and a rate limit **429** with `Retry-After`.

Requests to UCAM can only go to its own host over https, on every redirect too, and
response sizes are capped (`ucam/http.py`). The exam routines are read from Google Sheets
by a client of their own that reaches nothing else and carries nothing of a student.

## Layout

```
app/
  main.py            app wiring: routers, error handlers, middleware, lifespan
  api/               routes; errors.py maps UCAM failures to 404/409/502
  auth/              JWT <-> live session store, rate limiting, login_guard.py
  core/              TTL cache for public data; keep_awake.py; private_logs.py: keeps student
                     data out of the log; middleware.py: body limit, error answers, security
                     headers, compression
  schemas/           response models (a contract with the Flutter app's models)
  ucam/
    session.py       a student's UCAM session; ucam_request(), the one paced and
                     expiry-checked path for every authenticated request
    login.py         the async-postback login, and its form prepared ahead of time
    head_start.py    reads the dashboard right after a login; kept in the session for
                     30 s at most and handed out once
    navigator.py     finds a page's tokenized URL through UCAM's menu
    page_methods.py  JSON PageMethods
    postback.py      WebForms postbacks
    html.py          page-reading helpers
    http.py          httpx clients, https/host restriction, size cap
    endpoints/       one module per page: fetch + parse
data/                the committed section catalog
tests/               fake_ucam.py is an in-process portal the route tests run against
```

Requests on one session are serialized and spaced by
`OC_PER_USER_MIN_INTERVAL_SECONDS`, so each extra UCAM call costs the student that
wait plus UCAM's own answering time. The connection to UCAM stays open for 90 seconds,
because opening one takes about a second. `tests/test_upstream_calls.py` pins how many calls each endpoint makes.

## Tests

```bash
.venv/Scripts/python -m pytest        # offline; no live UCAM needed
```

Parsing tests use the JSON/HTML shapes seen on UCAM, and route tests run the whole
app against a fake portal, including dead sessions and outages.

## Deploy to Render

This folder is Render-ready (Docker, honors `$PORT`, `/health` check).

**Option A — Blueprint (one click).** In Render: **New → Blueprint**, select this
repo. It reads [`render.yaml`](render.yaml), builds from the Dockerfile, and
generates `OC_SESSION_SECRET` automatically. Set `OC_CORS_ORIGINS` if you ship a
web build.

**Option B — manual web service.**
1. **New → Web Service**, connect the repo.
2. **Root Directory:** `backend`  ·  **Runtime:** Docker (uses `Dockerfile`).
3. Environment variables:
   - `OC_SESSION_SECRET` — a fresh 48-byte secret
   - `OC_DEBUG=false`
   - `OC_CORS_ORIGINS=["https://<your-web-origin>"]` (omit for native-only)
   - `OC_TRUSTED_PROXY_HOPS`, once [confirmed](#client-addresses)
4. **Health check path:** `/health`.
5. **Auto-Deploy:** *On Commit*. The website is only published once `/health` names the
   version in `app/main.py`, so with *After CI Checks Pass* the two would wait for each
   other and the website would go live first. `main` only takes commits whose tests have
   passed on the `next` branch, so nothing untested is deployed. Deploy.

After deploy, confirm `https://<your-service>.onrender.com/health` returns
`{"status":"ok","version":"…"}`. That URL is what the app is built against
(`--dart-define=OC_API_BASE=…`).

> Free-tier services sleep after 15 minutes without a request, and Render may then refuse
> to wake them for minutes. So on Render the server calls its own public address every 10
> minutes. Running all month takes 744 of the 750 free hours an account has; if other
> free services share them, set `OC_KEEP_AWAKE=false`. For when it was stopped anyway,
> there are the "Keep backend warm" workflow and the app itself, which wakes the server as
> soon as it opens and holds its other requests until it answers.

Runs as a single process (sessions + rate-limit are in-memory). For multiple
instances, move `session_store` and `rate_limit` to Redis.
