import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import 'bill_model.dart';

/// One of UIU's payment dates.
class Installment {
  /// 1, 2 or 3; 0 is the payment at registration.
  final int number;

  /// How much of the fees has to be paid by then.
  final double share;

  /// Null until UIU's calendar has it.
  final DateTime? date;

  /// What is still missing for it, with what the dates before it take.
  final double left;

  /// The same without those.
  final double part;
  const Installment(this.number, this.share, this.date, this.left, this.part);

  String get name => switch (number) {
        0 => 'At registration',
        1 => '1st installment',
        2 => '2nd installment',
        _ => '3rd installment',
      };
}

/// What a trimester's fees and a balance mean for each of UIU's dates.
List<Installment> installmentsFor({
  required double balance,
  required double fees,
  double registration = 0,
  Map<int, DateTime> dates = const {},
}) {
  final out = <Installment>[];
  var before = 0.0;
  for (var n = registration > 0 ? 0 : 1; n <= installmentShares.length; n++) {
    final share = n == 0 ? 0.0 : installmentShares[n - 1];
    final left =
        dueBy(share, balance: balance, fees: fees, registration: registration);
    // Nothing new to pay by then, but not paid either: only the date before it
    // matters.
    if (left == 0 || left > before) {
      out.add(Installment(n, share, dates[n], left, left - before));
    }
    before = left;
  }
  return out;
}

/// How the student stands with the fees of the latest trimester on their bill.
class PaymentPlan {
  final TermFees fees;

  /// Everything still open; negative when it was paid in advance.
  final double balance;
  final List<Installment> installments;
  final DateTime today;
  const PaymentPlan(this.fees, this.balance, this.installments, this.today);

  bool isPast(Installment i) => i.date != null && i.date!.isBefore(today);

  /// The next date for which there is something left to pay.
  Installment? get next => installments
      .where((i) => i.date != null && !isPast(i) && i.left > 0)
      .firstOrNull;
}

/// Null until the bill is there, or when nothing was billed yet.
final paymentPlanProvider = Provider<PaymentPlan?>((ref) {
  final bill = ref.watch(billProvider).dataOrNull;
  final fees = bill?.latestFees;
  if (bill == null || fees == null) return null;
  final calendar = ref
      .watch(academicCalendarProvider)
      .dataOrNull
      ?.calendarOf(termCode(fees.term));
  final registration = registrationPayment(
      ref.watch(homeProvider.select((s) => s.dataOrNull?.roll)));
  final balance = bill.balance ?? 0;
  return PaymentPlan(
    fees,
    balance,
    [
      for (final i in installmentsFor(
        balance: balance,
        fees: fees.total,
        registration: registration,
        dates: {
          for (final d in calendar?.installmentDeadlines ?? const [])
            d.ordinal: d.deadline,
        },
      ))
        // The payment at registration only matters while it is open.
        if (i.number > 0 || i.left > 0) i
    ],
    ref.watch(todayProvider),
  );
});
