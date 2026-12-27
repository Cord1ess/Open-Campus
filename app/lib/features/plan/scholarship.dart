import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../academics/course_history_model.dart';
import 'cgpa_analysis.dart';

// UIU's merit scholarship, from its page on scholarships and waivers: a GPA of
// 3.50 in the trimester just before, with 9 credits, and a place among the best of
// the programme. Written for students admitted from Spring 2025 on.

const scholarshipGpa = 3.5, scholarshipCredits = 9.0;
const _firstAdmission = 251;

/// Who gets which part of the tuition.
const scholarshipShares = [
  ('Top 2% of your programme', '100%'),
  ('The next 4%', '50%'),
  ('The next 4% after that', '25%'),
];

/// Whether these rules are for the student. Null if their ID doesn't say when they
/// were admitted.
bool? hasScholarshipRules(String? studentId) =>
    switch (admissionTerm(studentId)) {
      final term? => term >= _firstAdmission,
      null => null,
    };

/// As UCAM rounds a GPA, to two decimals.
bool reachesScholarship(double gpa) =>
    (gpa * 100).round() >= (scholarshipGpa * 100).round();

/// A finished trimester against the two conditions that can be known.
class ScholarshipTerm {
  final TermResult result;

  /// A course without its final grade loses the scholarship.
  final bool incomplete;
  const ScholarshipTerm(this.result, {required this.incomplete});

  bool get hasGpa => reachesScholarship(result.gpa);
  bool get hasCredits => result.credits >= scholarshipCredits;
  bool get met => hasGpa && hasCredits && !incomplete;

  /// Newest first.
  static List<ScholarshipTerm> of(CourseHistoryData history) {
    final incomplete = {
      for (final c in history.courses)
        if (c.grade?.trim().toUpperCase() == 'I')
          termName(termCode(c.trimester)),
    };
    return [
      for (final t in CgpaAnalysis.termsOf(history).reversed)
        ScholarshipTerm(t, incomplete: incomplete.contains(t.name)),
    ];
  }
}
