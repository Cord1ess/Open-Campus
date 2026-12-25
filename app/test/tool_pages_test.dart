import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/advising_model.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/finance/finance_page.dart';
import 'package:open_campus/shared/widgets.dart';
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
    await pumpPage(tester, const FinancePage(),
        size: const Size(390, 3000),
        overrides: [
          billProvider.overrideWith((ref) => FixedResource(ref, bill)),
        ]);
    expect(find.text('৳ 17,500'), findsOneWidget);
    expect(find.textContaining('−৳ 2,500'), findsOneWidget);
    expect(find.textContaining('--'), findsNothing);
    expect(find.textContaining('−-'), findsNothing);
  });

  testWidgets('the cost of the next trimester needs nothing filled in',
      (tester) async {
    const tall = Size(390, 5000);
    await pumpPage(tester, pages['tuition']!(), size: tall);
    // One new course of 3 credits, half waived as this trimester, and the fee.
    expect(find.text('৳ 14,788'), findsNWidgets(2));
    expect(find.byType(TextField), findsNothing);

    // Adding a course that was taken before: half price, no waiver.
    await tester.tap(find.text('Electrical Circuits'));
    await settle(tester);
    expect(find.text('৳ 23,075'), findsNWidgets(2));
    expect(find.text('−৳ 8,288'), findsNWidgets(2));

    await tester.tap(find.text('None'));
    await settle(tester);
    expect(find.text('৳ 31,363'), findsNWidgets(2));
  });

  testWidgets('courses that already run are not next trimester\'s',
      (tester) async {
    await pumpPage(tester, pages['tuition']!(),
        size: const Size(390, 5000),
        overrides: [
          advisingProvider.overrideWith((ref) => FixedResource(
              ref,
              AdvisingData.fromJson({
                'taken': [
                  {'code': 'CSE 3521', 'title': 'Databases', 'credit': 3},
                ],
              }))),
        ]);
    expect(find.text('You chose in pre-advising'), findsNothing);
    expect(find.textContaining('Database'), findsNothing);
    expect(find.text('Credits next trimester'), findsOneWidget);
  });

  testWidgets('without courses to choose from the credits can be set',
      (tester) async {
    await pumpPage(tester, pages['tuition']!(),
        size: const Size(390, 5000),
        overrides: [
          advisingProvider
              .overrideWith((ref) => FixedResource(ref, const AdvisingData())),
        ]);
    expect(find.text('9'), findsOneWidget, reason: 'as many as now');
    await tester.tap(find.byTooltip('More credits'));
    await settle(tester);
    // 10 × 5,525, half of it waived, and 6,500.
    expect(find.text('৳ 34,125'), findsNWidgets(2));
  });

  testWidgets('the GPA planner starts from the marks so far', (tester) async {
    await pumpPage(tester, pages['gpa']!(),
        size: const Size(390, 5000),
        overrides: [
          markCourseProvider.overrideWith((ref, key) async => CourseMarks(
                  course: key.course,
                  components: const [
                    MarkComponent(name: 'Mid', obtained: 24, max: 30)
                  ])),
        ]);
    expect(find.textContaining('80% so far'), findsWidgets);
    final grades = tester
        .widgetList<ChoiceMenu<double?>>(find.byType(ChoiceMenu<double?>))
        .map((m) => m.value);
    expect(grades, contains(3.0));
    expect(find.text('Retakes that help most'), findsOneWidget);
    expect(find.textContaining('costs ৳ 8,288'), findsNWidgets(2));
    expect(find.text('Show your CGPA to see what it takes.'), findsOneWidget);

    // Another grade is a tap away.
    await tester.tap(find.byType(ChoiceMenu<double?>).first);
    await settle(tester);
    await tester.tap(find.widgetWithText(MenuItemButton, 'C+'));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsNothing);
    expect(
        tester
            .widget<ChoiceMenu<double?>>(find.byType(ChoiceMenu<double?>).first)
            .value,
        2.33);
  });
}
