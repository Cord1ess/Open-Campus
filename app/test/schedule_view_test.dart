import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/common/course_colors.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/faculty/faculty_model.dart';
import 'package:open_campus/features/schedule/schedule_state.dart';
import 'package:open_campus/features/sections/planner_state.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
import 'package:open_campus/features/shell/shell_state.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_url_launcher.dart';
import 'support/page_fixtures.dart';

CatalogCourse _course(
        String code, Map<String, List<(String, String, String)>> sections) =>
    CatalogCourse.fromJson({
      'formal_code': code,
      'name': code,
      'credits': 3,
      'sections': [
        for (final MapEntry(key: name, value: slots) in sections.entries)
          {
            'section': name,
            'schedule': [
              for (final (day, start, end) in slots)
                {'day': day, 'start': start, 'end': end},
            ],
          },
      ],
    });

final _a = _course('CSE 1', {
  'A': [('Saturday', '08:30', '09:50')],
});
final _b = _course('EEE 2', {
  'A': [('Saturday', '09:00', '10:20')],
  'B': [('Saturday', '10:00', '11:20')],
});

final _list = SectionCatalogData(courses: [_a, _b]);
List<WantedCourse> _wanted(List<String> codes) =>
    [for (final c in codes) (code: c, title: 'Title of $c')];

/// The academic calendar while UIU's site is down.
class _Failed extends FixedResource<AcademicCalendarData> {
  _Failed(Ref ref) : super(ref, const AcademicCalendarData(calendars: [])) {
    state = const ResError('down');
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the planner', () {
    test('starts with the chosen courses until the student changes them', () {
      final planner = Planner()..seed(_list, _wanted(['CSE 1']));
      expect(planner.state.courses, [_a]);
      planner
        ..toggleCourse(_b)
        ..toggleCourse(_a)
        ..seed(_list, _wanted(['CSE 1']));
      expect(planner.state.courses, [_b]);
    });

    test('picks a section, drops it again and points out clashes', () {
      final planner = Planner()
        ..seed(_list, _wanted(['CSE 1', 'EEE 2']))
        ..pick(_a, _a.sections.single)
        ..pick(_b, _b.sections.first);
      expect(planner.state.clashing, [_a, _b]);
      expect(planner.state.credits, 6);

      planner.pick(_b, _b.sections.last);
      expect(planner.state.clashing, isEmpty);
      expect(planner.state.clashes(_b, _b.sections.first), [_a]);

      planner.pick(_b, _b.sections.last);
      expect(planner.state.picks.keys, ['CSE 1']);
      planner.toggleCourse(_a);
      expect(planner.state.picks, isEmpty);
    });

    test('takes over a list and names what has no sections', () {
      final planner = Planner()
        ..seed(_list, _wanted(['CSE 1', 'EEE 2']))
        ..pick(_a, _a.sections.single)
        ..pick(_b, _b.sections.last)
        ..want(_wanted(['cse1', 'CSE 9']), _list);
      expect(planner.state.courses, [_a]);
      expect(planner.state.picks.keys, ['CSE 1']);
      expect(planner.state.missing, ['Title of CSE 9']);
      planner.pick(_a, _a.sections.single);
      expect(planner.state.missing, hasLength(1));
    });

    test('takes over a list once the sections are there', () {
      final planner = Planner()..want(_wanted(['EEE 2']), null);
      expect(planner.state.courses, isEmpty);
      planner.seed(_list, _wanted(['CSE 1']));
      expect(planner.state.courses, [_b]);
    });

    test('suggests weeks that fit, until the student picks for themselves', () {
      final planner = Planner()..seed(_list, _wanted(['CSE 1', 'EEE 2']));
      expect(planner.suggest(const PlannerWishes()), isTrue);
      expect(planner.state.picks['EEE 2'], _b.sections.last);
      expect(planner.state.clashing, isEmpty);
      planner.pick(_a, _a.sections.single);
      expect(planner.state.suggestion, isNull);
    });
  });

  testWidgets('the week says which course, section and room', (tester) async {
    await pumpPage(tester, pages['week']!(), size: const Size(1440, 2400));
    final week = tester.widget<WeekCalendar>(find.byType(WeekCalendar)).events;
    expect(week, hasLength(15));
    expect({
      for (final e in week) (e.title, e.details.join(' · ')),
    }, {
      ('Web Programming Laboratory', 'Section A · Room 328'),
      ('Database Management Systems', 'Section B · Room 404'),
      ('Final Year Design Project - I', 'Section I · Room 711'),
    });
  });

  testWidgets('one teacher at a time is compared with the week',
      (tester) async {
    await pumpPage(tester, pages['week with a teacher']!(),
        size: const Size(1440, 2400));
    List<WeekEvent> events() =>
        tester.widget<WeekCalendar>(find.byType(WeekCalendar)).events;
    Iterable<WeekEvent> meetings() =>
        events().where((e) => e.title == 'Counselling');
    // Only hours outside the classes, so that nothing lies over them.
    expect(meetings(), isNotEmpty);
    for (final m in meetings()) {
      for (final e in events()) {
        expect(e == m || e.day != m.day || e.end <= m.start || e.start >= m.end,
            isTrue);
      }
    }
    expect(find.text('In class'), findsWidgets);

    await tester.tap(find.byIcon(AppIcons.clear).first);
    await settle(tester);
    expect(meetings(), isEmpty);
    expect(find.text('Meet a teacher'), findsOneWidget);
  });

  testWidgets('a class without a time is named under the week', (tester) async {
    for (final size in const [Size(390, 3000), Size(1440, 2400)]) {
      for (final page in ['week', if (size.width > 1000) 'home']) {
        await pumpPage(tester, pages[page]!(), size: size, overrides: [
          homeProvider.overrideWith((ref) => FixedResource(
              ref,
              HomeSummary.fromJson({
                'routine': [
                  {'day': 'Sunday', 'course_code': 'CSE 4000A', 'section': 'I'},
                ],
              }))),
        ]);
        expect(
            find.text('Without a fixed time: Final Year Design Project - I.'),
            findsOneWidget,
            reason: '$page at $size');
      }
    }
  });

  testWidgets('a class taken off the calendar still takes place',
      (tester) async {
    await pumpPage(tester, pages['week with a teacher']!(),
        size: const Size(1440, 2400));
    final busy = find.text('In class').evaluate().length;
    final container =
        ProviderScope.containerOf(tester.element(find.byType(WeekCalendar)));
    container.read(hiddenCoursesProvider.notifier).state = {
      for (final s in container.read(routineProvider)) courseKey(s.courseCode),
    };
    await settle(tester);
    expect(find.text('In class').evaluate().length, busy);
  });

  testWidgets('a teacher\'s hours can be asked for again', (tester) async {
    var asked = 0;
    await pumpPage(
        tester,
        InShell(ShellTab.schedule,
            prepare: (ref) => ref.read(scheduleTeacherProvider.notifier).state =
                ScheduleTeacher.member(
                    ref.read(facultyProvider).dataOrNull!.teachers.first)),
        size: const Size(1440, 2400),
        overrides: [
          facultyWeekProvider.overrideWith((ref, id) async =>
              asked++ == 0 ? throw 'down' : const FacultyWeek()),
        ]);
    await tester.tap(find.text('Couldn’t load their hours'));
    await settle(tester);
    expect(asked, 2);
    expect(find.text('No counselling hours listed'), findsOneWidget);
  });

  testWidgets('exams are only over when the calendar says so', (tester) async {
    await pumpPage(tester, pages['exams']!(), overrides: [
      academicCalendarProvider.overrideWith((ref) => _Failed(ref)),
    ]);
    expect(find.text('Couldn’t load the academic calendar'), findsOneWidget);
    expect(find.textContaining('no more exams'), findsNothing);
  });

  testWidgets('every class of a planned week stays inside the calendar',
      (tester) async {
    await pumpPage(tester, pages['planned week']!(),
        size: const Size(1440, 1600));
    final calendar = tester.getRect(find.byType(WeekCalendar).first);
    final classes = find.descendant(
        of: find.byType(WeekCalendar).first,
        matching: find.text('Probability and Statistics'));
    expect(classes, findsNWidgets(2));
    expect(tester.getRect(classes.first).bottom, lessThan(calendar.bottom));
  });

  testWidgets('the planned week is saved as an image, also from a phone',
      (tester) async {
    final opened = fakeUrlLauncher(tester);
    await pumpPage(tester, pages['planned week']!());
    await tester.tap(find.byIcon(AppIcons.download).last);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    final png = base64Decode(opened.single.split(',').last);
    expect(png.length, greaterThan(10000));
    expect(tester.takeException(), isNull);
  });
}
