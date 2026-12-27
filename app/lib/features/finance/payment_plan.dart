import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../schedule/schedule_state.dart';
import 'bill_model.dart';

/// One of UIU's payment dates.
class Installment {
  /// 1, 2 or 3; 0 is the payment at registration.
  final int number;

  /// How much of the tuition has to be paid by then.
  final double share;

  /// Null until UIU's calendar has it.
  final DateTime? date;

  /// The least that has to be paid by then, from the first payment on.
  final double minimum;

  /// What is still missing for it, with what the dates before it take.
  final double left;

  /// The same without those.
  final double part;
  const Installment(this.number, this.share, this.date,
      {required this.minimum, required this.left, required this.part});

  String get name => switch (number) {
        0 => 'At registration',
        1 => '1st installment',
        2 => '2nd installment',
        _ => '3rd installment',
      };
}

/// What a trimester's [fees] and a [balance] mean for each of UIU's dates.
///
/// Whatever is open besides the fees, such as a fine, [other] or from an earlier
/// trimester, is due at once, and an advance is taken off.
List<Installment> installmentsFor(
  TrimesterFees fees, {
  required double balance,
  double other = 0,
  double registration = 0,
  Map<int, DateTime> dates = const {},
}) {
  // In whole taka, enough to pass; the margin is for rounding errors.
  double whole(double amount) => math.max(0, amount - 0.01).ceilToDouble();
  final out = <Installment>[];
  var before = 0.0;
  for (var n = registration > 0 ? 0 : 1; n <= installmentShares.length; n++) {
    final share = n == 0 ? 0.0 : installmentShares[n - 1];
    final minimum = fees.minimumBy(share, registration: registration);
    final left = whole(balance - (fees.total - minimum));
    // Nothing new to pay by then, but not paid either: only the date before it
    // matters.
    if (left == 0 || left > before) {
      out.add(Installment(n, share, dates[n],
          minimum: whole(minimum + other), left: left, part: left - before));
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

  /// What the student had to pay at registration, 0 for most.
  final double registration;
  const PaymentPlan(this.fees, this.balance, this.installments, this.today,
      {this.registration = 0});

  double get billed => fees.total + fees.other;

  /// What was paid for this trimester; negative while something is open from
  /// before.
  double get paid => billed - balance;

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
  final calendar = ref.watch(termCalendarProvider(termCode(fees.term)));
  final registration = registrationPayment(
      ref.watch(homeProvider.select((s) => s.dataOrNull?.roll)));
  final balance = bill.balance ?? 0;
  return PaymentPlan(
    fees,
    balance,
    [
      for (final i in installmentsFor(
        fees,
        balance: balance,
        other: fees.other,
        registration: registration,
        dates: {
          for (final d in calendar?.installmentDeadlines ?? const <Never>[])
            d.ordinal: d.deadline,
        },
      ))
        // The payment at registration only matters while it is open.
        if (i.number > 0 || i.left > 0) i
    ],
    ref.watch(todayProvider),
    registration: registration,
  );
});
