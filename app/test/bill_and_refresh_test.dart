import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_page.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/finance/bill_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

/// Notes the forced loads it is asked for.
class _Recorded<T> extends FixedResource<T> {
  _Recorded(super.ref, super.data, this.name, this.log);
  final String name;
  final List<String> log;

  @override
  Future<void> load({bool force = false}) async {
    if (force) log.add(name);
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (roll, paysAtRegistration) in [
    ('0112330123', false),
    ('0112520001', true),
    (null, true),
  ]) {
    testWidgets(
        'the installment plan of student $roll '
        '${paysAtRegistration ? 'includes' : 'has no'} registration payment',
        (tester) async {
      await pumpPage(tester, const BillPage(),
          size: const Size(390, 3000),
          overrides: [
            homeProvider.overrideWith((ref) =>
                FixedResource(ref, HomeSummary.fromJson({'roll': roll}))),
          ]);
      expect(find.text('Installment plan'), findsOneWidget);
      expect(find.text('Includes ৳ 20,000 paid at registration'),
          paysAtRegistration ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('pulling Home down reloads all it shows, the calendar included',
      (tester) async {
    final log = <String>[];
    await pumpPage(tester, const Scaffold(body: DashboardPage()), overrides: [
      homeProvider.overrideWith(
          (ref) => _Recorded(ref, HomeSummary.fromJson({}), 'home', log)),
      academicCalendarProvider.overrideWith(
          (ref) => _Recorded(ref, calendarFixture(), 'calendar', log)),
    ]);
    expect(log, isEmpty);
    await tester.fling(
        find.byType(Scrollable).first, const Offset(0, 400), 1000);
    await settle(tester);
    expect(log, ['home', 'calendar']);
  });
}
