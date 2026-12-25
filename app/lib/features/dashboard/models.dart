// Data models mirroring the backend's student JSON responses.
//
// Parsers are null-tolerant: real UCAM data has edge cases the sample HAR didn't
// (e.g. an in-progress semester with no GPA yet), so missing/null fields default
// rather than throw.

import '../../core/json/json_read.dart';

class SemesterResult {
  final int year;
  final String semester;
  final double gpa;
  final double cgpa;

  const SemesterResult({
    required this.year,
    required this.semester,
    required this.gpa,
    required this.cgpa,
  });

  factory SemesterResult.fromJson(Map<String, dynamic> j) => SemesterResult(
        year: readInt(j['year']) ?? 0,
        semester: readString(j['semester']) ?? '',
        gpa: readDouble(j['gpa']) ?? 0,
        cgpa: readDouble(j['cgpa']) ?? 0,
      );
}

class ResultsData {
  final List<SemesterResult> semesters;
  final double? latestCgpa;
  const ResultsData({required this.semesters, this.latestCgpa});

  factory ResultsData.fromJson(Map<String, dynamic> j) => ResultsData(
        semesters: readList(j['semesters'], SemesterResult.fromJson),
        latestCgpa: readDouble(j['latest_cgpa']),
      );
}

class CourseAttendance {
  final String courseCode;
  final String title;
  final String section;
  final int absent;
  final int present;
  final int totalHeld;

  const CourseAttendance({
    required this.courseCode,
    required this.title,
    required this.section,
    required this.absent,
    required this.present,
    required this.totalHeld,
  });

  double get pct => totalHeld == 0 ? 0 : (present / totalHeld) * 100;

  factory CourseAttendance.fromJson(Map<String, dynamic> j) => CourseAttendance(
        courseCode: readString(j['course_code']) ?? '',
        title: readString(j['title']) ?? '',
        section: readString(j['section']) ?? '',
        absent: readInt(j['absent']) ?? 0,
        present: readInt(j['present']) ?? 0,
        totalHeld: readInt(j['total_held']) ?? 0,
      );
}

class AttendanceData {
  final List<CourseAttendance> courses;
  const AttendanceData({required this.courses});

  /// Classes held, and attended, in all courses.
  int get held => courses.fold(0, (sum, c) => sum + c.totalHeld);
  int get attended => courses.fold(0, (sum, c) => sum + c.present);

  /// Null before the first class.
  double? get percent => held == 0 ? null : attended / held * 100;

  factory AttendanceData.fromJson(Map<String, dynamic> j) => AttendanceData(
        courses: readList(j['courses'], CourseAttendance.fromJson),
      );
}
