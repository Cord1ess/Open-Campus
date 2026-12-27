// UIU grading domain — the custom grade scale and GPA/CGPA math. Single source of
// truth so the calculator, projections, and charts all agree.

/// One band of the UIU letter-grade scale.
class Grade {
  final String letter;
  final double point;
  final int minMark; // inclusive lower bound of the marks band
  final int maxMark;
  final String assessment;
  const Grade(
      this.letter, this.point, this.minMark, this.maxMark, this.assessment);
}

/// The full UIU scale, best-to-worst.
const uiuGrades = <Grade>[
  Grade('A', 4.00, 90, 100, 'Outstanding'),
  Grade('A-', 3.67, 86, 89, 'Excellent'),
  Grade('B+', 3.33, 82, 85, 'Very Good'),
  Grade('B', 3.00, 78, 81, 'Good'),
  Grade('B-', 2.67, 74, 77, 'Above Average'),
  Grade('C+', 2.33, 70, 73, 'Average'),
  Grade('C', 2.00, 66, 69, 'Below Average'),
  Grade('C-', 1.67, 62, 65, 'Poor'),
  Grade('D+', 1.33, 58, 61, 'Very poor'),
  Grade('D', 1.00, 55, 57, 'Pass'),
  Grade('F', 0.00, 0, 54, 'Fail'),
];

const double maxGradePoint = 4.0;

/// The average grade point of [courses], weighted by credits. Null without any.
double? weightedGpa(Iterable<({double credits, double point})> courses) {
  var credits = 0.0, points = 0.0;
  for (final c in courses) {
    credits += c.credits;
    points += c.credits * c.point;
  }
  return credits == 0 ? null : points / credits;
}

/// Snap a numeric grade point to the nearest valid UIU letter (for display of a
/// "needed grade").
Grade nearestGradeAtOrAbove(double point) {
  // Smallest grade whose point >= target; falls back to A if target > 4.
  Grade best = uiuGrades.first;
  for (final g in uiuGrades.reversed) {
    if (g.point >= point - 1e-9) return g;
    best = g;
  }
  return best;
}

/// The grade whose points are closest to [point].
Grade nearestGrade(double point) => uiuGrades.reduce((a, b) =>
    (b.point - point).abs() < (a.point - point).abs() ? b : a);
