import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_page.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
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

  testWidgets('the countdown moves on when the class starts and when it ends',
      (tester) async {
    var now = classStart.subtract(const Duration(minutes: 1));
    Future<void> pass(Duration time) async {
      now = now.add(time);
      await tester.pump(time);
      await tester.pump();
    }

    await pumpPage(tester, const Scaffold(body: DashboardPage()),
        steps: 0,
        overrides: [
          clockProvider.overrideWithValue(() => now),
          homeProvider.overrideWith((ref) => FixedResource(ref, home)),
        ]);
    expect(find.text('00:01:00'), findsOneWidget);

    await pass(const Duration(seconds: 30));
    expect(find.text('00:00:30'), findsOneWidget);

    await pass(const Duration(seconds: 30));
    expect(find.text('01:20:00'), findsOneWidget, reason: 'until the end');
    expect(find.textContaining('00:00:0'), findsNothing);

    await pass(const Duration(minutes: 80));
    expect(find.textContaining('6d '), findsOneWidget,
        reason: 'the same class next week');
  });

  testWidgets('the chosen day follows midnight until the user picks one',
      (tester) async {
    var now = DateTime(2026, 3, 10, 23, 59, 30);
    await pumpPage(tester, const Scaffold(body: DashboardPage()),
        steps: 0,
        overrides: [
          clockProvider.overrideWithValue(() => now),
          homeProvider.overrideWith((ref) => FixedResource(ref, home)),
        ]);
    expect(find.text('Your classes today'), findsOneWidget);
    expect(find.text('CSE 1111'), findsOneWidget, reason: 'only as next class');

    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(find.text('Your classes today'), findsOneWidget);
    expect(find.text('CSE 1111'), findsNWidgets(2));
  });
}
