import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/course_marks_page.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/academics/marks_page.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const tall = Size(390, 4000);

  testWidgets('a course opens from the marks list', (tester) async {
    await pumpPage(tester, pages['marks']!(), size: tall);
    await tester.tap(find.text('Spring 2026'));
    await settle(tester);
    await tester.tap(find.text('Rank, attendance and teacher').first);
    await settle(tester);
    expect(find.byType(CourseMarksPage), findsOneWidget);
    expect(find.text('of 38 students'), findsOneWidget);
    expect(find.text('you’re 8.25 above'), findsOneWidget);
    expect(find.text('Absent'), findsNWidgets(2)); // a test and a class
    expect(find.text('Punched in 08:30 AM'), findsOneWidget);

    await tester.tap(find.text('Show all 24 classes'));
    await settle(tester);
    expect(find.text('Show fewer'), findsOneWidget);
    expect(find.textContaining('Punched in'), findsNWidgets(21));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a course without marks says so', (tester) async {
    await pumpPage(tester, pages['course marks']!(), size: tall, overrides: [
      markCourseProvider.overrideWith((ref, key) async => null),
      courseDetailsProvider
          .overrideWith((ref, key) async => const CourseDetails()),
    ]);
    expect(find.text('Marks not entered yet.'), findsOneWidget);
    expect(
        find.text('Your rank appears once marks are entered.'), findsOneWidget);
    expect(find.text('No classes held yet.'), findsOneWidget);
  });

  testWidgets('the marks stay when the rest fails to load', (tester) async {
    await pumpPage(tester, pages['course marks']!(), size: tall, overrides: [
      courseDetailsProvider.overrideWith((ref, key) async => throw 'down'),
    ]);
    expect(find.text('Mid Term'), findsOneWidget);
    expect(find.text('Couldn’t load the rest of this course'), findsOneWidget);
  });

  testWidgets('the marks page opens on the latest trimester', (tester) async {
    final asked = <String>[];
    await pumpPage(tester, const MarksPage(), size: tall, overrides: [
      markCoursesProvider.overrideWith((ref, trimester) async {
        asked.add(trimester);
        return const [TrimesterOption(value: '7', label: 'CSE 2217: Data')];
      }),
    ]);
    expect(asked, ['261']);
    expect(find.text('Mid Term'), findsOneWidget);
    await tester.tap(find.text('Fall 2025'));
    await settle(tester);
    expect(asked, ['261', '253']);
    expect(tester.takeException(), isNull);
  });
}
