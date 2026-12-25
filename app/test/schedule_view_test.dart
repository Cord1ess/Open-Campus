import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/schedule/schedule_state.dart';
import 'package:open_campus/features/sections/planner_state.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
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

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the planner', () {
    test('starts with the chosen courses until the student changes them', () {
      final planner = Planner()..seed([_a]);
      expect(planner.state.courses, [_a]);
      planner
        ..toggleCourse(_b)
        ..toggleCourse(_a)
        ..seed([_a]);
      expect(planner.state.courses, [_b]);
    });

    test('picks a section, drops it again and points out clashes', () {
      final planner = Planner()
        ..seed([_a, _b])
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

    test('suggests weeks that fit, until the student picks for themselves', () {
      final planner = Planner()..seed([_a, _b]);
      expect(planner.suggest(const PlannerWishes()), isTrue);
      expect(planner.state.picks['EEE 2'], _b.sections.last);
      expect(planner.state.clashing, isEmpty);
      planner.pick(_a, _a.sections.single);
      expect(planner.state.suggestion, isNull);
    });
  });

  testWidgets('a teacher\'s hours lie over the student\'s own week',
      (tester) async {
    await pumpPage(tester, pages['week with teachers']!(),
        size: const Size(1440, 2400));
    expect(find.text('Times you can meet'), findsOneWidget);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(WeekCalendar)));
    expect(container.read(scheduleTeachersProvider), hasLength(2));
    final before =
        tester.widget<WeekCalendar>(find.byType(WeekCalendar)).events.length;

    // Taking the student's courses off frees up the calendar.
    container.read(hiddenCoursesProvider.notifier).state = {
      'CSE4165',
      'CSE3521'
    };
    await settle(tester);
    expect(tester.widget<WeekCalendar>(find.byType(WeekCalendar)).events.length,
        lessThan(before));

    container
        .read(scheduleTeachersProvider.notifier)
        .remove(container.read(scheduleTeachersProvider).first.id);
    await settle(tester);
    expect(container.read(scheduleTeachersProvider), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('every class of a planned week stays inside the calendar',
      (tester) async {
    await pumpPage(tester, pages['planned week']!(),
        size: const Size(1440, 1600));
    final calendar = tester.getRect(find.byType(WeekCalendar).first);
    final classes = find.descendant(
        of: find.byType(WeekCalendar).first, matching: find.text('MATH 2205'));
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
