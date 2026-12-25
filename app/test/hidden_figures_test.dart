import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/academics/course_history_page.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/dashboard/models.dart';
import 'package:open_campus/features/dashboard/results_page.dart';
import 'package:open_campus/features/services/gpa_calculator_page.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

/// A student whose CGPA went from 3.52 to 3.58, for which the target planner
/// suggests 3.83: numbers that are no grade point or axis label.
final _cgpa = RegExp(r'3\.(52|58|83)\b');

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

  const pages = {
    'the GPA tool': GpaCalculatorPage(),
    'Results': ResultsPage(),
    'Course history': CourseHistoryPage(),
  };
  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name keeps a hidden CGPA to itself until it is revealed',
        (tester) async {
      await pumpPage(tester, page,
          size: const Size(390, 5000), overrides: _data);
      expect(_exposed(tester).where(_cgpa.hasMatch), isEmpty);
      for (final s in tester.widgetList<Slider>(find.byType(Slider))) {
        expect((s.min, s.value), (0, 3.5), reason: 'nothing derived from it');
      }

      await tester.tap(find.byIcon(AppIcons.visibility).first);
      await settle(tester);
      expect(_exposed(tester).where(_cgpa.hasMatch), isNotEmpty);
    });
  }
}
