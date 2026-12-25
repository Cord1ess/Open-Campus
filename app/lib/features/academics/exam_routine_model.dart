// Exam routine model — mirrors GET /student/exam-routine.

import '../../core/json/json_read.dart';

class ExamRoutineLink {
  final String label;
  final String url;
  const ExamRoutineLink({required this.label, required this.url});

  factory ExamRoutineLink.fromJson(Map<String, dynamic> j) => ExamRoutineLink(
        label: readString(j['label']) ?? 'Exam Routine',
        url: readString(j['url']) ?? '',
      );
}

class ExamRoutineData {
  final List<ExamRoutineLink> routines;
  const ExamRoutineData({this.routines = const []});

  factory ExamRoutineData.fromJson(Map<String, dynamic> j) => ExamRoutineData(
        routines: readList(j['routines'], ExamRoutineLink.fromJson),
      );
}
