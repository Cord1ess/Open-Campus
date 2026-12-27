import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/advising_model.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/home/home_page.dart';
import 'package:open_campus/features/plan/next_term_page.dart';
import 'package:open_campus/shared/now.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('Home says when it could not load, at ${size.width}px',
        (tester) async {
      late FailedResource<HomeSummary> home;
      await pumpPage(tester, const HomePage(), size: size, overrides: [
        homeProvider.overrideWith((ref) => home = FailedResource(ref)),
      ]);
      expect(find.text('Loading…'), findsNothing);
      expect(find.text('The server is down.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(home.loads, 1);
    });
  }

  testWidgets('pre-advising says when it could not load', (tester) async {
    late FailedResource<AdvisingData> advising;
    await pumpPage(tester, const NextTermPage(), overrides: [
      advisingProvider.overrideWith((ref) => advising = FailedResource(ref)),
    ]);
    expect(find.text('The server is down.'), findsOneWidget);
    final before = advising.loads;
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(advising.loads, before + 1);
  });

  testWidgets('an event that has begun is ongoing, not past', (tester) async {
    String day(int offset) => DateTime.now()
        .add(Duration(days: offset))
        .toIso8601String()
        .substring(0, 10);
    final calendar = AcademicCalendarData.fromJson({
      'calendars': [
        {
          'program': 'Undergraduate',
          'events': [
            {
              'event': 'Mid-term week',
              'start_date': day(-2),
              'end_date': day(3)
            },
          ],
        },
      ],
    });
    await pumpPage(tester, const HomePage(),
        size: const Size(390, 3000),
        overrides: [
          // Early, when no class is on: that would be "Now" too.
          clockProvider.overrideWithValue(() =>
              DateUtils.dateOnly(DateTime.now()).add(const Duration(hours: 3))),
          academicCalendarProvider
              .overrideWith((ref) => FixedResource(ref, calendar)),
        ]);
    expect(find.text('Mid-term week'), findsNWidgets(2),
        reason: 'for today and coming up');
    expect(find.text('Now'), findsOneWidget);
  });
}
