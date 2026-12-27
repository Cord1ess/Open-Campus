# Open Campus app

The Flutter client for Android and the web. See the [main README](../README.md) for
what the app does and how it fits with the backend.

## Set up

Install Flutter 3.47.8 (the version CI uses) into a folder without spaces, then:

```bash
cd app
flutter pub get
```

## Run

```bash
flutter run -d chrome --web-port=5000                              # hosted backend
flutter run -d chrome --web-port=5000 --dart-define=OC_LOCAL=true  # local backend
```

The local backend must be running (see [backend/README.md](../backend/README.md)) and
must list `http://localhost:5000` in `OC_CORS_ORIGINS`, which is why the port is
fixed. Any other backend: `--dart-define=OC_API_BASE=https://your-host`.

## Check

```bash
flutter analyze
flutter test
```

`test/visual_capture.dart` can also write screenshots of the main pages; the
comment at its top says how.

## Build

```bash
flutter build web --wasm --release --no-web-resources-cdn --base-href "/Open-Campus/"
python web_build/finish_web_build.py  # add --api https://your-host if you changed it
```

The second command adds the security policy and `sw.js`, a service worker that keeps the
app's own files (never the server's answers) on the device. A visitor gets a new version
on the first visit after it was downloaded in the background.

Pushing to `main` does this and publishes the result to GitHub Pages.

## Layout

```
lib/
  core/        API client, session, on-device cache, notifications, theme, shared rules
  features/    one folder per area: home, schedule, courses, finance, plan, ...
  shared/      widgets used by several features
assets/fonts/  the bundled fonts and where they come from
assets/brand/  logo source files (the app draws them from shared/brand_paths.dart)
web/           the page that loads the app, and its boot screen
```

## Where data comes from

A page shows its saved copy from the device first, then fetches a live one through
the backend. If the live fetch fails, the saved copy stays on screen with its age.
Logging out removes everything saved for that student from the device. In a browser it
is kept in memory only. The session is in sessionStorage, so that it survives a reload;
`web/boot.js` empties that when a closed tab is reopened, and 15 minutes without any use
log the student out (`features/auth/idle_sign_out.dart`).
