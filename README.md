<div align="center">

<img src="app/assets/brand/open_campus_icon.svg" alt="" width="84">

# Open Campus

**A faster, clearer way to use UCAM.**<br>
Classes, marks, fees and GPA for UIU students, on your phone and on the web.

[**Open the app**](https://cord1ess.github.io/Open-Campus/) &nbsp;·&nbsp;
[What's new in 2.7](#whats-new-in-27) &nbsp;·&nbsp;
[Privacy](#privacy) &nbsp;·&nbsp;
[Report a problem](https://github.com/Cord1ess/Open-Campus/issues/new?template=problem.yml)

[![Version 2.7](https://img.shields.io/badge/version-2.7-F57F20)](#whats-new-in-27)
[![Tests](https://github.com/Cord1ess/Open-Campus/actions/workflows/test.yml/badge.svg)](https://github.com/Cord1ess/Open-Campus/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-555)](LICENSE)

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/images/phone-dark.webp">
  <img src=".github/images/phone-light.webp" alt="Four screens on a phone: today's classes, the week, a course with its marks, and the next payment">
</picture>

</div>

UCAM is the student portal of United International University. It has everything, but it is
slow and hard to use on a phone. Open Campus signs in to it with **your own** ID and password
and shows the same information clearly, with the maths already done.

It is free, open source and made by students. It is **not** an official UIU app.

## What it does

| | |
|---|---|
| **Home** | The class that is on now or next, today's classes, and what needs your attention: a payment, a course running out of absences. It also lists what changed in UCAM: new absences, results, class times, payments. |
| **Schedule** | Your week with course name, section and room, the final-year project included. UIU's dates and exams. Pick a teacher to see when their counselling hours fit between your classes. |
| **Courses** | One page per course: marks so far, the grade they lead to and what each grade still takes, your rank, and every absence with what it costs. After the mid-term, **Withdraw or stay** compares passing, failing and leaving: GPA, CGPA and money. |
| **Finance** | How much to pay, and by when. It follows UIU's 40 / 70 / 100 % dates and takes off what you already paid. |
| **Plan** | **Next trimester:** pick from the courses on offer and see credits, cost, exam clashes and missing prerequisites.<br>**GPA planner:** where your CGPA is heading, from low to high, what your goal takes, what retakes add and cost, and up to three plans side by side.<br>**What shaped your CGPA:** what each course, subject, trimester and retake did to it.<br>**Scholarship:** this trimester against the 3.50 GPA and 9 credits of UIU's merit scholarship, and your past ones.<br>**Degree map:** what is done, what is open to you next and what waits for other courses, with electives and majors. For CSE, EEE, Civil Engineering, Data Science, BBA, BBA in AIS, Economics and English.<br>**Tuition estimate:** next trimester, or everything until you graduate, at your own price per credit, with retakes and your waiver.<br>**Schedule planner:** try out sections, see clashes, or let it suggest a week. |

You don't type your grades or fees in. They come from UCAM.

<div align="center">
<br>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/images/desktop-dark.webp">
  <img src=".github/images/desktop-light.webp" alt="The Courses section on a computer: the list of courses beside the open course" width="860">
</picture>
<br><br>
<sub>The student, marks and amounts in these pictures are made up.</sub>
</div>

## Get it

**On the web:** open [cord1ess.github.io/Open-Campus](https://cord1ess.github.io/Open-Campus/).
In your browser's menu, "Add to Home screen" or "Install" makes it open like an app.

**On Android:** there is no ready-made download yet. You can [build it yourself](#run-it-yourself).

If the server had to restart, the first sign-in can take a minute or two.

## What's new in 2.7

- **Degree map for eight programmes:** besides CSE now also EEE, Civil Engineering, Data Science,
  BBA, BBA in AIS, Economics and English.
- **Class times that follow UIU's calendar:** a Thursday that runs Saturday's classes shows those,
  and days without classes and exam days don't show the usual ones.
- **Room for more students at once:** up to 60 on one campus Wi-Fi can sign in at the same moment,
  twice as many as before, and signing in is quicker while UCAM is slow.
- **Report a problem** from the app's settings.
- **A picture and a description** when you share the app's link.

<details>
<summary><b>What was new in 2.6</b></summary>
<br>

- **What's new on Home:** absences, results, class times, bills and notices that changed since your
  last visit on a phone, or since you opened the page in a browser.
- **Scholarship:** how this trimester and the earlier ones stand against UIU's merit scholarship.
- **Withdraw or stay:** from the mid-term to the last day to withdraw, a running course shows what
  passing, failing and withdrawing mean for your GPA, your money and the courses after it.
- **The app's own icon on Android,** also for reminders.

</details>

<details>
<summary><b>What was new in 2.5</b></summary>
<br>

- **Next trimester on one page:** the courses on offer with their cost, exam clashes and missing
  prerequisites. Exam times come from UIU's published routines.
- **A GPA planner that looks ahead:** where your CGPA is heading, what retakes add and cost, and
  up to three plans side by side.
- **What shaped your CGPA:** what each course, subject, trimester and retake did to it.
- **Degree map:** what is done, what is open next and what waits, for all three CSE curricula.
- **The cost until graduation** at your own price, pace and waiver.
- **New welcome and sign-in screens** for phones and computers.

</details>

<details>
<summary><b>What was new in 2.0</b></summary>
<br>

- **New design** with five sections, made for phones and computers alike, in light, dark and black.
- **A real calendar** with course names, sections and rooms. The final-year project is on it too.
- **Finance that answers the question:** the amount to pay by the next date, and how it adds up.
- **GPA planner and tuition estimate** that start from your own UCAM data.
- **One page per course** for marks, rank, attendance and teacher.
- **Teachers' counselling hours** compared with your own week.
- **Faster:** the app opens from your device, and the server reads your pages ahead of time.
- **Safer:** the app can't save your UCAM password any more. In a browser, your data goes when you
  close the tab or leave it alone for 15 minutes. Nothing of one student is left for the next on a
  shared device.

</details>

## Privacy

| | |
|---|---|
| **Your password** | Sent to our server once, to sign in to UCAM, and then dropped. Neither the server nor the app saves it. |
| **Your data** | Read from UCAM when you ask for it. The server has no database and writes none of it to disk. |
| **Your session** | Kept in the server's memory until you log out, or for about an hour. |
| **On your device** | On a phone, the last view of your pages, so that the app opens at once. Logging out deletes it. A browser saves none of them; there, closing the tab or 15 minutes without using it also sign you out. |
| **The server's log** | Says that a page was asked for and whether it worked. No names, IDs, addresses, courses or marks. |
| **Shared by everyone** | Teachers' timetables and UIU's published exam routines are the same for all, so the server keeps those in memory for a few hours. |
| **Other students** | Every sign-in has its own separate UCAM session, and the server reads who you are from UCAM, never from the app. |

**You don't have to believe us.** That is why the code is public. Two short tables say where each of
these promises is kept, and which tests watch over it: one for
[the server](backend/README.md#check-it-yourself), one for
[your device](app/README.md#what-stays-on-the-device).

Signing in does mean that your password passes through our server. If you'd rather not have that,
[run the whole thing yourself](#run-it-yourself).

On a shared computer, log out when you're done.

## How it works

```mermaid
flowchart LR
    A["<b>App</b><br>Flutter, web and Android"] <-->|"your pages"| B["<b>Server</b><br>FastAPI, no database"]
    B <-->|"your own account"| C["<b>UCAM</b><br>UIU's portal"]
    A --- D[("Last view,<br>on your device")]
```

The server signs in with your account and passes on only what you can see there yourself. It only
ever reads: nothing in Open Campus registers, drops or pays for anything. It writes none of it
down; the last view is kept by the app, on your own device.

<details>
<summary><b>Built with</b></summary>
<br>

| Part | Technology |
|---|---|
| App | Flutter and Dart, Riverpod, dio, fl_chart |
| Design | Material 3 Expressive, Google Sans Flex |
| Server | Python 3.12, FastAPI |
| Hosting | GitHub Pages for the app, any Docker host for the server |
| Checks | GitHub Actions; the app is published only if every test passes |

</details>

<details>
<summary><b>What is where</b></summary>
<br>

```
app/        the Flutter app
  lib/core/       server requests, session, saved data, theme, UIU's rules
  lib/features/   home, schedule, courses, finance, plan, ...
  lib/shared/     calendars, lists, charts and other building blocks
  web_build/      the last step of the web build
backend/    the server
  app/api/        what the app can ask for
  app/auth/       sessions and sign-in limits
  app/ucam/       the student's own data
  app/core/       log privacy, limits, security headers
```

</details>

## Run it yourself

You need [Python 3.12](https://www.python.org) and [Flutter 3.47.8](https://docs.flutter.dev/get-started/install).

**1. The server**

```bash
cd backend
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install --require-hashes -r requirements-dev.txt
cp .env.example .env               # then set OC_DEBUG=true and OC_CORS_ORIGINS=["http://localhost:5000"]
uvicorn app.main:app --reload
```

**2. The app**

```bash
cd app
flutter pub get
flutter run -d chrome --web-port=5000 --dart-define=OC_LOCAL=true
```

**An Android app for your own server**

```bash
flutter build apk --release --split-per-abi --dart-define=OC_API_BASE=https://your-host
```

This needs a signing key in `app/android/key.properties`. To only try it on your own phone, set
`ORG_GRADLE_PROJECT_allowDebugSigning=true` instead.

Every setting, and how to put the server online, is in [backend/README.md](backend/README.md).
More about the app is in [app/README.md](app/README.md).

## Tests

```bash
cd backend && python -m mypy app && python -m pytest
cd app && flutter analyze && flutter test
```

They run against a made-up portal and never contact UCAM. GitHub runs all of them on every pull
request and on every push to `next`, and `main` only takes commits that have passed.

## Contributing

Ideas, bug reports and pull requests are welcome. If UCAM shows something that Open Campus gets
wrong, [report it](https://github.com/Cord1ess/Open-Campus/issues/new?template=problem.yml), but **leave out your ID,
marks and screenshots with personal details**: issues are public.

For a pull request:

1. Say in an issue what you want to change.
2. Keep the server free of stored student data.
3. Make sure the tests above pass and nothing in it is anyone's personal data.

**Next up:** a ready-made Android download, an iPhone version, notifications you can turn on.

## Disclaimer

Open Campus is an independent student project. It is not affiliated with, endorsed by or
connected to United International University or Edusoft Consultants Ltd., the maker of UCAM.
All names and marks belong to their owners. Amounts and grades are worked out from UCAM's data
and UIU's published rules; if they differ from UCAM, UCAM is right.

Released under the [MIT License](LICENSE).
