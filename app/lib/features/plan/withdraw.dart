import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/domain/grading.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../academics/marks_model.dart';
import '../courses/course_standing.dart';
import '../courses/term_courses.dart';
import '../schedule/schedule_state.dart';
import 'course_equivalents.dart';
import 'degree_map.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'scholarship.dart';
import 'transcript.dart';

/// When a course of this trimester can still be left. Null if UIU's calendar
/// doesn't say.
final withdrawalProvider = Provider.autoDispose((ref) => ref
    .watch(termCalendarProvider(ref.watch(currentTermProvider)))
    ?.withdrawal);

/// From the mid-term exams to the last day to withdraw.
final canWithdrawProvider = Provider.autoDispose<bool>((ref) {
  final time = ref.watch(withdrawalProvider);
  final today = ref.watch(todayProvider);
  return time != null &&
      !today.isBefore(time.from) &&
      !today.isAfter(time.until);
});

final _midTerm = RegExp(r'\bmid', caseSensitive: false);

/// Whether the mark of the mid-term exam is among [marks].
bool hasMidMark(CourseMarks? marks) =>
    marks?.components.any(
        (c) => _midTerm.hasMatch(c.name) && (c.obtained != null || c.absent)) ??
    false;

/// [known] with a mark the student typed in. Null if that can't be: more than the
/// exam was out of, or more than 100 in all.
CourseStanding? withMark(CourseStanding? known, double got, double outOf) {
  final all = outOf + (known?.outOf ?? 0);
  if (got < 0 || outOf <= 0 || got > outOf || all > 100) return null;
  return CourseStanding(got + (known?.got ?? 0), all);
}

/// The lowest grade that passes.
final passGrade = uiuGrades.lastWhere((g) => g.point > 0);

extension Passing on CourseStanding {
  /// The marks still missing to pass, 0 once they are there.
  double get toPass => math.max(0, passGrade.minMark - got);

  bool get canPass => toPass <= left + 0.001;
}

/// How a course can end: with a grade, or left before that.
class CourseEnding {
  /// GPA of this trimester. Null if nothing else is graded or expected.
  final double? term;
  final double? cgpa;

  /// The credits that count this trimester.
  final double credits;

  /// The part of its price the course costs the next time. Null if it is passed.
  final double? nextShare;
  const CourseEnding(this.term, this.cgpa, this.credits, this.nextShare);

  bool get hasScholarshipCredits => credits >= scholarshipCredits;
}

/// What becomes of a running course: passed, failed or withdrawn.
class WithdrawChoice {
  final CourseEnding pass, fail, withdraw;
  const WithdrawChoice(this.pass, this.fail, this.withdraw);

  /// [others] are the grades to expect in the other courses, [otherCredits] the
  /// credits of all of those.
  factory WithdrawChoice.of(
    Transcript transcript,
    HistoryCourse course, {
    required double passPoint,
    required List<CourseGrade> others,
    required double otherCredits,
  }) {
    CourseEnding end(double? point) {
      final grades = [
        ...others,
        if (point != null) gradeOf(course, point),
      ];
      return CourseEnding(
        weightedGpa([
          for (final g in grades) (credits: g.credits, point: g.point),
        ]),
        transcript.cgpaWith(grades),
        otherCredits + (point == null ? 0 : course.credit!),
        // This one is over by then.
        (point ?? 0) > 0
            ? null
            : transcript.attempts(normalizeCourseCode(course.courseCode!)) == 0
                ? 0.5
                : 1,
      );
    }

    return WithdrawChoice(end(passPoint), end(0), end(null));
  }
}

/// The grade to fill in for passing: where the marks lead, or else what is usual,
/// and at least a pass.
double likelyPass(CourseStanding? standing, GradeRange? usual) => math.max(
    passGrade.point, standing?.pace.point ?? usual?.likely ?? passGrade.point);

/// The required courses of the degree that can't be taken before [key]
/// (normalized) is passed, those right after it first. Empty if it was passed
/// before.
List<MapCourse> waitingFor(DegreeMap map, Transcript transcript, String key) {
  if (transcript.hasPassed(key)) return const [];
  final open = {
    for (final g in map.groups)
      if (g.group.choose == null)
        for (final c in g.courses)
          if (!c.state.isTaken) normalizeCourseCode(c.code): c,
  };
  final found = <String>{};
  var after = {key};
  while (after.isNotEmpty) {
    after = {
      for (final other in open.keys)
        if (!found.contains(other) &&
            map.curriculum.prerequisites
                .before(other)
                .any((needed) => codesOf(needed).any(after.contains)))
          other,
    };
    found.addAll(after);
  }
  return [for (final k in found) open[k]!];
}
