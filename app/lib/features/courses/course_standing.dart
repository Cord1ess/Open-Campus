import 'dart:math' as math;

import '../../core/domain/grading.dart';
import '../academics/marks_model.dart';

/// Where a course stands while its marks come in, on UIU's scale of 100.
class CourseStanding {
  /// Marks earned.
  final double got;

  /// What the assessments entered so far were out of.
  final double outOf;
  const CourseStanding(this.got, this.outOf);

  /// Null before anything is entered.
  static CourseStanding? of(CourseMarks? marks) {
    if (marks == null) return null;
    var got = 0.0, outOf = 0.0;
    for (final c in marks.components) {
      final max = c.max;
      if (max == null || (c.obtained == null && !c.absent)) continue;
      got += c.obtained ?? 0;
      outOf += max;
    }
    return outOf <= 0 ? null : CourseStanding(got, outOf);
  }

  double get percent => got / outOf * 100;

  /// Marks not given out yet.
  double get left => math.max(0, 100 - outOf);

  bool get complete => left < 0.01;

  /// The grade if the rest goes as it went so far.
  Grade get pace => gradeFor(percent);

  /// For each grade that can still be reached, best first, how many of the
  /// marks [left] it takes. Ends with the first that is already certain.
  List<({Grade grade, double needs})> get goals {
    final out = <({Grade grade, double needs})>[];
    for (final g in uiuGrades) {
      final needs = g.minMark - got;
      if (needs > left + 0.001) continue;
      out.add((grade: g, needs: math.max(0, needs)));
      if (needs <= 0) break;
    }
    return out;
  }
}

/// UIU rounds a total to the nearest mark before grading it.
Grade gradeFor(double percent) =>
    uiuGrades.firstWhere((g) => percent.round() >= g.minMark,
        orElse: () => uiuGrades.last);
