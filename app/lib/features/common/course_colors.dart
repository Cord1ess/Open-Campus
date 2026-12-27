import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../dashboard/dashboard_controller.dart';
import 'course_names.dart';

/// "CSE 2217: Data Structure (A)" to "CSE2217", as every source can be matched.
String courseKey(String label) =>
    normalizeCourseCode(splitCourseLabel(label).$1);

/// A number for each of the student's courses this trimester, so that one keeps
/// its colour on every page.
final _courseOrderProvider = Provider<Map<String, int>>((ref) {
  final keys = {
    for (final s
        in ref.watch(homeProvider).dataOrNull?.routine ?? const <Never>[])
      courseKey(s.courseCode),
    for (final c
        in ref.watch(attendanceProvider).dataOrNull?.courses ?? const <Never>[])
      courseKey(c.courseCode),
  }.toList()
    ..sort();
  return {for (final (i, k) in keys.indexed) k: i};
});

extension CourseColors on WidgetRef {
  /// The colour of a course; any other one gets a steady colour from its code.
  ToneColors courseColors(BuildContext context, String course) {
    final colors = context.palette.courses;
    final key = courseKey(course);
    final i = watch(_courseOrderProvider.select((order) => order[key])) ??
        key.codeUnits.fold<int>(0, (h, c) => (h * 31 + c) & 0xffff);
    return colors[i % colors.length];
  }
}

/// A course's colour with its subject, "CSE".
class CourseTile extends ConsumerWidget {
  final String course;
  final double size;

  /// Instead of the course's own.
  final ToneColors? colors;
  const CourseTile(this.course, {super.key, this.size = 44, this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = this.colors ?? ref.courseColors(context, course);
    final subject = splitCourseLabel(course).$1.split(' ').first;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.container,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(subject.length > 4 ? subject.substring(0, 4) : subject,
              style: context.text.labelLarge
                  ?.copyWith(color: colors.onContainer)),
        ),
      ),
    );
  }
}
