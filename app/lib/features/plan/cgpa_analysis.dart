import '../../core/domain/course_code.dart';
import '../../core/domain/term_code.dart';
import '../academics/course_history_model.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'transcript.dart';

/// A trimester with its result.
typedef TermResult = ({String name, double gpa, double? cgpa, double credits});

/// The average of some of the courses.
typedef GroupAverage = ({
  String name,
  double average,
  double credits,
  int courses
});

/// What taking a course again did to the CGPA.
typedef RetakeEffect = ({
  HistoryCourse first,
  HistoryCourse latest,
  double change
});

/// What the CGPA is made of, from the course history alone.
class CgpaAnalysis {
  /// Oldest first.
  final List<TermResult> terms;

  /// By how much each course lifts the CGPA or pulls it down, the most helpful
  /// first. Together they are 0.
  final List<({HistoryCourse course, double share})> shares;

  /// The best first.
  final List<GroupAverage> subjects;
  final List<GroupAverage> kinds;
  final List<RetakeEffect> retakes;

  /// Of all [retakes] together.
  final double retakeChange;
  const CgpaAnalysis._(this.terms, this.shares, this.subjects, this.kinds,
      this.retakes, this.retakeChange);

  /// With fewer trimesters credits and GPA say nothing about each other.
  static const enoughTerms = 5;

  /// Whether [terms] can be compared by their credits.
  bool get hasLoads =>
      terms.length >= enoughTerms &&
      {for (final t in terms) t.credits}.length > 1;

  factory CgpaAnalysis.of(Transcript transcript) {
    final courses = transcript.counted.toList();
    final cgpa = transcript.cgpaWith(const []) ?? 0;
    final all = transcript.creditsCounted;

    // What each retaken course would count with its first grade.
    CourseGrade firstOf(List<HistoryCourse> attempts) =>
        gradeOf(attempts.first, attempts.first.point!);
    final repeated = transcript.repeated.toList();

    return CgpaAnalysis._(
      termsOf(transcript.history),
      [
        for (final c in courses)
          (
            course: c,
            share: all <= 0 ? 0.0 : c.credit! * (c.point! - cgpa) / all,
          ),
      ]..sort((a, b) => b.share.compareTo(a.share)),
      _averages(courses, _subject)
        ..sort((a, b) => b.average.compareTo(a.average)),
      _averages(courses, (c) => CourseKind.of(c).label)
        ..sort((a, b) => b.average.compareTo(a.average)),
      [
        for (final attempts in repeated)
          (
            first: attempts.first,
            latest: attempts.last,
            change: -transcript.gainWith([firstOf(attempts)]),
          ),
      ]..sort((a, b) => b.change.compareTo(a.change)),
      -transcript.gainWith(repeated.map(firstOf)),
    );
  }

  /// Oldest first.
  static List<TermResult> termsOf(CourseHistoryData history) {
    final taken = <int, double>{};
    for (final c in history.courses) {
      final term = termCode(c.trimester);
      taken[term] = (taken[term] ?? 0) + (c.credit ?? 0);
    }
    final terms = [
      for (final t in history.trimesterGpas)
        if (t.gpa != null) (code: termCode(t.trimester), of: t),
    ]..sort((a, b) => a.code.compareTo(b.code));
    return [
      for (final (:code, :of) in terms)
        (
          name: termName(code) ?? of.trimester ?? '',
          gpa: of.gpa!,
          cgpa: of.cgpa,
          credits: of.credit ?? taken[code] ?? 0,
        ),
    ];
  }

  static final _letters = RegExp(r'^[A-Z]+');

  static String _subject(HistoryCourse c) =>
      _letters.stringMatch(normalizeCourseCode(c.courseCode!)) ?? 'Other';

  static List<GroupAverage> _averages(
      List<HistoryCourse> courses, String Function(HistoryCourse) group) {
    final groups = <String, List<HistoryCourse>>{};
    for (final c in courses) {
      (groups[group(c)] ??= []).add(c);
    }
    return [
      for (final MapEntry(key: name, value: of) in groups.entries)
        if (of.fold(0.0, (sum, c) => sum + c.credit!) case final credits)
          (
            name: name,
            average:
                of.fold(0.0, (sum, c) => sum + c.credit! * c.point!) / credits,
            credits: credits,
            courses: of.length,
          ),
    ];
  }
}
