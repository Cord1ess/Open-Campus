// What the CSE department asks for before a course, from its course offering for
// Spring 2027 (signed 15 December 2026), compared with the one for Summer 2026 and
// the curriculum of 2026. It changes from time to time: CSE 4509 had prerequisites
// before. So it is only ever a warning.
//
// Left out: CSE 4327, which the sheet says requires itself.

import '../../core/domain/course_code.dart';
import '../academics/course_history_model.dart';
import 'course_equivalents.dart';
import 'transcript.dart';

const _needs = {
  'ENG 1013': ['ENG 1011'],
  'CSE 1111': ['CSE 1110'],
  'CSE 1112': ['CSE 1110'],
  'MATH 2183': ['MATH 1151'],
  'MATH 2201': ['MATH 1151'],
  'MATH 2205': ['MATH 1151'],
  'CSE 2215': ['CSE 1111'],
  'CSE 2216': ['CSE 1112'],
  'CSE 1115': ['CSE 2215'],
  'CSE 1116': ['CSE 2216'],
  'CSE 4165': ['CSE 1115', 'CSE 1116'],
  'CSE 2217': ['CSE 2215'],
  'CSE 2218': ['CSE 2216'],
  'CSE 3521': ['CSE 2215'],
  'CSE 3522': ['CSE 2216'],
  'EEE 2123': ['EEE 2113'],
  'CSE 3313': ['CSE 1325'],
  'CSE 2118': ['CSE 1116'],
  'CSE 3811': ['MATH 2205', 'CSE 2217'],
  'CSE 3812': ['MATH 2205', 'CSE 2218'],
  'CSE 3411': ['CSE 3521'],
  'CSE 3412': ['CSE 3522'],
  'CSE 4325': ['CSE 3313'],
  'CSE 4326': ['EEE 2124'],
  'CSE 3421': ['CSE 3411'],
  'CSE 3422': ['CSE 3412'],
  'CSE 4889': ['CSE 3811', 'CSE 3812'],
  'PMG 4101': ['CSE 3411'],
  'CSE 3711': ['CSE 2217'],
  'CSE 4531': ['CSE 3711', 'CSE 4509'],
  'CSE 4000B': ['CSE 4000A'],
  'CSE 4000C': ['CSE 4000A', 'CSE 4000B'],
  'CSE 4125': ['CSE 4531'],
  'CSE 4121': ['CSE 4531'],
  'CSE 4777': ['CSE 4531'],
  'CSE 4587': ['CSE 4509', 'CSE 3711'],
  'CSE 4181': ['CSE 4165'],
  'CSE 4495': ['CSE 3421'],
  'CSE 4379': ['CSE 4325'],
  'CSE 4337': ['CSE 4325'],
  'CSE 4813': ['CSE 4889'],
  'CSE 4815': ['CSE 4889'],
  'CSE 4817': ['CSE 4889'],
  'CSE 4883': ['CSE 4889'],
  'CSE 4811': ['CSE 4889'],
  'CSE 4133': ['CSE 3411'],
  'CSE 4949': ['CSE 3421'],
};

const _minimumCredits = {'CSE 4000A': 85.0, 'CSE 4451': 70.0};

final _needsByKey = {
  for (final e in _needs.entries) normalizeCourseCode(e.key): e.value,
};

/// The normalized codes of the courses that come right before [code] (normalized).
Iterable<String> prerequisitesOf(String code) =>
    (_needsByKey[code] ?? const <String>[]).map(normalizeCourseCode);

final _creditsByKey = {
  for (final e in _minimumCredits.entries) normalizeCourseCode(e.key): e.value,
};

final _cse = RegExp(r'computer science|\b(bs)?cse\b', caseSensitive: false);

/// What a student still lacks for a course.
class MissingBefore {
  /// Courses that weren't passed, as the department writes them.
  final List<String> courses;

  /// Those of them that are being taken this trimester.
  final Set<String> running;

  /// Credits that have to be completed. Null if there are enough.
  final double? credits;
  const MissingBefore(this.courses, this.running, this.credits);
}

/// Whether the prerequisites above are those of the student's programme.
bool hasPrerequisites(CourseHistoryData history) =>
    _cse.hasMatch(history.program ?? '');

/// Null if nothing is missing, or nothing is known about the course [code]
/// (normalized).
MissingBefore? missingBefore(String code, Transcript transcript) {
  if (!hasPrerequisites(transcript.history)) return null;
  final courses = [
    for (final c in _needsByKey[code] ?? const <String>[])
      if (!codesOf(c).any(transcript.hasPassed)) c,
  ];
  final minimum = _creditsByKey[code];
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
