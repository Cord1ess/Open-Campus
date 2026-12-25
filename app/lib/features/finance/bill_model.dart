// Bill model — mirrors GET /student/bill.

import 'dart:math' as math;

import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../core/json/json_read.dart';

const _monthByAbbr = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  // Full names too, in case a locale/config renders them.
  'january': 1, 'february': 2, 'march': 3, 'april': 4, 'june': 6,
  'july': 7, 'august': 8, 'september': 9, 'october': 10, 'november': 11,
  'december': 12,
};

final _namedMonthDate =
    RegExp(r'^(\d{1,2})[-/\s]([A-Za-z]{3,})[-/\s](\d{2,4})$');
final _isoDate = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$');
final _dayFirstDate = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{2,4})$');

int? _normYear(int y) {
  if (y >= 1000) return y; // 4-digit
  if (y < 100) return 2000 + y; // 2-digit -> 2000-based (no pre-2000 records)
  return null;
}

/// Parse a UCAM bill date into a DateTime, defensively across the formats
/// different accounts / config could produce:
///   "25-Feb-26" / "25-Feb-2026"    (day-month-year, the common form)
///   "25/02/2026" / "25-02-26"      (numeric day-month-year)
///   "2026-02-25"                    (ISO year-month-day)
/// Returns null if absent or unrecognizable (callers sort those to the end).
DateTime? _parseBillDate(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;

  // 1) DD-MMM-YY(YY) with a month NAME.
  var m = _namedMonthDate.firstMatch(s);
  if (m != null) {
    final day = int.tryParse(m.group(1)!);
    final month = _monthByAbbr[m.group(2)!.toLowerCase()];
    final year = int.tryParse(m.group(3)!);
    if (day != null && month != null && year != null) {
      final y = _normYear(year);
      if (y != null) return _safeDate(y, month, day);
    }
  }
  // 2) ISO YYYY-MM-DD.
  m = _isoDate.firstMatch(s);
  if (m != null) {
    return _safeDate(
        int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  }
  // 3) Numeric DD-MM-YY(YY) (day first, as UCAM is BD-locale).
  m = _dayFirstDate.firstMatch(s);
  if (m != null) {
    final day = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    final year = _normYear(int.parse(m.group(3)!));
    if (year != null) return _safeDate(year, month, day);
  }
  return null;
}

/// Build a DateTime only if the components are in range, else null (so a stray
/// "31-02-26" doesn't silently roll over to March and reorder the statement).
DateTime? _safeDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final d = DateTime(year, month, day);
  return (d.year == year && d.month == month && d.day == day) ? d : null;
}

/// What a bill row represents. UCAM rows come in three real shapes:
///   payment    — money received (payment column set)
///   charge     — a fee billed (amount column set)
///   adjustment — a waiver/discount/reversal with no amount or payment, only a
///                discount value (e.g. "Retake Discount -8,287.5"). These vary a
///                lot between students, so they get their own kind rather than
///                being mistaken for a zero-amount charge.
enum BillKind { payment, charge, adjustment }

class BillItem {
  final String? feeType;
  final String? courseCode;
  final double? credit;
  final double? amount;
  final double? discount;
  final double? payment;
  final String? trimester;
  final String? date;
  final String? remark;

  const BillItem({
    this.feeType,
    this.courseCode,
    this.credit,
    this.amount,
    this.discount,
    this.payment,
    this.trimester,
    this.date,
    this.remark,
  });

  /// Classify robustly for any account. A payment is anything with a non-zero
  /// payment value; a row with a real charge amount is a charge; anything left
  /// that carries only a discount/waiver is an adjustment. Rows with none of
  /// the three still default to charge (so they're at least shown), but their
  /// amount will render as "—".
  BillKind get kind {
    if ((payment ?? 0).abs() > 0) return BillKind.payment;
    if ((amount ?? 0).abs() > 0) return BillKind.charge;
    if ((discount ?? 0).abs() > 0) return BillKind.adjustment;
    return BillKind.charge;
  }

  bool get isPayment => kind == BillKind.payment;
  bool get isAdjustment => kind == BillKind.adjustment;

  /// The waiver on this row as a positive amount (UCAM stores it negative). On a
  /// line of its own, a positive one takes an earlier waiver back.
  double get waiver => isAdjustment ? -discount! : (discount ?? 0).abs();

  /// The billed amount less the waiver on the same row.
  double get netCharge => (amount ?? 0) - waiver;

  /// The signed amount this row moves against the balance: payments and
  /// waivers/discounts REDUCE what's owed (negative), charges INCREASE it.
  double get signedAmount => switch (kind) {
        BillKind.payment => -(payment ?? 0).abs(),
        BillKind.adjustment => -waiver,
        BillKind.charge => netCharge,
      };

  /// Parse UCAM's date (e.g. "25-Feb-26") into a DateTime for chronological
  /// ordering. Null if absent/unparseable (sorts to the end).
  DateTime? get parsedDate => _parseBillDate(date);

  factory BillItem.fromJson(Map<String, dynamic> j) => BillItem(
        feeType: readString(j['fee_type']),
        courseCode: readString(j['course_code']),
        credit: readDouble(j['credit']),
        amount: readDouble(j['amount']),
        discount: readDouble(j['discount']),
        payment: readDouble(j['payment']),
        trimester: readString(j['trimester']),
        date: readString(j['date']),
        remark: readString(j['remark']),
      );
}

/// An online-payment method UCAM accepts (display only — the app deep-links to
/// UCAM's own payment page rather than handling money).
class PaymentMethod {
  final String code; // "bk", "vs", "ms", "nx", "mx"
  final String name; // "bKash", "Visa", ...
  const PaymentMethod({required this.code, required this.name});

  factory PaymentMethod.fromJson(Map<String, dynamic> j) => PaymentMethod(
        code: readString(j['code']) ?? '',
        name: readString(j['name']) ?? '',
      );
}

class BillData {
  final double? totalBilled;
  final double? totalDiscount;
  final double? totalPaid;
  final double? balance; // >0 due, <0 advance
  final List<BillItem> items;
  final List<PaymentMethod> paymentMethods;

  BillData({
    this.totalBilled,
    this.totalDiscount,
    this.totalPaid,
    this.balance,
    this.items = const [],
    this.paymentMethods = const [],
  });

  bool get hasDue => (balance ?? 0) > 0;

  /// Total waivers as a positive amount.
  double? get waived => totalDiscount?.abs();

  /// Bucket for transactions that have no trimester and no billed term to
  /// attach to (a student who has only made payments so far).
  static const paymentsBucket = 'Payments';

  static String? _termOf(BillItem i) {
    final term = i.trimester?.trim();
    return term == null || term.isEmpty ? null : term;
  }

  /// A statement view: every transaction grouped under the trimester it belongs
  /// to, newest trimester first, and within each trimester a single
  /// date-descending stream of bills AND payments interleaved (as UCAM shows).
  ///
  /// Bills carry an explicit trimester. Payments do NOT (UCAM leaves the term
  /// blank on a payment), so each payment is assigned to the trimester it
  /// *follows* chronologically: the most recent term whose bills predate the
  /// payment. A payment made before any billed term falls into the earliest
  /// term. This reconstructs UCAM's own layout, which the flat feed lost.
  late final Map<String, List<BillItem>> statementByTrimester =
      _buildStatement();

  Map<String, List<BillItem>> _buildStatement() {
    // UCAM lists newest first, so on equal dates a higher index is older.
    final rows = [
      for (final (i, item) in items.indexed)
        (item: item, date: item.parsedDate, index: i),
    ];

    // Oldest first. Undated rows count as oldest here, so a payment without a
    // date lands in an existing term rather than jumping to the newest.
    final ascending = [...rows]..sort((a, b) {
        final byDate = _compareDates(a.date, b.date);
        return byDate != 0 ? byDate : b.index.compareTo(a.index);
      });

    // Walk oldest to newest, assigning rows without a term to the last one
    // billed; anything before the first bill goes to that first term.
    String? current;
    for (final row in ascending) {
      if (row.item.isPayment) continue;
      current = _termOf(row.item);
      if (current != null) break;
    }
    final buckets =
        <String, List<({BillItem item, DateTime? date, int index})>>{};
    for (final row in ascending) {
      final term = _termOf(row.item);
      if (term != null && !row.item.isPayment) current = term;
      (buckets[term ?? current ?? paymentsBucket] ??= []).add(row);
    }

    // Terms by their latest transaction, newest first. The list is ascending, so
    // that is the last row (null only if the whole bucket is undated).
    final latest = {
      for (final e in buckets.entries) e.key: e.value.last.date,
    };
    final keys = buckets.keys.toList()
      ..sort((a, b) => _compareDates(latest[b], latest[a]));

    return {
      for (final key in keys)
        key: [
          // Undated rows lead, in UCAM's order; then newest first.
          for (final row in buckets[key]!.reversed)
            if (row.date == null) row.item,
          for (final row in buckets[key]!.reversed)
            if (row.date != null) row.item,
        ],
    };
  }

  /// Orders dates ascending with null first.
  static int _compareDates(DateTime? a, DateTime? b) {
    if (a == null || b == null) {
      return a == b ? 0 : (a == null ? -1 : 1);
    }
    return a.compareTo(b);
  }

  /// The most recent billed trimester, in whichever format this account's rows
  /// name it.
  String? get currentTrimester {
    String? newest;
    for (final i in items) {
      final term = _termOf(i);
      if (term == null) continue;
      if (newest == null || termCode(term) > termCode(newest)) newest = term;
    }
    return newest;
  }

  /// The fees of each billed trimester, newest first.
  late final List<TermFees> fees = [
    for (final term
        in {for (final i in items) _termOf(i)}.nonNulls.toList()
          ..sort((a, b) => termCode(b).compareTo(termCode(a))))
      TermFees(term, [
        for (final i in items)
          if (_termOf(i) == term) i
      ]),
  ].where((f) => f.tuition + f.trimesterFee > 0).toList();

  TermFees? get latestFees => fees.firstOrNull;

  /// Newest first.
  late final List<BillItem> payments = [
    for (final rows in statementByTrimester.values)
      for (final i in rows)
        if (i.isPayment) i
  ];

  /// The newest trimester that shows what a credit costs this student.
  TermFees? get pricedFees =>
      fees.where((f) => f.perCredit != null).firstOrNull;

  /// What is still open of each trimester, by its name in [statementByTrimester].
  /// Money goes to the oldest debt first, so whatever is open is of the newest.
  late final Map<String, double> openByTrimester = () {
    final sums = {
      for (final e in statementByTrimester.entries) e.key: BillSums(e.value),
    };
    double rest = balance ?? sums.values.fold(0.0, (sum, s) => sum + s.net);
    final open = <String, double>{};
    for (final MapEntry(key: term, value: s) in sums.entries) {
      final left = math.max(0.0, math.min(rest, s.billed - s.waived));
      open[term] = left;
      rest -= left;
    }
    return open;
  }();

  factory BillData.fromJson(Map<String, dynamic> j) => BillData(
        totalBilled: readDouble(j['total_billed']),
        totalDiscount: readDouble(j['total_discount']),
        totalPaid: readDouble(j['total_paid']),
        balance: readDouble(j['balance']),
        items: readList(j['items'], BillItem.fromJson),
        paymentMethods: readList(j['payment_methods'], PaymentMethod.fromJson),
      );
}

/// What a list of bill rows adds up to. Waivers count as such whether they are
/// on a charge or on a line of their own.
class BillSums {
  BillSums(List<BillItem> items) {
    for (final i in items) {
      switch (i.kind) {
        case BillKind.charge:
          billed += i.amount ?? 0;
          waived += i.waiver;
        case BillKind.payment:
          paid += (i.payment ?? 0).abs();
        case BillKind.adjustment:
          waived += i.waiver;
      }
    }
  }

  double billed = 0;
  double waived = 0;
  double paid = 0;

  /// Still to be paid; negative when there was more paid than billed.
  double get net => billed - waived - paid;
}

/// What a trimester costs, from its rows on the bill.
class TermFees with TrimesterFees {
  final String term;

  /// Credits taken, and what one of them costs this student.
  double credits = 0;
  double? perCredit;

  @override
  double tuition = 0;
  @override
  double trimesterFee = 0;

  /// Fines, admission and the like, which are due at once.
  double other = 0;
  @override
  double retakeDiscount = 0;
  @override
  double waived = 0;

  /// The credits of each course on the bill, by its code there.
  final Map<String, double> courses = {};

  TermFees(this.term, List<BillItem> rows) {
    final prices = <double, int>{};
    for (final r in rows) {
      final type = r.feeType?.toLowerCase() ?? '';
      final amount = r.amount ?? 0;
      if (r.isPayment) continue;
      if (type.contains('retake')) {
        retakeDiscount += r.waiver;
      } else {
        waived += r.waiver;
      }
      if (r.isAdjustment) continue;
      if (type.contains('trimester') || type.contains('semester')) {
        trimesterFee += amount;
      } else if (r.courseCode != null || type.contains('tuition')) {
        tuition += amount;
        final credit = r.credit ?? 0;
        if (amount < 0) {
          // A dropped course, given back.
          credits -= credit;
          courses.remove(r.courseCode);
          continue;
        }
        credits += credit;
        if (r.courseCode case final code?) courses[code] = credit;
        if (credit > 0 && amount > 0) {
          final price = amount / credit;
          prices[price] = (prices[price] ?? 0) + 1;
        }
      } else {
        other += amount;
      }
    }
    if (prices.isNotEmpty) {
      perCredit =
          prices.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }
  }
}
