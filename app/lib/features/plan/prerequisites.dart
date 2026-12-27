import '../../core/domain/course_code.dart';
import 'course_equivalents.dart';
import 'transcript.dart';

/// What a student still lacks for a course.
class MissingBefore {
  /// Courses that weren't passed, as the curriculum writes them.
  final List<String> courses;

  /// Those of them that are being taken this trimester.
  final Set<String> running;

  /// Credits that have to be completed. Null if there are enough.
  final double? credits;
  const MissingBefore(this.courses, this.running, this.credits);
}

/// What a department asks for before a course. It changes from time to time, so it
/// is only ever a warning.
class Prerequisites {
  final Map<String, List<String>> _needs;
  final Map<String, double> _credits;

  Prerequisites(Map<String, List<String>> needs,
      {Map<String, double> minimumCredits = const {}})
      : _needs = {
          for (final e in needs.entries) normalizeCourseCode(e.key): e.value,
        },
        _credits = {
          for (final e in minimumCredits.entries)
            normalizeCourseCode(e.key): e.value,
        };

  /// The normalized codes of the courses that come right before [code]
  /// (normalized).
  Iterable<String> before(String code) =>
      (_needs[code] ?? const <String>[]).map(normalizeCourseCode);

  /// Null if nothing is missing, or nothing is known about the course [code]
  /// (normalized).
  MissingBefore? missing(String code, Transcript transcript) {
    final courses = [
      for (final c in _needs[code] ?? const <String>[])
        if (!codesOf(c).any(transcript.hasPassed)) c,
    ];
    final minimum = _credits[code];
    final done = transcript.history.completedCredits;
    final credits =
        minimum != null && done != null && done < minimum ? minimum : null;
    if (courses.isEmpty && credits == null) return null;
    return MissingBefore(
      courses,
      {
        for (final c in courses)
          if (codesOf(c).any(transcript.isRunning)) c,
      },
      credits,
    );
  }
}
