// Course history model — mirrors GET /student/course-history.

import '../../core/json/json_read.dart';

class HistoryCourse {
  final String? trimester;
  final String? courseCode;
  final String? courseName;
  final double? credit;
  final String? grade;
  final double? point;
  final bool isRunning;

  const HistoryCourse({
    this.trimester,
    this.courseCode,
    this.courseName,
    this.credit,
    this.grade,
    this.point,
    this.isRunning = false,
  });

  factory HistoryCourse.fromJson(Map<String, dynamic> j) => HistoryCourse(
        trimester: readString(j['trimester']),
        courseCode: readString(j['course_code']),
        courseName: readString(j['course_name']),
        credit: readDouble(j['credit']),
        grade: readString(j['grade']),
        point: readDouble(j['point']),
        isRunning: j['is_running'] == true,
      );
}

class TrimesterGpa {
  final String? trimester;
  final double? credit;
  final double? gpa;
  final double? cgpa;

  const TrimesterGpa({this.trimester, this.credit, this.gpa, this.cgpa});

  factory TrimesterGpa.fromJson(Map<String, dynamic> j) => TrimesterGpa(
        trimester: readString(j['trimester']),
        credit: readDouble(j['credit']),
        gpa: readDouble(j['gpa']),
        cgpa: readDouble(j['cgpa']),
      );
}

class CourseHistoryData {
  final String? program;
  final String? batch;
  final double? cgpa;
  final double? degreeRequirement;
  final double? completedCredits;
  final double? attemptedCredits;
  final double? waivedCredits;
  final String? probation;
  final List<HistoryCourse> courses;
  final List<TrimesterGpa> trimesterGpas;

  const CourseHistoryData({
    this.program,
    this.batch,
    this.cgpa,
    this.degreeRequirement,
    this.completedCredits,
    this.attemptedCredits,
    this.waivedCredits,
    this.probation,
    this.courses = const [],
    this.trimesterGpas = const [],
  });

  /// Courses grouped by trimester, preserving first-seen order.
  Map<String, List<HistoryCourse>> get byTrimester {
    final map = <String, List<HistoryCourse>>{};
    for (final c in courses) {
      (map[c.trimester ?? '—'] ??= []).add(c);
    }
    return map;
  }

  double get progress => (degreeRequirement != null &&
          degreeRequirement! > 0 &&
          completedCredits != null)
      ? (completedCredits! / degreeRequirement!).clamp(0, 1)
      : 0;

  factory CourseHistoryData.fromJson(Map<String, dynamic> j) =>
      CourseHistoryData(
        program: readString(j['program']),
        batch: readString(j['batch']),
        cgpa: readDouble(j['cgpa']),
        degreeRequirement: readDouble(j['degree_requirement']),
        completedCredits: readDouble(j['completed_credits']),
        attemptedCredits: readDouble(j['attempted_credits']),
        waivedCredits: readDouble(j['waived_credits']),
        probation: readString(j['probation']),
        courses: readList(j['courses'], HistoryCourse.fromJson),
        trimesterGpas: readList(j['trimester_gpas'], TrimesterGpa.fromJson),
      );
}
