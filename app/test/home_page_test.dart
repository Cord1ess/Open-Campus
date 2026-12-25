import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/home/home_page.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // A Wednesday.
  final classStart = DateTime(2026, 3, 11, 10);
  final home = HomeSummary.fromJson({
    'routine': [
      {
        'day': 'Wednesday',
        'course_code': 'CSE 1111',
        'section': 'A',
        'start': '10:00 AM',
        'end': '11:20 AM',
      },
    ],
  });

  testWidgets('the next class counts down, then counts to its end',
      (tester) async {
    var now = classStart.subtract(const Duration(minutes: 2));
    Future<void> pass(Duration time) async {
      now = now.add(time);
      await tester.pump(time);
      await tester.pump();
    }

    await pumpPage(tester, const HomePage(), steps: 0, overrides: [
      clockProvider.overrideWithValue(() => now),
      homeProvider.overrideWith((ref) => FixedResource(ref, home)),
    ]);
    expect(find.text('Starts in 2 min'), findsOneWidget);

    await pass(const Duration(minutes: 1));
    expect(find.text('Starts in 1 min'), findsOneWidget);

    await pass(const Duration(minutes: 1));
    expect(find.text('In class now'), findsOneWidget);
    expect(find.text('Ends in 1 h 20 min'), findsOneWidget);

    await pass(const Duration(minutes: 80));
    expect(find.text('In class now'), findsNothing);
    expect(find.textContaining('Starts in'), findsNothing,
        reason: 'the same class is a week away');
  });

  testWidgets('on a holiday no class is on', (tester) async {
    final today = DateTime.now();
    final day = kWeekDays[weekIndex(today)];
    String iso(DateTime d) => d.toIso8601String().split('T').first;
    await pumpPage(tester, const HomePage(), overrides: [
      clockProvider.overrideWithValue(
          () => DateTime(today.year, today.month, today.day, 10, 30)),
      homeProvider.overrideWith((ref) => FixedResource(
          ref,
          HomeSummary.fromJson({
            'routine': [
              {
                'day': day,
                'course_code': 'CSE 1111',
                'start': '10:00 AM',
                'end': '11:20 AM',
              },
            ],
          }))),
      academicCalendarProvider.overrideWith((ref) => FixedResource(
          ref,
          AcademicCalendarData.fromJson({
            'calendars': [
              {
                'term': 'Spring 2026',
                'program': 'Undergraduate',
                'events': [
                  {'event': 'Eid Holiday', 'start_date': iso(today)},
                ],
              },
            ],
          }))),
    ]);
    expect(find.text('In class now'), findsNothing);
    expect(find.text('Now'), findsNothing);
    expect(find.text('Eid Holiday'), findsNWidgets(2));
    expect(find.text('No classes'), findsOneWidget);
  });

  testWidgets('the chosen day follows midnight until the user picks one',
      (tester) async {
    var now = DateTime(2026, 3, 10, 23, 59, 30);
    await pumpPage(tester, const HomePage(), steps: 0, overrides: [
      clockProvider.overrideWithValue(() => now),
      homeProvider.overrideWith((ref) => FixedResource(ref, home)),
    ]);
    expect(find.text('No classes this day'), findsOneWidget);
    expect(find.textContaining('CSE 1111'), findsOneWidget,
        reason: 'only as next class');

    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await settle(tester, 5);
    expect(find.text('No classes this day'), findsNothing);
    expect(find.textContaining('CSE 1111'), findsNWidgets(2));

    await tester.tap(find.text('Fri'));
    await settle(tester, 5);
    now = now.add(const Duration(days: 1));
    await tester.pump(const Duration(minutes: 1));
    await settle(tester, 5);
    expect(find.text('No classes this day'), findsOneWidget,
        reason: 'the chosen day stays');
  });
}
