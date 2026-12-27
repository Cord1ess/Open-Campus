// UIU's fees, from its fee pages and the academic calendar's footnotes, checked
// against real bills.
//
//   • A trimester costs credits × per-credit fee + a fixed trimester fee.
//   • A course is half price the second time and full price after that. One that
//     was withdrawn was paid for and counts as a time. Waivers cover neither
//     retakes nor thesis, project and internship courses, and never the trimester
//     fee.
//   • By three dates, at least 40 %, 70 % and 100 % of the tuition after waivers
//     have to be paid; the trimester fee can wait for the last one. Missing a date
//     costs ৳500.
//   • Who was admitted in 252 or later pays ৳20,000 at registration. The shares are
//     then of what is left of tuition and trimester fee together, as in the example
//     UIU gives in its payment policy.

import 'dart:math' as math;

const installmentShares = [0.4, 0.7, 1.0];
const double missedDateFine = 500;

/// What UIU publishes, for students without a bill yet.
const double usualPerCredit = 6500, usualTrimesterFee = 6500;

final _studentId = RegExp(r'^\d{3}(\d{2}[1-3])\d{3,4}$');

/// The trimester a student was admitted in, from their ID: program (3 digits),
/// trimester (3), serial (3-4), so "0112330123" was admitted in 233 (Fall 2023).
/// Null if the ID doesn't have that form.
int? admissionTerm(String? studentId) {
  final m = _studentId.firstMatch(studentId?.trim() ?? '');
  return m == null ? null : int.parse(m.group(1)!);
}

/// What a student has to pay when they register, before the instalments.
double registrationPayment(String? studentId) =>
    (admissionTerm(studentId) ?? 0) >= 252 ? 20000 : 0;

/// What a trimester's fees are made of.
mixin TrimesterFees {
  double get tuition;
  double get trimesterFee;
  double get retakeDiscount;
  double get waived;

  double get total => tuition + trimesterFee - retakeDiscount - waived;

  /// The tuition after what is taken off.
  double get netTuition => math.max(0, tuition - retakeDiscount - waived);

  /// The least that has to be paid by the time [share] is due, from the first
  /// payment on.
  double minimumBy(double share, {double registration = 0}) {
    if (share >= 1) return total;
    if (registration <= 0) return share * netTuition;
    return math.min(total, registration) +
        share * math.max(0, total - registration);
  }
}

/// A course as far as its price goes.
class FeeCourse {
  final double credits;

  /// Half price.
  final bool firstRetake;

  /// Whether a tuition waiver covers it.
  final bool waivable;
  const FeeCourse(this.credits,
      {this.firstRetake = false, this.waivable = true});
}

/// What a trimester costs.
class FeeEstimate with TrimesterFees {
  @override
  final double tuition;
  @override
  final double trimesterFee;
  @override
  final double retakeDiscount;
  @override
  final double waived;
  const FeeEstimate(
      this.tuition, this.trimesterFee, this.retakeDiscount, this.waived);

  /// [waiver] is the share of the tuition that is waived, from 0 to 1.
  factory FeeEstimate.of(Iterable<FeeCourse> courses,
      {required double perCredit,
      required double trimesterFee,
      double waiver = 0}) {
    double cost(bool Function(FeeCourse) which) =>
        perCredit * courses.where(which).fold(0.0, (sum, c) => sum + c.credits);
    return FeeEstimate(
      cost((_) => true),
      trimesterFee,
      cost((c) => c.firstRetake) / 2,
      cost((c) => c.waivable) * waiver,
    );
  }
}

final _project = RegExp(
    r'\b(design project|fydp|thesis|internship|project\s*/)|^project\b(?! man)',
    caseSensitive: false);

/// Whether a course is the final project, a thesis or an internship.
bool isProjectCourse(String? title) => _project.hasMatch(title ?? '');
