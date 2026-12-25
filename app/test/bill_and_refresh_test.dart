import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/finance/finance_page.dart';
import 'package:open_campus/features/home/home_page.dart';
import 'package:open_campus/shared/widgets.dart';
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
    // The tuition is 30,388 after the waiver and the discount: at least 12,155
    // and 21,272 of it, then all with the trimester fee. 10,000 is paid.
    expect(find.text('Pay at least'), findsOneWidget);
    expect(find.text('৳ 2,155'), findsNWidgets(2));
    expect(find.textContaining('to avoid the ৳ 500 fine'), findsOneWidget);
    expect(find.text('In 5 days · ৳ 24,733 more after that'), findsOneWidget);
    expect(find.text('At least ৳ 12,155 in total, 40% of your tuition'),
        findsOneWidget);
    expect(find.text('At least ৳ 21,272 in total, 70% of your tuition'),
        findsOneWidget);
    expect(find.text('৳ 11,272'), findsOneWidget);
    expect(find.text('৳ 26,888'), findsNWidgets(2));
    expect(
        find.text('৳ 10,000 of ৳ 36,888', findRichText: true), findsOneWidget);
    expect(find.text('৳ 5,525 per credit'), findsOneWidget);
    expect(find.text('9 credits'), findsOneWidget);
    expect(find.text('−৳ 10,000'), findsOneWidget);
  });

  testWidgets('Finance shows a missed date and what is still open for it',
      (tester) async {
    await pumpPage(tester, const FinancePage(),
        size: const Size(390, 3000),
        overrides: [
          clockProvider.overrideWithValue(
              () => DateTime.now().add(const Duration(days: 10))),
        ]);
    expect(find.text('missed'), findsOneWidget);
    expect(find.text('৳ 2,155'), findsOneWidget);
    expect(find.text('৳ 11,272'), findsNWidgets(2), reason: 'what is next');
  });

  testWidgets('Finance of a student who pays at registration', (tester) async {
    await pumpPage(tester, const FinancePage(),
        size: const Size(390, 3000),
        overrides: [
          homeProvider.overrideWith((ref) =>
              FixedResource(ref, HomeSummary.fromJson({'roll': '0112520001'}))),
        ]);
    // 20,000 and 40% of the other 16,888.
    expect(
        find.text('At least ৳ 26,755 in total, ৳ 20,000 and 40% of the rest'),
        findsOneWidget);
    expect(
        find.text('At least ৳ 20,000, before the other dates'), findsOneWidget);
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
