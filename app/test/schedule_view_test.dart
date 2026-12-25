import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/sections/schedule_calendar.dart';
import 'package:open_campus/features/sections/schedule_detail_page.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
import 'package:open_campus/features/sections/simulator_engine.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_url_launcher.dart';
import 'support/page_fixtures.dart';

PickedSection _pick(String code,
        [List<(String, String, String)> slots = const []]) =>
    PickedSection(
      formalCode: code,
      courseName: code,
      section: CatalogSection.fromJson({
        'section': 'A',
        'schedule': [
          for (final (day, start, end) in slots)
            {'day': day, 'start': start, 'end': end},
        ],
      }),
      facultyRank: null,
      facultyMissed: false,
    );

/// A project without class times first, then classes from early morning to late
/// evening.
final _week = ScheduleCandidate(
  picks: [
    _pick('FYDP 1'),
    _pick('CSE 2', [
      ('Saturday', '08:00', '09:20'),
      ('Tuesday', '08:00', '09:20'),
    ]),
    _pick('EEE 3', [
      ('Saturday', '18:30', '20:00'),
      ('Sunday', '18:30', '20:00'),
      ('Monday', '18:30', '20:00'),
      ('Wednesday', '18:30', '20:00'),
    ]),
  ],
  score: 0,
  conflictFree: true,
  sacrifices: const [],
  daysOnCampus: const ['Saturday', 'Sunday', 'Monday', 'Tuesday', 'Wednesday'],
);

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final page = ScheduleDetailPage(candidate: _week, rank: 1);
  final inCalendar = find.byType(ScheduleCalendarView);
  Finder block(String code) => find
      .ancestor(
          of: find.descendant(of: inCalendar, matching: find.text(code)),
          matching: find.byType(Container))
      .first;

  testWidgets('the legend uses the colours of the calendar', (tester) async {
    await pumpPage(tester, page, size: const Size(800, 3000));
    for (final code in ['CSE 2', 'EEE 3']) {
      final inBlock =
          (tester.widget<Container>(block(code)).decoration! as BoxDecoration)
              .color;
      final entry =
          find.ancestor(of: find.text(code), matching: find.byType(Row));
      final dot = tester.widget<StatusDot>(
          find.descendant(of: entry, matching: find.byType(StatusDot)));
      expect(dot.color, inBlock, reason: code);
    }
  });

  testWidgets('a long day fits the calendar and every class shows its time',
      (tester) async {
    await pumpPage(tester, page, size: const Size(800, 3000));
    expect(tester.getRect(block('EEE 3')).bottom,
        lessThanOrEqualTo(tester.getRect(inCalendar).bottom));
    expect(
        find.descendant(
            of: inCalendar, matching: find.textContaining('6:30 PM–8')),
        findsNWidgets(4));
  });

  testWidgets('the exported image shows the whole week, also from a phone',
      (tester) async {
    final opened = fakeUrlLauncher(tester);
    await pumpPage(tester, page);
    await tester.tap(find.text('Export'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Calendar image saved.'), findsOneWidget);

    final png = base64Decode(opened.single.split(',').last);
    final width = ByteData.sublistView(png).getUint32(16);
    // Rendered at 3x.
    expect(width / 3, greaterThan(ScheduleCalendarView.fullWidth(_week)));
    expect(
        find.byType(ScheduleCalendarView, skipOffstage: false), findsOneWidget,
        reason: 'the copy it was drawn from is gone');
  });
}
