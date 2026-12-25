import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/finance/finance_page.dart';
import 'package:open_campus/features/home/home_page.dart';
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

  testWidgets('Finance says what to pay next, until when and why',
      (tester) async {
    await pumpPage(tester, const FinancePage(), size: const Size(390, 3000));
    // 40% of the 36,888 is 14,755, of which 10,000 is paid; then 70% and all.
    expect(find.text('৳ 4,755'), findsNWidgets(2));
    expect(find.text('In 5 days · ৳ 22,133 more after that'), findsOneWidget);
    expect(find.text('৳ 11,067'), findsOneWidget);
    expect(find.text('৳ 11,066'), findsOneWidget);
    expect(find.text('৳ 26,888'), findsOneWidget);
    expect(find.text('৳ 5,525 per credit'), findsOneWidget);
    expect(find.text('9 credits'), findsOneWidget);
    expect(find.text('−৳ 10,000'), findsOneWidget);
  });

  testWidgets('without a date for the trimester Finance only says how much',
      (tester) async {
    await pumpPage(tester, const FinancePage(),
        size: const Size(390, 3000),
        overrides: [
          academicCalendarProvider.overrideWith((ref) => FixedResource(
              ref, AcademicCalendarData.fromJson({'calendars': []}))),
        ]);
    expect(find.text('To pay'), findsOneWidget);
    expect(find.text('1st installment'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the sums of a term keep fees, waivers and payments apart', () {
    final sums = BillSums(BillData.fromJson({
      'items': [
        {'fee_type': 'Tuition Fee', 'amount': 19500, 'discount': 500},
        {'fee_type': 'Waiver', 'discount': -2500},
        {'fee_type': 'Payment', 'payment': 10000},
      ],
    }).items);
    expect((sums.billed, sums.waived, sums.paid), (19500, 3000, 10000));
    expect(sums.net, 6500);
  });

  testWidgets('pulling Home down reloads all it shows, the calendar included',
      (tester) async {
    final log = <String>[];
    await pumpPage(tester, const HomePage(), overrides: [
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
