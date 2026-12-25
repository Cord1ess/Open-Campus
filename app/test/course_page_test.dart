import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/courses/course_page.dart';
import 'package:open_campus/features/courses/course_standing.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

CourseMarks _marks(List<(double?, double?)> components) =>
    CourseMarks.fromJson({
      'components': [
        for (final (got, max) in components)
          {'name': 'Test', 'obtained': got, 'max': max},
      ],
    });

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const tall = Size(390, 4000);

  testWidgets('a course opens from the list with its marks and standing',
      (tester) async {
    await pumpPage(tester, pages['courses']!(), size: tall);
    await tester.tap(find.text('Electrical Circuits'));
    await settle(tester);
    expect(find.byType(CoursePage), findsOneWidget);
    expect(find.text('of 38'), findsOneWidget);
    expect(find.text('you’re 8.25 above'), findsOneWidget);
    expect(find.text('Mid Term'), findsOneWidget);
    expect(find.text('At this rate'), findsOneWidget);
    expect(find.text('B+'), findsWidgets, reason: '41.5 of 50 so far');

    await tester.tap(find.text('Class Tests'));
    await settle(tester);
    expect(find.text('18 / 20'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);

    await tester.tap(find.text('Every class'));
    await settle(tester);
    expect(find.textContaining('08:3'), findsNWidgets(21));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a course stays beside the list where there is room',
      (tester) async {
    await pumpPage(tester, pages['courses']!(), size: const Size(1440, 2000));
    await tester.tap(find.text('Electrical Circuits').first);
    await settle(tester);
    expect(find.byType(CoursePage), findsNothing);
    expect(find.byType(CourseView), findsOneWidget);
    expect(find.text('Electrical Circuits'), findsNWidgets(2));
  });

  testWidgets('a course without marks says so', (tester) async {
    await pumpPage(tester, pages['course']!(), size: tall, overrides: [
      markCourseProvider.overrideWith((ref, key) async => null),
      courseDetailsProvider
          .overrideWith((ref, key) async => const CourseDetails()),
    ]);
    expect(find.textContaining('No marks yet.'), findsOneWidget);
    expect(find.text('Rank in class'), findsNothing);
    expect(find.text('To finish with'), findsNothing);
  });

  testWidgets('the marks stay when the rest fails to load', (tester) async {
    await pumpPage(tester, pages['course']!(), size: tall, overrides: [
      courseDetailsProvider.overrideWith((ref, key) async => throw 'down'),
    ]);
    expect(find.text('Mid Term'), findsOneWidget);
    expect(
        find.text('Couldn’t load the class dates and teacher'), findsOneWidget);
  });

  group('the standing of a course', () {
    test('counts only what was entered', () {
      final s = CourseStanding.of(_marks([(16, 20), (25, 30), (null, 40)]))!;
      expect((s.got, s.outOf, s.left), (41, 50, 50));
      expect(s.pace.letter, 'B+');
      expect(CourseStanding.of(_marks([(null, 30)])), isNull);
      expect(CourseStanding.of(null), isNull);
    });

    test('lists the grades in reach, up to the first one that is certain', () {
      final goals = CourseStanding.of(_marks([(20, 50)]))!.goals;
      expect(goals.every((g) => g.needs <= 50), isTrue);
      expect(goals.map((g) => g.grade.letter), isNot(contains('A')));

      final sure = CourseStanding.of(_marks([(60, 60)]))!.goals;
      expect(sure.first.grade.letter, 'A');
      expect(sure.last.needs, 0);
      expect(sure.where((g) => g.needs == 0), hasLength(1));
    });

    test('is graded on the rounded total once complete', () {
      final s = CourseStanding.of(_marks([(89.5, 100)]))!;
      expect(s.complete, isTrue);
      expect(s.pace.letter, 'A');
    });
  });
}
