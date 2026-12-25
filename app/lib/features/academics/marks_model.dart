// Marks models: GET /student/marks/{trimesters,courses,course,details} and
// /student/class-times.

import '../../core/json/json_read.dart';

class MarkComponent {
  final String name;
  final double? obtained;
  final double? max;
  final bool absent;

  /// How the tests count, e.g. "Best 3 (Three)".
  final String? rule;

  /// The single tests behind this result.
  final List<MarkComponent> tests;
  const MarkComponent({
    required this.name,
    this.obtained,
    this.max,
    this.absent = false,
    this.rule,
    this.tests = const [],
  });

  double get ratio => (max != null && max! > 0 && obtained != null)
      ? (obtained! / max!).clamp(0, 1)
      : 0;

  factory MarkComponent.fromJson(Map<String, dynamic> j) => MarkComponent(
        name: readString(j['name']) ?? '',
        obtained: readDouble(j['obtained']),
        max: readDouble(j['max']),
        absent: j['absent'] == true,
        rule: readText(j['rule']),
        tests: readList(j['tests'], MarkComponent.fromJson),
      );
}

final _courseCode = RegExp(r'^([A-Z]{2,5}\s*\d{3,4}[A-Z]?)\b');
final _courseCodePrefix = RegExp(r'^([A-Z]{2,5}\s*\d{3,4}[A-Z]?:\s*)+');

class CourseMarks {
  final String? course;
  final String? trimester;
  final int? totalClass;
  final int? present;
  final List<MarkComponent> components;
  final double? totalObtained;
  final double? totalMax;

  const CourseMarks({
    this.course,
    this.trimester,
    this.totalClass,
    this.present,
    this.components = const [],
    this.totalObtained,
    this.totalMax,
  });

  /// "CSE 2217: Data Structure (A)" -> code "CSE 2217", rest as title.
  String get code {
    final c = course ?? '';
    final m = _courseCode.firstMatch(c);
    return m?.group(1) ?? c;
  }

  String get title {
    final c = course ?? '';
    // Drop a leading "CODE: CODE:" duplication UCAM sometimes emits.
    var s = c.replaceFirst(_courseCodePrefix, '');
    return s.isEmpty ? c : s;
  }

  factory CourseMarks.fromJson(Map<String, dynamic> j) => CourseMarks(
        course: readString(j['course']),
        trimester: readString(j['trimester']),
        totalClass: readInt(j['total_class']),
        present: readInt(j['present']),
        components: readList(j['components'], MarkComponent.fromJson),
        totalObtained: readDouble(j['total_obtained']),
        totalMax: readDouble(j['total_max']),
      );
}

/// One class that was held.
class ClassMeeting {
  final DateTime date;
  final String status; // present | absent | late | unknown
  final String? punchedAt; // "08:31 AM"
  const ClassMeeting(
      {required this.date, required this.status, this.punchedAt});

  static ClassMeeting? tryParse(Map<String, dynamic> j) {
    final date = DateTime.tryParse(readString(j['date']) ?? '');
    return date == null
        ? null
        : ClassMeeting(
            date: date,
            status: readString(j['status']) ?? 'unknown',
            punchedAt: readText(j['punched_at']),
          );
  }
}

/// A weekly time slot: a class, or the teacher's counselling hours.
class WeeklySlot {
  final String day;
  final String time;
  final String? note;
  final String? room;
  const WeeklySlot(
      {required this.day, required this.time, this.note, this.room});

  factory WeeklySlot.fromJson(Map<String, dynamic> j) => WeeklySlot(
        day: readString(j['day']) ?? '',
        time: readString(j['time']) ?? '',
        room: readText(j['room']),
      );
}

/// The rooms and the teacher of a course.
class CourseTimes {
  /// "CSE 2217: Data Structure (A)".
  final String course;
  final List<WeeklySlot> schedule;
  final String? teacher;
  final String? initials;
  const CourseTimes(
      {required this.course,
      this.schedule = const [],
      this.teacher,
      this.initials});

  factory CourseTimes.fromJson(Map<String, dynamic> j) => CourseTimes(
        course: readString(j['course']) ?? '',
        schedule: readList(j['schedule'], WeeklySlot.fromJson),
        teacher: readText(j['teacher']),
        initials: readText(j['initials']),
      );
}

class CourseTeacher {
  final String name;
  final String? initials;
  final String? designation;
  final String? email;
  final String? room;
  final List<WeeklySlot> counselling;
  const CourseTeacher({
    required this.name,
    this.initials,
    this.designation,
    this.email,
    this.room,
    this.counselling = const [],
  });

  factory CourseTeacher.fromJson(Map<String, dynamic> j) => CourseTeacher(
        name: readString(j['name']) ?? '',
        initials: readText(j['initials']),
        designation: readText(j['designation']),
        email: readText(j['email']),
        room: readText(j['room']),
        counselling: readList(
            j['counselling'],
            (c) => WeeklySlot(
                  day: readString(c['day']) ?? '',
                  time: [
                    if (c['times'] is List)
                      for (final t in c['times'] as List) '$t'
                  ].join(', '),
                  room: readText(c['room']),
                )),
      );
}

/// A course beyond its marks: standing in the class, classes held, teacher.
class CourseDetails {
  final String? grade;

  /// Null, like the figures below it, until there are marks to rank by.
  final int? rank;
  final int? students;
  final double? average;
  final double? highest;
  final List<ClassMeeting> classes; // newest first
  final List<WeeklySlot> schedule;
  final CourseTeacher? teacher;
  const CourseDetails({
    this.grade,
    this.rank,
    this.students,
    this.average,
    this.highest,
    this.classes = const [],
    this.schedule = const [],
    this.teacher,
  });

  factory CourseDetails.fromJson(Map<String, dynamic> j) => CourseDetails(
        grade: readText(j['grade']),
        rank: readInt(j['rank']),
        students: readInt(j['students']),
        average: readDouble(j['average']),
        highest: readDouble(j['highest']),
        classes:
            readList(j['classes'], ClassMeeting.tryParse).nonNulls.toList(),
        schedule: readList(j['schedule'], WeeklySlot.fromJson),
        teacher: readObject(j['teacher'], CourseTeacher.fromJson),
      );
}

/// What the marks page opens with. [courses] are those of [selected], the latest
/// trimester with a marks view.
class MarksOverview {
  final List<TrimesterOption> trimesters;
  final String? selected;
  final List<TrimesterOption> courses;
  const MarksOverview(
      {this.trimesters = const [], this.selected, this.courses = const []});

  factory MarksOverview.fromJson(Map<String, dynamic> j) => MarksOverview(
        trimesters: readList(j['trimesters'], TrimesterOption.fromJson),
        selected: readString(j['selected']),
        courses: readList(j['courses'], TrimesterOption.fromJson),
      );
}

class TrimesterOption {
  final String value;
  final String label;
  const TrimesterOption({required this.value, required this.label});

  factory TrimesterOption.fromJson(Map<String, dynamic> j) => TrimesterOption(
        value: readString(j['value']) ?? '',
        label: readString(j['label']) ?? '',
      );
}
