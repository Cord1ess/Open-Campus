<div align="center">

# Open Campus

### A fast, private, open-source companion app for UIU's UCAM student portal

View your results, CGPA, attendance, bills, class routine, notices and more.
Your data. Your credentials. Nothing stored on our servers.

**Version 0.5.0 Beta** &nbsp;|&nbsp; Open for testing. Feedback and bug reports are very welcome.

<br />

[![Deploy Web](https://github.com/Cord1ess/Open-Campus/actions/workflows/deploy-web.yml/badge.svg)](https://github.com/Cord1ess/Open-Campus/actions/workflows/deploy-web.yml)
[![Tests](https://github.com/Cord1ess/Open-Campus/actions/workflows/test.yml/badge.svg)](https://github.com/Cord1ess/Open-Campus/actions/workflows/test.yml)
[![Backend Uptime](https://github.com/Cord1ess/Open-Campus/actions/workflows/keepalive.yml/badge.svg)](https://github.com/Cord1ess/Open-Campus/actions/workflows/keepalive.yml)

[![Flutter](https://img.shields.io/badge/Flutter-3.5%2B-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.5%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.168-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com)
[![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)](https://www.python.org)

[![Version](https://img.shields.io/badge/version-0.5.0%20Beta-orange)](https://github.com/Cord1ess/Open-Campus/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Last Commit](https://img.shields.io/github/last-commit/Cord1ess/Open-Campus?color=orange)](https://github.com/Cord1ess/Open-Campus/commits/main)
[![Repo Size](https://img.shields.io/github/repo-size/Cord1ess/Open-Campus?color=orange)](https://github.com/Cord1ess/Open-Campus)
[![Top Language](https://img.shields.io/github/languages/top/Cord1ess/Open-Campus?color=orange)](https://github.com/Cord1ess/Open-Campus)
[![Stars](https://img.shields.io/github/stars/Cord1ess/Open-Campus?style=social)](https://github.com/Cord1ess/Open-Campus/stargazers)

<br />

[**Live Web App**](https://cord1ess.github.io/Open-Campus/) &nbsp;|&nbsp;
[**Report a Bug**](https://github.com/Cord1ess/Open-Campus/issues) &nbsp;|&nbsp;
[**Request a Feature**](https://github.com/Cord1ess/Open-Campus/issues)

</div>

---

## Table of Contents

- [About](#about)
- [Why Open Campus](#why-open-campus)
- [Privacy First](#privacy-first)
- [Features](#features)
- [How It Works](#how-it-works)
- [Architecture](#architecture)
- [Tech Stack](#tech-stack)
- [Repository Layout](#repository-layout)
- [Getting Started](#getting-started)
- [Configuration](#configuration)
- [Testing](#testing)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [Disclaimer](#disclaimer)
- [License](#license)

---

## About

**Open Campus** is an independent, unofficial companion app for **UCAM**, the
student portal of United International University (UIU). UCAM is a server-driven
ASP.NET Web Forms site with no public API, so it is functional but slow to
navigate on a phone. Open Campus wraps it in a clean, fast, modern interface that
runs on **Android and the web**, built entirely with Flutter.

You sign in with **your own** UCAM ID and password and see **only your own**
academic data, exactly what you can already see when you log into UCAM yourself.
There is no separate account to create and no third party in the middle who keeps
a copy of your records.

> The single most important design decision: **the server stores nothing.** No
> database, no student records, no saved passwords. Everything is fetched live
> from your own UCAM session and forgotten the moment it is shown to you.

---

## Why Open Campus

| The problem | The Open Campus answer |
|-------------|------------------------|
| UCAM has no mobile app and is slow to navigate on a phone | A native-feeling Flutter app for Android and web |
| Raw data with no insight (just numbers on a page) | Charts, trends, GPA projections, attendance risk, tuition and installment breakdowns |
| Third-party "portal" apps often hoard credentials and data | Stateless by design: password discarded after login, nothing stored server side |
| Closed-source tools you have to trust blindly | Fully open source, MIT licensed, auditable end to end |

---

## Privacy First

Open Campus is built to hold **as little as possible, for as short as possible**.

| Guarantee | How it is enforced |
|-----------|--------------------|
| Our server never stores your password | It is used once to log into UCAM, then discarded. Only the UCAM session cookie is held in memory, until you log out or for about an hour. |
| The app never saves it either | When your session ends you type it again. Your phone's or browser's own password manager can fill it in for you. |
| No database, no student records | The backend is stateless. There is no persistence layer of any kind for user data. |
| Nothing is written to disk | Pages are read from your own UCAM session. The little the server reuses, such as marks already read, stays in memory with that session and goes when it ends. Only the teachers' timetables, which are the same for every student, are kept in memory for everyone, for a few hours. |
| You see only your own data | Every request goes through your own UCAM session. The backend never trusts a client-supplied identity, it reads your ID from the authenticated page itself. |
| On-device cache, cleared on logout | The app keeps your last view on your own device only, so it launches instantly. Logging out wipes it, and in a browser so does closing the tab. |
| Good-citizen behaviour toward UCAM | Humane request pacing and login rate limiting, so the proxy never floods the university's servers. |

A transparency endpoint (`GET /transparency`) states, in plain language, exactly
what the server does and does not keep, and the app surfaces it to you in the UI.

---

## Features

**Schedule**

- Your week on a calendar, with the class that is on now, your breaks and calendar (.ics) export
- Teachers' counselling hours laid over your own classes, and a list of the times you can both make
- Every teacher's week: classes, office hours and counselling
- Academic calendar by month, exam schedules and UIU notices

**Courses**

- One page per course: marks so far, the grade they lead to, and what each grade still takes
- Rank, class average, attendance by date and the exact UIU deduction rules
- Every trimester with its courses, grades, GPA and running CGPA

**Finance**

- How much to pay by the next date, after what you already paid (UIU's 40 / 70 / 100 % rule), and how the fees add up
- Full statement, organized by trimester

**Plan**

- Schedule planner: put sections on a calendar, see clashes, or let it suggest weeks around your wishes
- GPA planner that starts from your marks so far: the CGPA this trimester leads to, what a goal takes, and the retakes that help most
- Tuition estimate for the courses you chose in pre-advising, at your own price per credit, with retakes and waivers

**Experience**

- Material 3 Expressive interface with contrast-checked colours, light / dark / AMOLED themes and custom accents
- Instant launch via on-device caching
- Made for phones, tablets and desktops, each with its own layout
- On-device reminders for calendar events and installment deadlines

---

## How It Works

```
  You open the app
        |
        v
  Instantly renders your last view from the on-device cache
  (so launch is never a blank screen)
        |
        v
  In the background, calls the Open Campus backend
        |
        v
  Backend uses your live UCAM session to fetch data
  (or replies "session expired" so the app can prompt a gentle re-login)
        |
        v
  UCAM pages and JSON endpoints are normalized into clean JSON
        |
        v
  App updates the UI and refreshes the on-device cache
        |
        v
  Server forgets the session on logout or after about an hour. Nothing is persisted.
```

The brittle coupling to UCAM's markup lives entirely in one backend module, so if
the university changes its portal, it is a single backend redeploy and installed
apps keep working off cache in the meantime.

---

## Architecture

```
  Flutter app  --- HTTPS / JSON --->  Open Campus backend  --- live fetch --->  UCAM
 (Android / web)                     (FastAPI, stateless,                     (UIU portal)
   |                                  logs in, normalizes,
   |                                  returns JSON, stores nothing)
   +-- caches the last view on YOUR device only (cleared on logout)
```

- **Stateless proxy.** The backend logs into UCAM on your behalf, holds the
  session in memory until you log out or for about an hour, and returns clean JSON.
  It has no database and writes none of your data to disk.
- **Own-credentials, own-data.** Your trusted identity (roll) is read from the
  authenticated UCAM landing page, never from client input, so you can only ever
  see your own records.
- **Session model.** The app holds a short-lived signed token; if the upstream
  UCAM session expires, data routes return `409` so the app shows a soft
  "tap to re-login" prompt instead of a hard logout.

---

## Tech Stack

| Layer | Technology |
|-------|------------|
| Frontend | Flutter, Dart, Riverpod, dio, fl_chart |
| Design | Material 3 Expressive, custom design tokens (Google Sans Flex, semantic colour palette, shared components) |
| Backend | Python, FastAPI, httpx, selectolax |
| Auth | Signed app token (JWT), in-memory UCAM session, no server-side password storage |
| Storage | None server side. On Android an on-device cache (shared_preferences) and the token in secure storage; in a browser both last only as long as the tab |
| Web renderer | WebAssembly (skwasm) with a dart2js / CanvasKit fallback |
| Hosting | GitHub Pages (web), Docker-portable backend (free tier or a small VPS) |
| CI/CD | GitHub Actions (test gate, web deploy, backend keep-alive) |

---

## Repository Layout

```
Open-Campus/
├── app/          Flutter client (Android + responsive web)
│   ├── lib/
│   │   ├── core/         API client, auth, cache, theme, notifications, domain math
│   │   ├── features/     home, schedule, courses, finance, plan, profile, ...
│   │   └── shared/       design-system widgets (calendars, lists, charts, ...)
│   └── test/     unit and model tests
├── backend/      FastAPI proxy (stateless, no database)
│   ├── app/
│   │   ├── api/          auth, student, calendar, transparency routes
│   │   ├── auth/         session store, rate limiting, dependencies
│   │   ├── core/         caching and response compression
│   │   ├── ucam/         UCAM login + page/endpoint parsers (the brittle coupling)
│   │   └── schemas/      Pydantic response models
│   └── tests/    offline route, parsing and security tests against a fake portal
├── tools/        beta_check.py (scan for personal data), finish_web_build.py (web security policy, offline worker),
│                 deep_capture.py (read-only capture of the portal with your own login)
└── .github/      CI workflows (test, deploy-web, keepalive)
```

---

## Getting Started

### Backend

```bash
cd backend
python -m venv .venv
.venv/Scripts/python -m pip install -r requirements-dev.txt   # Windows
# source .venv/bin/activate && pip install -r requirements-dev.txt   # macOS / Linux

cp .env.example .env        # then set OC_SESSION_SECRET (see Configuration)
uvicorn app.main:app --reload
```

With `OC_DEBUG=true`, `http://127.0.0.1:8000/docs` serves the interactive API. The backend is
Docker-ready and honors `$PORT`, so it deploys to Render, Fly, or any container
host unchanged. See [backend/README.md](backend/README.md) for the Render blueprint.

### App

```bash
cd app
flutter pub get

# Run against the hosted backend (default), or add --dart-define=OC_LOCAL=true
# to point at a local uvicorn instance.
flutter run

# Build the web app
flutter build web --wasm --release --dart-define=OC_API_BASE=https://<your-host>
python ../tools/finish_web_build.py --api https://<your-host>

# Build Android APKs, one per processor type (each about a third of a combined one)
flutter build apk --release --split-per-abi --dart-define=OC_API_BASE=https://<your-host>
```

A release APK needs a signing key described in `app/android/key.properties`; without one
the build stops. To try one locally, set `ORG_GRADLE_PROJECT_allowDebugSigning=true`.

Run `python tools/beta_check.py --release` before any distributable build. It fails
if personal data, captures or HAR files are present in the tree. The comment at its
top explains how to list your own identifiers for it without publishing them.

---

## Configuration

Backend settings are environment driven (prefix `OC_`). Copy `.env.example` to
`.env` and never commit the real file.

| Variable | Required | Default | Notes |
|----------|----------|---------|-------|
| `OC_SESSION_SECRET` | Yes (prod) | dev placeholder | Signs the app token. Generate with `python -c "import secrets; print(secrets.token_urlsafe(48))"`. The server refuses to start in non-debug mode with the placeholder. |
| `OC_SESSION_TTL_MINUTES` | No | `60` | App token lifetime. |
| `OC_PER_USER_MIN_INTERVAL_SECONDS` | No | `0.3` | Minimum spacing between a session's UCAM requests. |
| `OC_TRUSTED_PROXY_HOPS` | No | `0` | How many trusted proxies stand in front of the server, for per-visitor limits. Confirm it as described in [backend/README.md](backend/README.md). |
| `OC_CORS_ORIGINS` | Web only | `[]` | JSON list of allowed web origins. Never `"*"`. |
| `OC_DEBUG` | No | `false` | Local dev only. Bypasses the production-safety gate. |

The app resolves its backend URL in this order: `--dart-define=OC_API_BASE`, then
`--dart-define=OC_LOCAL=true` (local dev), then the hosted default.

---

## Testing

```bash
# Backend (offline, no live UCAM needed)
cd backend && python -m pytest

# App (static analysis + unit/model tests)
cd app && flutter analyze && flutter test
```

Parsing tests use the JSON and HTML shapes seen on UCAM, and route tests run the
whole backend against a fake portal, including expired sessions and outages. Security
tests lock down the host pinning, session-expiry mapping and rate limiting. Both suites run in CI on every push and pull request, and the
web deploy is gated on them passing.

---

## Roadmap

- [x] Live results, attendance, CGPA, bills, notices, course history
- [x] Class routine with countdown and calendar export
- [x] GPA and tuition calculators with projections
- [x] Web build on GitHub Pages, Android APK
- [x] Stateless backend with on-device caching
- [ ] iOS build (App Store)
- [ ] Opt-in push notifications (v2)
- [ ] Broader widget and integration test coverage

---

## Contributing

Contributions are welcome. The recommended flow:

1. Open an issue describing the change or bug.
2. Fork the repo and create a feature branch.
3. Keep the backend stateless and the privacy guarantees intact.
4. Ensure `flutter analyze`, `flutter test`, and `pytest` all pass.
5. Open a pull request.

The UCAM coupling is intentionally isolated in `backend/app/ucam/`, so most portal
changes are a localized fix there.

---

## Disclaimer

Open Campus is an independent, unofficial, open-source project. It is **not
affiliated with, endorsed by, or connected to** United International University
(UIU) or Edusoft Consultants Ltd., the vendor of UCAM. All related marks belong to
their respective owners.

The app accesses only the data a student can already see in their own UCAM
account, using that student's own credentials. It uses no UIU or Edusoft branding
or assets.

---

## License

Released under the [MIT License](LICENSE). The disclaimer above applies
regardless of license.

<div align="center">
<br />
Built for students, by students. If Open Campus helps you, consider giving it a star.
</div>
