// UIU's fees, from its fee pages and the academic calendar's footnotes, checked
// against real bills.
//
//   • A trimester costs credits × per-credit fee + a fixed trimester fee.
//   • A course's first retake is half price. Waivers cover neither retakes nor
//     thesis, project and internship courses, and never the trimester fee.
//   • By three dates, 40 %, 70 % and 100 % of the fees after waivers have to be
//     paid. Who was admitted in 252 or later pays ৳20,000 at registration, and the
//     shares are of the rest. Missing a date costs ৳500.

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

/// How much of [balance] has to be paid by the time [share] of the trimester's
/// [fees] is due. What is still open from earlier counts in full, and an advance
/// is taken off.
double dueBy(double share,
    {required double balance, required double fees, double registration = 0}) {
  final later = (1 - share) * math.max(0, fees - registration);
  // In whole taka, enough to pass; the margin is for rounding errors.
  return math.max(0, balance - later - 0.01).ceilToDouble();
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
class FeeEstimate {
  final double tuition;
  final double trimesterFee;
  final double retakeDiscount;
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

  double get total => tuition + trimesterFee - retakeDiscount - waived;
}

final _project = RegExp(
    r'\b(design project|fydp|thesis|internship|project\s*/)|^project\b(?! man)',
    caseSensitive: false);

/// Whether a course is the final project, a thesis or an internship.
bool isProjectCourse(String? title) => _project.hasMatch(title ?? '');
