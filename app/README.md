# Open Campus app

The Flutter app for Android and the web. What it does is in the [main README](../README.md); the
server it talks to is in [backend/README.md](../backend/README.md).

- [What stays on the device](#what-stays-on-the-device)
- [Set up](#set-up), [run](#run), [check](#check) and [build](#build)
- [Layout](#layout)

## What stays on the device

| | On a phone | In a browser |
|---|---|---|
| **Your password** | Never saved | Never saved |
| **Your pages** | The last view, so that the app opens at once | In memory only, gone with the tab |
| **Your session** | In Android's secure storage | In the tab: a reload keeps it, closing the tab ends it |
| **Left alone** | Nothing happens, but a session ends after about an hour anyway | Signed out after 15 minutes |
| **Logging out** | Deletes all of the above | Deletes all of the above |

A page shows its saved copy first and then a fresh one. If the fresh one can't be had, the saved
copy stays, with its age.

What may stay after logging out says nothing about you: the theme, that you have seen the welcome
screens, and UIU's public calendar and section list.

To check it yourself:

| What we say | Where to look |
|---|---|
| The password is not saved, and one saved by an old version is deleted. | [`token_storage.dart`](lib/core/auth/token_storage.dart), [`auth_session_test.dart`](test/auth_session_test.dart) |
| A browser keeps your pages in memory only. | [`key_value_store.dart`](lib/core/cache/key_value_store.dart) |
| Saved pages belong to one student, and logging out deletes them. | [`local_cache.dart`](lib/core/cache/local_cache.dart), [`auth_session_test.dart`](test/auth_session_test.dart) |
| A closed tab that is opened again is signed out. | [`boot.js`](web/boot.js) |
| 15 minutes without use sign you out in a browser. | [`idle_sign_out.dart`](lib/features/auth/idle_sign_out.dart), [`idle_sign_out_test.dart`](test/idle_sign_out_test.dart) |
| Your data is requested from one server only. | [`api_config.dart`](lib/core/api/api_config.dart) |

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
