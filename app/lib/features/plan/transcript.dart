import '../../core/domain/course_code.dart';
import '../../core/domain/grading.dart';
import '../../core/domain/term_code.dart';
import '../academics/course_history_model.dart';

/// A grade a course might end with.
typedef CourseGrade = ({String code, double credits, double point});

/// What the CGPA is made of: every graded course once, with its latest attempt,
/// as UCAM counts it.
class Transcript {
  final CourseHistoryData history;
  final Map<String, HistoryCourse> _counted = {};

  /// The trimesters ([termCode]) in which each course was graded or withdrawn.
  final Map<String, List<int>> _attempts = {};
  final Map<String, HistoryCourse> _withdrawn = {};

  /// Every graded attempt of a course, oldest first.
  final Map<String, List<HistoryCourse>> _graded = {};
  final Map<String, HistoryCourse> _running = {};
  int _newestTerm = -1;

  /// Quality points and the credits they are divided by.
  double _points = 0;
  double _credits = 0;

  static final _letters = {for (final g in uiuGrades) g.letter};

  /// Whether the grade counts, unlike a withdrawn or incomplete course.
  static bool _isGraded(HistoryCourse c) =>
      c.point != null &&
      (c.grade == null || _letters.contains(c.grade!.trim().toUpperCase()));

  /// Withdrawn after it was paid for: no grade, but UIU counts it as a time taken.
  static bool _isWithdrawn(HistoryCourse c) =>
      c.grade?.trim().toUpperCase() == 'W';

  Transcript(this.history) {
    for (final c in history.courses) {
      final code = normalizeCourseCode(c.courseCode ?? '');
      final term = termCode(c.trimester);
      if (term > _newestTerm) _newestTerm = term;
      if (c.isRunning) _running[code] = c;
      if (code.isEmpty || c.isRunning) continue;
      if (_isWithdrawn(c)) {
        (_attempts[code] ??= []).add(term);
        _withdrawn[code] = c;
      }
      if (!_isGraded(c)) continue;
      if ((c.credit ?? 0) <= 0) continue;
      (_attempts[code] ??= []).add(term);
      final graded = _graded[code] ??= [];
      final later = graded.indexWhere((g) => termCode(g.trimester) > term);
      graded.insert(later < 0 ? graded.length : later, c);
      _counted[code] = graded.last;
    }
    for (final c in _counted.values) {
      _credits += c.credit!;
      _points += c.credit! * c.point!;
    }
    final cgpa = history.cgpa;
    if (cgpa != null &&
        (_credits == 0 || (_points / _credits - cgpa).abs() >= 0.0101)) {
      // The courses don't add up to UCAM's CGPA, so the calculations start from
      // that. It counts failed courses, which aren't among the completed ones;
      // without any grade it is 0, whatever credits were transferred.
      _credits = cgpa <= 0 ? 0 : (history.completedCredits ?? 0) + _failed;
      _points = cgpa * _credits;
    }
  }

  /// The credits of the courses that are still failed.
  double get _failed =>
      counted.fold(0, (sum, c) => c.point! > 0 ? sum : sum + c.credit!);

  /// How often a course, by its normalized code, was taken so far, or before the
  /// trimester [before] ([termCode]). It decides the price, so a withdrawn course
  /// counts and a running one doesn't.
  int attempts(String code, {int? before}) => (_attempts[code] ?? const [])
      .where((term) => before == null || term < before)
      .length;

  /// The part of its price a course costs the next time: half the second time,
  /// all of it before and after.
  double priceShare(String code) => attempts(code) == 1 ? 0.5 : 1;

  /// Whether a course, by its normalized code, is taken this trimester.
  bool isRunning(String code) => _running.containsKey(code);

  /// A course of this trimester by its normalized code.
  HistoryCourse? running(String code) => _running[code];

  /// How a course, by its normalized code, went last: graded, or else withdrawn.
  HistoryCourse? latest(String code) => _counted[code] ?? _withdrawn[code];

  /// Whether the latest grade of a course, by its normalized code, is a pass.
  bool hasPassed(String code) => (_counted[code]?.point ?? 0) > 0;

  /// The courses that were withdrawn and never graded.
  Iterable<HistoryCourse> get withdrawn => [
        for (final e in _withdrawn.entries)
          if (!_counted.containsKey(e.key)) e.value,
      ];

  /// Whether a course is of this trimester or was just passed, so that its
  /// registration can't be for the next one.
  bool isOfNow(String code) {
    final last = _counted[code];
    return isRunning(code) ||
        last != null &&
            last.point! > 0 &&
            termCode(last.trimester) == _newestTerm;
  }

  /// The latest graded attempt of each course.
  Iterable<HistoryCourse> get counted => _counted.values;

  /// The courses with more than one grade, each with all its attempts, oldest
  /// first.
  Iterable<List<HistoryCourse>> get repeated =>
      _graded.values.where((attempts) => attempts.length > 1);

  /// The credits the CGPA is divided by.
  double get creditsCounted => _credits;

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
        credits -= before.credit!;
      }
      points += g.credits * g.point;
      credits += g.credits;
    }
    return (points, credits);
  }

  /// What the CGPA would gain, or lose, with [grades].
  double gainWith(Iterable<CourseGrade> grades) =>
      (cgpaWith(grades) ?? 0) - (cgpaWith(const []) ?? 0);

  /// The credits still to take for the degree, the running ones included. Null
  /// if UCAM doesn't say.
  double? get creditsLeft {
    final all = history.degreeRequirement, done = history.completedCredits;
    return all == null || done == null || all <= done ? null : all - done;
  }

  /// What a degree of [degreeCredits] still takes after this trimester, if it is
  /// passed. Null if UCAM doesn't say what is completed.
  double? creditsAfterNow(double degreeCredits) {
    final done = history.completedCredits;
    if (done == null) return null;
    final left = degreeCredits - done;
    final now = [
      for (final MapEntry(key: code, value: c) in _running.entries)
        if (!hasPassed(code)) c.credit ?? 0,
    ].fold(0.0, (sum, c) => sum + c);
    return left > now ? left - now : 0;
  }

  /// The average over [creditsLeft] that ends in a CGPA of [goal], and the best
  /// CGPA that is still possible.
  ({double needed, double best})? towards(double goal) {
    final left = creditsLeft;
    if (left == null) return null;
    // A failed course is among those left; retaking it replaces the F.
    final total = _credits - (_credits > 0 ? _failed : 0) + left;
    return (
      needed: (goal * total - _points) / left,
      best: (_points + 4 * left) / total,
    );
  }
}
