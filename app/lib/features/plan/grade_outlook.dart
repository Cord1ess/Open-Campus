import 'dart:math' as math;

import '../../core/domain/attendance_rules.dart';
import '../../core/domain/fees.dart';
import '../../core/domain/grading.dart';
import '../academics/course_history_model.dart';
import '../courses/course_standing.dart';

/// Where a grade or an average might end: if things go worse, as so far, better.
typedef GradeRange = ({double low, double likely, double high});

GradeRange exactly(double point) => (low: point, likely: point, high: point);

/// How many points out of 100 the rest of a course may go worse or better.
const outlookSwing = 10;

extension StandingOutlook on CourseStanding {
  /// The grade if the marks that are [left] go as so far, or [outlookSwing]
  /// points worse or better.
  GradeRange get outlook {
    double at(int swing) => gradeFor(complete
            ? percent
            : got + left * (percent + swing).clamp(0, 100) / 100)
        .point;
    return (low: at(-outlookSwing), likely: pace.point, high: at(outlookSwing));
  }
}

enum CourseKind {
  theory('Theory'),
  lab('Labs'),
  project('Project');

  final String label;
  const CourseKind(this.label);

  static CourseKind of(HistoryCourse c) => isProjectCourse(c.courseName)
      ? project
      : isLabCourse(title: c.courseName, courseCode: c.courseCode)
          ? lab
          : theory;
}

/// What a student usually gets: the middle one of their grades, and the ones a
/// quarter from the bottom and the top.
class UsualGrades {
  final List<HistoryCourse> _graded;
  UsualGrades(Iterable<HistoryCourse> graded) : _graded = graded.toList();

  /// With fewer grades nothing is usual yet.
  static const enough = 4;

  /// Of courses of the same [kind] if there are enough, since labs go better than
  /// theory. Null without enough grades.
  GradeRange? of(CourseKind kind) {
    var points = [
      for (final c in _graded)
        if (CourseKind.of(c) == kind) c.point!
    ];
    if (points.length < enough) points = [for (final c in _graded) c.point!];
    if (points.length < enough) return null;
    points.sort();
    double at(int i) => nearestGrade(points[i]).point;
    final last = points.length - 1;
    return (
      low: at((last * 0.25).floor()),
      likely: at((last * 0.5).floor()),
      high: at((last * 0.75).ceil()),
    );
  }
}

/// The three cases of [ranges] taken together by [combine].
GradeRange? combineRanges<T>(Iterable<(T, GradeRange)> ranges,
    double? Function(List<(T, double)> points) combine) {
  double? at(double Function(GradeRange) pick) =>
      combine([for (final (of, range) in ranges) (of, pick(range))]);
  final low = at((r) => r.low),
      likely = at((r) => r.likely),
      high = at((r) => r.high);
  return low == null || likely == null || high == null
      ? null
      : (low: low, likely: likely, high: high);
}

/// How a range lies to a line it should reach.
enum LineReach {
  /// Even if things go worse.
  safe,

  /// If they go on like this.
  likely,

  /// Only if they go better.
  possible,
  beyond;

  static LineReach of(GradeRange range, double line) {
    if (_reaches(range.low, line)) return safe;
    if (_reaches(range.likely, line)) return likely;
    return _reaches(range.high, line) ? possible : beyond;
  }

  /// As the figures are shown and as UCAM rounds them, to two decimals.
  static bool _reaches(double value, double line) =>
      (value * 100).round() >= (line * 100).round();
}

/// "+0.04", "−0.12" or "0.00".
String signed(double v) {
  final text = v.abs().toStringAsFixed(2);
  return double.parse(text) == 0 ? text : '${v < 0 ? '−' : '+'}$text';
}

/// "B", or "3.10" when it is no grade.
String letterOf(double point) =>
    uiuGrades
        .where((g) => (g.point - point).abs() < 0.005)
        .firstOrNull
        ?.letter ??
    point.toStringAsFixed(2);

/// "C+ to B", or one letter.
String letterRange(GradeRange r) => math.max(r.high - r.low, 0) < 0.005
    ? letterOf(r.likely)
    : '${letterOf(r.low)} to ${letterOf(r.high)}';
