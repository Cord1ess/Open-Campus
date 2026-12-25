import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/advising_model.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_page.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/sections/your_sections_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('Home says when it could not load, at ${size.width}px',
        (tester) async {
      late FailedResource<HomeSummary> home;
      await pumpPage(tester, const DashboardPage(), size: size, overrides: [
        homeProvider.overrideWith((ref) => home = FailedResource(ref)),
      ]);
      expect(find.text('Loading…'), findsNothing);
      expect(find.text('The server is down.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(home.loads, 1);
    });
  }

  testWidgets('failed advising is not mistaken for no pre-advised courses',
      (tester) async {
    late FailedResource<AdvisingData> advising;
    await pumpPage(tester, const YourSectionsPage(), overrides: [
      advisingProvider.overrideWith((ref) => advising = FailedResource(ref)),
    ]);
    expect(find.text('No pre-advised courses yet'), findsNothing);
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
    await pumpPage(tester, const DashboardPage(),
        size: const Size(390, 3000),
        overrides: [
          academicCalendarProvider
              .overrideWith((ref) => FixedResource(ref, calendar)),
        ]);
    expect(find.text('Mid-term week'), findsOneWidget);
    expect(find.text('Ongoing'), findsOneWidget);
    expect(find.text('Past'), findsNothing);
  });
}
