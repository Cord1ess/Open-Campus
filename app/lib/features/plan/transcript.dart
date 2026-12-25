import '../../core/domain/course_code.dart';
import '../../core/domain/term_code.dart';
import '../academics/course_history_model.dart';

/// A grade a course might end with.
typedef CourseGrade = ({String code, double credits, double point});

/// What the CGPA is made of: every graded course once, with its latest attempt,
/// as UCAM counts it.
class Transcript {
  final CourseHistoryData history;
  final Map<String, HistoryCourse> _counted = {};
  final Map<String, int> _attempts = {};
  final Set<String> _running = {};

  /// Quality points and the credits they are divided by.
  double _points = 0;
  double _credits = 0;

  /// Whether the courses add up to the CGPA UCAM gives. If not, the
  /// calculations start from that CGPA instead.
  bool _exact = false;

  Transcript(this.history) {
    for (final c in history.courses) {
      final code = normalizeCourseCode(c.courseCode ?? '');
      if (c.isRunning) _running.add(code);
      if (code.isEmpty || c.isRunning || c.point == null) continue;
      if ((c.credit ?? 0) <= 0) continue;
      _attempts[code] = (_attempts[code] ?? 0) + 1;
      final before = _counted[code];
      if (before == null ||
          termCode(c.trimester) >= termCode(before.trimester)) {
        _counted[code] = c;
      }
    }
    for (final c in _counted.values) {
      _credits += c.credit!;
      _points += c.credit! * c.point!;
    }
    final cgpa = history.cgpa, completed = history.completedCredits;
    _exact = _credits > 0 &&
        (cgpa == null || (_points / _credits - cgpa).abs() < 0.0101);
    if (!_exact) {
      _credits = completed ?? 0;
      _points = (cgpa ?? 0) * _credits;
    }
  }

  /// How often a course, by its normalized code, was graded so far.
  int attempts(String code) => _attempts[code] ?? 0;

  /// Whether a course, by its normalized code, is taken this trimester.
  bool isRunning(String code) => _running.contains(code);

  /// The latest graded attempt of each course.
  Iterable<HistoryCourse> get counted => _counted.values;

  /// The CGPA once [grades] are in, each in place of an earlier attempt. Null
  /// without any grade at all.
  double? cgpaWith(Iterable<CourseGrade> grades) {
    final (points, credits) = _with(grades);
    return credits <= 0 ? null : points / credits;
  }

  (double points, double credits) _with(Iterable<CourseGrade> grades) {
    var points = _points, credits = _credits;
    for (final g in grades) {
      final before = _counted[normalizeCourseCode(g.code)];
      if (before != null) {
        points -= before.credit! * before.point!;
        // Without the exact sum, a failed course isn't in the credits.
        if (_exact || before.point! > 0) credits -= before.credit!;
      }
      points += g.credits * g.point;
      credits += g.credits;
    }
    return (points, credits);
  }

  /// What the CGPA would gain if an earlier course were an A.
  double gainFrom(HistoryCourse c) =>
      (cgpaWith([(code: c.courseCode!, credits: c.credit!, point: 4)]) ?? 0) -
      (cgpaWith(const []) ?? 0);

  /// The credits still to take for the degree, the running ones included. Null
  /// if UCAM doesn't say.
  double? get creditsLeft {
    final all = history.degreeRequirement, done = history.completedCredits;
    return all == null || done == null || all <= done ? null : all - done;
  }

  /// The average over [creditsLeft] that ends in a CGPA of [goal], and the best
  /// CGPA that is still possible.
  ({double needed, double best})? towards(double goal) {
    final left = creditsLeft;
    if (left == null) return null;
    // A failed course is among those left; retaking it replaces the F.
    final failed = !_exact
        ? 0.0
        : counted.fold(0.0, (sum, c) => c.point! > 0 ? sum : sum + c.credit!);
    final total = _credits - failed + left;
    return (
      needed: (goal * total - _points) / left,
      best: (_points + 4 * left) / total,
    );
  }
}
