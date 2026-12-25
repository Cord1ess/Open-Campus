import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/grading.dart';
import 'package:open_campus/core/theme/app_theme.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/services/gpa_inputs.dart';
import 'package:open_campus/features/services/target_planner.dart';
import 'package:open_campus/features/services/tuition_tool_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a waiver that UCAM reports as negative still counts as a waiver',
      (tester) async {
    final bill = BillData.fromJson({
      'total_billed': 100000,
      'total_discount': -17500,
      'total_paid': 50000,
      'balance': 32500,
      'items': [
        {
          'fee_type': 'Tuition Fee',
          'course_code': 'CSE 1111',
          'credit': 3,
          'amount': 19500,
          'trimester': '[261] Spring 2026',
          'date': '25-Feb-26',
        },
        {
          'fee_type': 'Waiver',
          'discount': -2500,
          'trimester': '[261] Spring 2026',
          'date': '26-Feb-26',
        },
      ],
    });
    await pumpPage(tester, const TuitionToolPage(),
        size: const Size(390, 3000),
        overrides: [
          billProvider.overrideWith((ref) => FixedResource(ref, bill)),
        ]);
    expect(find.text('Discounts / waivers'), findsOneWidget);
    expect(find.text('−17,500৳'), findsOneWidget);
    expect(find.text('−2,500৳'), findsOneWidget);
    expect(find.textContaining('--'), findsNothing);
    expect(find.textContaining('−-'), findsNothing);
  });

  testWidgets('the target planner follows a CGPA that changes under it',
      (tester) async {
    Widget planner(double cgpa) => MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: TargetPlannerCard(
                  currentCgpa: cgpa, completedCredits: 90, cgpaShown: true),
            ),
          ),
        );
    await tester.pumpWidget(planner(3.0));
    expect(tester.widget<Slider>(find.byType(Slider)).value, 3.25);
    await tester.pumpWidget(planner(3.5));
    expect(tester.takeException(), isNull);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 3.75);
    // Nothing left to plan for: no slider, no crash.
    await tester.pumpWidget(planner(4.0));
    expect(tester.takeException(), isNull);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('removing a course leaves the grades of the others alone',
      (tester) async {
    final courses = [
      for (final grade in [4.0, 3.0, 2.0])
        PlannedCourse(label: '', credit: 3, gradePoint: grade),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (_, setState) => CourseListEditor(
                courses: courses, onChanged: () => setState(() {})),
          ),
        ),
      ),
    ));
    await tester.tap(find.byTooltip('Remove course').first);
    await tester.pump();
    final shown = tester
        .stateList<FormFieldState<double?>>(
            find.byType(DropdownButtonFormField<double?>))
        .map((s) => s.value);
    expect(shown, [3.0, 2.0]);
  });
}
