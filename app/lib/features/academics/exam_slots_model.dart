// Exam slots model — mirrors GET /student/exam-slots.

import '../../core/json/json_read.dart';

/// A place in the exam weeks: the exam day (1-7, not a date) and the slot of that
/// day (1-3).
typedef ExamSlot = ({int day, int slot});

/// From and to, in minutes since midnight.
typedef ExamTime = ({int start, int end});

class ExamSheetCourse {
  final String code;

  /// Several when it depends on the section.
  final List<ExamSlot> slots;

  /// Whether there is no mid-term exam.
  final bool onlyFinal;
  const ExamSheetCourse(
      {required this.code, this.slots = const [], this.onlyFinal = false});

  factory ExamSheetCourse.fromJson(Map<String, dynamic> j) => ExamSheetCourse(
        code: readString(j['code']) ?? '',
        slots: readList(
            j['slots'],
            (s) => (
                  day: readInt(s['day']) ?? 0,
                  slot: readInt(s['slot']) ?? 0,
                )),
        onlyFinal: j['only_final'] == true,
      );
}

/// One exam routine that UIU published.
class ExamSheet {
  final String label;
  final String url;

  /// "Spring 2027", as the sheet itself says.
  final String? trimester;

  /// Of the three slots, except on a Friday. Empty if the sheet doesn't say.
  final List<ExamTime> times;

  /// Empty if the server couldn't read the sheet for certain.
  final List<ExamSheetCourse> courses;
  final DateTime? readAt;
  const ExamSheet({
    required this.label,
    required this.url,
    this.trimester,
    this.times = const [],
    this.courses = const [],
    this.readAt,
  });

  factory ExamSheet.fromJson(Map<String, dynamic> j) => ExamSheet(
        label: readText(j['label']) ?? 'Exam Routine',
        url: readString(j['url']) ?? '',
        trimester: readText(j['trimester']),
        times: readList(
            j['times'],
            (t) => (
                  start: readInt(t['start']) ?? 0,
                  end: readInt(t['end']) ?? 0,
                )),
        courses: readList(j['courses'], ExamSheetCourse.fromJson),
        readAt: DateTime.tryParse(readString(j['read_at']) ?? '')?.toLocal(),
      );
}

class ExamSlotsData {
  final List<ExamSheet> sheets;
  const ExamSlotsData({this.sheets = const []});

  factory ExamSlotsData.fromJson(Map<String, dynamic> j) =>
      ExamSlotsData(sheets: readList(j['sheets'], ExamSheet.fromJson));
}
