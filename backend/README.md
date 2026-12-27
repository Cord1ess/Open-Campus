# Open Campus server

The part between the app and UCAM. It signs in with the student's own account, passes on what
that student may see anyway, and keeps none of it. There is **no database**, and nothing about
a student is written to disk.

The code is public so that nobody has to take our word for that.

- [Check it yourself](#check-it-yourself)
- [What it offers the app](#what-it-offers-the-app)
- [Run it](#run-it), [settings](#settings-env) and [client addresses](#client-addresses)
- [Tests](#tests) and [dependencies](#dependencies)
- [Put it online](#deploy-to-render)

## Check it yourself

| What we say | Where to look |
|---|---|
| Your password is used once, to sign in, and never saved. | [`app/api/auth.py`](app/api/auth.py) |
| Your session, and the few things already read with it, are only in memory. They go when you log out, or after about an hour. | [`app/auth/session_store.py`](app/auth/session_store.py), [`tests/test_session_store.py`](tests/test_session_store.py) |
| There is no database. | [`requirements.in`](requirements.in) lists every package the server uses directly: none of them is one. |
| The log has no names, IDs, addresses, courses or marks. | [`app/core/private_logs.py`](app/core/private_logs.py), [`tests/test_private_logs.py`](tests/test_private_logs.py) |
| Nobody gets another student's data, not even with made-up requests. | [`tests/test_access_control.py`](tests/test_access_control.py), [`tests/test_isolation.py`](tests/test_isolation.py) |
| The token the app holds says nothing about you. | `create_session` in [`app/auth/session_store.py`](app/auth/session_store.py) |
| Teachers' timetables and exam routines stay in memory for a few hours. They are the same for every student. | [`app/core/ttl_cache.py`](app/core/ttl_cache.py), [`tests/test_faculty.py`](tests/test_faculty.py) |

What the app keeps on your device is in [app/README.md](../app/README.md#what-stays-on-the-device).

Code can show what this server does, but not that a server somewhere runs exactly this code. If
that matters to you, [run your own](#run-it): the app works with any address.

## What it offers the app

| Area | What for |
|---|---|
| `/auth` | Sign in, sign out |
| `/student` | The signed-in student's own courses, marks, attendance, bill and notices. Read only. |
| `/calendar` | UIU's public calendar and notices. No sign-in. |
| `/catalog` | The sections on offer, from a file in [`data/`](data). No sign-in. |
| `/transparency` | What the server keeps and what it doesn't, in plain words |
| `/health`, `/disclaimer` | Whether the server is awake, its version, and that this isn't an official app |

With `OC_DEBUG=true` the server lists every route at `/docs`.

If something can't be read, the app is told so and never gets an empty page instead: **409** means
sign in again, **502** that the source can't be reached, **404** an unknown trimester or course,
**413** a request that is too big and **429** too many requests, with `Retry-After`.

```
app/
  main.py     puts the server together
  api/        the routes above
  auth/       sessions and sign-in limits
  core/       log privacy, limits, security headers, memory for public data
  schemas/    the shape of the answers; the app has the same models
  ucam/       the student's own data
data/         the section list
tests/
```

## Run it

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

## Settings (`.env`)

| Var | Required | Default | Notes |
|-----|----------|---------|-------|
| `OC_SESSION_SECRET` | yes (prod) | dev placeholder | Random string that signs the app's tokens. Generate: `python -c "import secrets; print(secrets.token_urlsafe(48))"` |
| `OC_DEBUG` | no | `false` | `true` only for local dev — bypasses the prod-safety gate. Keep `false` anywhere shared. |
| `OC_SESSION_TTL_MINUTES` | no | `60` | App token lifetime. |
| `OC_PER_USER_MIN_INTERVAL_SECONDS` | no | `0.3` | Smallest gap between two requests for the same student. |
| `OC_TRUSTED_PROXY_HOPS` | no | `0` | Trusted proxies in front of the server; see [Client addresses](#client-addresses). |
| `OC_MAX_SESSIONS_PER_STUDENT` | no | `4` | Beyond this a student's oldest session is dropped. |
| `OC_MAX_SESSIONS` | no | `500` | The same limit across all students. |
| `OC_KEEP_AWAKE` | no | `true` | On Render, calls its own address so as not to fall asleep. |
| `OC_CORS_ORIGINS` | web only | `[]` | JSON list of allowed web origins. Never `"*"`. |

The app refuses to start in non-debug mode with the placeholder secret or a
short key (`require_production_safety` in `config.py`).

### Client addresses

Limits per visitor need the visitor's address. Behind a proxy that is in `X-Forwarded-For`, and
`OC_TRUSTED_PROXY_HOPS` says how many of its entries, counted from the right, come from proxies
you trust. With `0` the header is ignored and all visitors share one limit; with a number that is
too high, a visitor could pretend to be someone else. So don't guess it:

1. Restart the service with the variable unset.
2. Straight away open `/calendar/academic` on it in a browser.
3. In the logs, find `X-Forwarded-For has N entries`. It is written once per start and never
   contains an address.
4. Repeat from another network. If both runs agree, set `OC_TRUSTED_PROXY_HOPS` to N.

## Tests

```bash
.venv/Scripts/python -m mypy app
.venv/Scripts/python -m pytest
```

The tests run offline, against a made-up portal with made-up students.

## Dependencies

`requirements.in` and `requirements-dev.in` list the direct dependencies;
`requirements*.txt` are compiled from them with every transitive version and hash
pinned. To change one, edit the `.in` file and recompile both with
[uv](https://docs.astral.sh/uv/):

```bash
uv pip compile requirements.in --universal --python-version 3.12 --generate-hashes --no-annotate --custom-compile-command "see README.md" -o requirements.txt
uv pip compile requirements-dev.in --universal --python-version 3.12 --generate-hashes --no-annotate --custom-compile-command "see README.md" -o requirements-dev.txt
```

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

**What it can take.** Measured on one computer against a made-up portal, with a tenth of a
processor as on Render's free plan: about 1.5 students a second can open the app, each within
some 6 seconds. In a rush, those who would wait longer than 30 seconds are asked to try again.
500 signed-in students take about 180 MB of memory. The processor is the limit, so a plan with
more of it helps first.

Runs as a single process (sessions + rate-limit are in-memory). For multiple
instances, move `session_store` and `rate_limit` to Redis.
