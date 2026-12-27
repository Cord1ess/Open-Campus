import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/dashboard/models.dart';
import 'package:open_campus/features/plan/compare_page.dart';
import 'package:open_campus/features/plan/gpa_page.dart';
import 'package:open_campus/features/plan/retakes_page.dart';
import 'package:open_campus/features/plan/shaped_page.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

/// A student whose CGPA went from 3.52 to 3.58, and who needs 3.31 on average for
/// the goal of 3.50: numbers that are no grade point or axis label.
final _cgpa = RegExp(r'3\.(52|58|31)\b');

final _data = [
  homeProvider.overrideWith((ref) => FixedResource(
      ref, HomeSummary.fromJson({'cgpa': 3.58, 'completed_credits': 96}))),
  resultsProvider.overrideWith((ref) => FixedResource(
      ref,
      ResultsData.fromJson({
        'latest_cgpa': 3.58,
        'semesters': [
          {'year': 2026, 'semester': 'Spring', 'gpa': 3.80, 'cgpa': 3.58},
          {'year': 2025, 'semester': 'Fall', 'gpa': 3.40, 'cgpa': 3.52},
        ],
      }))),
  courseHistoryProvider.overrideWith((ref) => FixedResource(
      ref,
      CourseHistoryData.fromJson({
        'cgpa': 3.58,
        'degree_requirement': 137,
        'completed_credits': 96,
        'trimester_gpas': [
          {'trimester': '253', 'credit': 12, 'gpa': 3.40, 'cgpa': 3.52},
          {'trimester': '261', 'credit': 12, 'gpa': 3.80, 'cgpa': 3.58},
        ],
        'courses': [
          {
            'trimester': '261',
            'course_code': 'CSE 4165',
            'credit': 1,
            'grade': 'A',
            'point': 4.0,
          },
        ],
      }))),
];

/// Everything on screen a person could read or hear.
Iterable<String> _exposed(WidgetTester tester) sync* {
  for (final e in find.byType(RichText, skipOffstage: false).evaluate()) {
    yield (e.widget as RichText).text.toPlainText();
  }
  for (final e in find.byType(Semantics, skipOffstage: false).evaluate()) {
    final p = (e.widget as Semantics).properties;
    yield '${p.label} ${p.value}';
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final shown = <String, Widget>{
    'the GPA planner': const GpaPage(),
    'the page about what shaped the CGPA': const ShapedPage(),
    'the list of all terms': pages['all terms']!(),
    'Home': const AppShell(),
  };
  for (final MapEntry(key: name, value: page) in shown.entries) {
    testWidgets('$name keeps a hidden CGPA to itself until it is revealed',
        (tester) async {
      await pumpPage(tester, page,
          size: const Size(390, 5000), overrides: _data);
      expect(_exposed(tester).where(_cgpa.hasMatch), isEmpty);

      await tester.tap(find.byIcon(AppIcons.visibility).first);
      await settle(tester);
      expect(_exposed(tester).where(_cgpa.hasMatch), isNotEmpty);
    });
  }

  testWidgets('the first trimester\'s GPA, being the CGPA, hides with it',
      (tester) async {
    await pumpPage(tester, pages['all terms']!(),
        size: const Size(390, 5000),
        overrides: [
          resultsProvider.overrideWith((ref) => FixedResource(
              ref,
              ResultsData.fromJson({
                'latest_cgpa': 3.58,
                'semesters': [
                  {'year': 2026, 'semester': 'Spring', 'gpa': 3.58},
                ],
              }))),
          courseHistoryProvider.overrideWith((ref) =>
              FixedResource(ref, CourseHistoryData.fromJson({'cgpa': 3.58}))),
        ]);
    expect(_exposed(tester).where(_cgpa.hasMatch), isEmpty);
    await tester.tap(find.byIcon(AppIcons.visibility).first);
    await settle(tester);
    expect(_exposed(tester).where(_cgpa.hasMatch), hasLength(greaterThan(1)));
  });

  testWidgets('what a retake adds is shown with the CGPA only', (tester) async {
    await pumpPage(tester, const RetakesPage(), size: const Size(390, 5000));
    await tester.tap(find.text('Physics'));
    await settle(tester);
    bool isGain(String text) => RegExp(r'[+−]\d\.\d\d').hasMatch(text);
    expect(_exposed(tester).where(isGain), isEmpty);
    await tester.tap(find.byIcon(AppIcons.visibility).first);
    await settle(tester);
    expect(_exposed(tester).where(isGain), isNotEmpty);
  });

  testWidgets('compared plans and the shares of the courses hide with the CGPA',
      (tester) async {
    for (final page in const [ComparePage(), ShapedPage()]) {
      await pumpPage(tester, page, size: const Size(390, 5000));
      bool isDifference(String text) =>
          RegExp(r'[+−]\d\.\d\d').hasMatch(text);
      expect(_exposed(tester).where(isDifference), isEmpty);
      final masked = find.text('••••').evaluate().length;
      expect(masked, greaterThan(0));
      await tester.tap(find.byIcon(AppIcons.visibility).first);
      await settle(tester);
      expect(find.text('••••'), findsNothing);
    }
  });
}
