import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/faculty/faculty_model.dart';
import 'package:open_campus/features/faculty/teacher_page.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const tall = Size(390, 2400);

  testWidgets('a teacher is found by initials and opens their week',
      (tester) async {
    await pumpPage(tester, pages['faculty']!(), size: tall);
    // Only as many rows as the screen needs are built.
    expect(find.byType(ListRow).evaluate().length, lessThan(100));

    await tester.enterText(find.byType(TextField), 'tn42');
    await settle(tester);
    expect(find.byType(ListRow), findsOneWidget);
    await tester.tap(find.text('Teacher Number 42'));
    await settle(tester);
    expect(find.byType(TeacherPage), findsOneWidget);
    expect(find.text('Counselling hours'), findsOneWidget);
    // Four classes, four counselling hours and four meetings on the calendar.
    expect(find.byType(WeekCalendar), findsOneWidget);
    expect(find.text('Web Programming Laboratory'), findsNWidgets(4));
    expect(find.text('Section A'), findsNWidgets(4));
    // The student has class at that hour, every day.
    expect(find.text('In class'), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a search without matches says so and can be cleared',
      (tester) async {
    await pumpPage(tester, pages['faculty']!(), size: tall);
    await tester.enterText(find.byType(TextField), 'nobody');
    await settle(tester);
    expect(find.text('No teacher matches “nobody”.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await settle(tester);
    expect(find.text('Teacher Number 3'), findsOneWidget);
  });

  testWidgets('a teacher with nothing scheduled', (tester) async {
    await pumpPage(tester, pages['teacher']!(), size: tall, overrides: [
      facultyWeekProvider.overrideWith((ref, id) async => const FacultyWeek()),
    ]);
    expect(find.text('Nothing scheduled'), findsOneWidget);
  });

  test('slots are split by kind, unknown kinds kept', () {
    final week = FacultyWeek.fromJson({
      'slots': [
        {'day': 'Sunday', 'time': 'a', 'kind': 'counselling', 'title': ' '},
        {'day': 'Sunday', 'time': 'b', 'kind': 'class', 'title': 'CSE 1 (A)'},
        {'day': 'Sunday', 'time': 'c', 'kind': 'other', 'title': 'Exam Duty'},
        {'day': 'Sunday', 'time': 'd', 'kind': 'office', 'room': 5},
        'junk',
      ],
    });
    expect(week.counselling.single.note, isNull);
    expect(week.classes.single.note, 'CSE 1 (A)');
    expect(week.office.map((s) => s.note ?? s.room), ['Exam Duty', '5']);
  });
}
