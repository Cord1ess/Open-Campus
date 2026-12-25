// Marks models: GET /student/marks/{trimesters,courses,course}.

import '../../core/json/json_read.dart';

class MarkComponent {
  final String name;
  final double? obtained;
  final double? max;
  const MarkComponent({required this.name, this.obtained, this.max});

  double get ratio => (max != null && max! > 0 && obtained != null)
      ? (obtained! / max!).clamp(0, 1)
      : 0;

  factory MarkComponent.fromJson(Map<String, dynamic> j) => MarkComponent(
        name: readString(j['name']) ?? '',
        obtained: readDouble(j['obtained']),
        max: readDouble(j['max']),
      );
}

final _courseCode = RegExp(r'^([A-Z]{2,4}\s*\d{3,4})');
final _courseCodePrefix = RegExp(r'^([A-Z]{2,4}\s*\d{3,4}:\s*)+');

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

  double get attendancePct => (totalClass != null && totalClass! > 0)
      ? ((present ?? 0) / totalClass! * 100)
      : 0;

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

class TrimesterOption {
  final String value;
  final String label;
  const TrimesterOption({required this.value, required this.label});

  factory TrimesterOption.fromJson(Map<String, dynamic> j) => TrimesterOption(
        value: readString(j['value']) ?? '',
        label: readString(j['label']) ?? '',
      );
}
