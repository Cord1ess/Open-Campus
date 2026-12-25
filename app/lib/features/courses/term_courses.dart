import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/attendance_rules.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../dashboard/models.dart';

/// A course of the current trimester, put together from UCAM's pages.
class TermCourse {
  /// "CSE 2217".
  final String code;
  final String? title;
  final String? section;
  final CourseAttendance? attendance;
  const TermCourse(
      {required this.code, this.title, this.section, this.attendance});

  String get key => courseKey(code);

  AttendanceBudget? get budget => attendance == null
      ? null
      : attendanceBudget(
          absences: attendance!.absent,
          isLab: isLabCourse(title: title, courseCode: code));
}

/// This trimester's courses by code: those with attendance, and those that are
/// only in the routine because no class was held yet.
final termCoursesProvider = Provider<List<TermCourse>>((ref) {
  final titles = ref.watch(courseTitlesProvider);
  final courses = <String, TermCourse>{};
  for (final a in ref.watch(attendanceProvider).dataOrNull?.courses ??
      const <CourseAttendance>[]) {
    final (code, title) =
        splitCourseLabel(a.courseCode.isEmpty ? a.title : a.courseCode);
    final key = courseKey(code);
    courses[key] = TermCourse(
      code: code,
      title: a.title.isNotEmpty ? a.title : title ?? titles[key],
      section: a.section.isEmpty ? null : a.section,
      attendance: a,
    );
  }
  for (final s in ref.watch(homeProvider).dataOrNull?.routine ??
      const <ClassSession>[]) {
    final (code, title) = splitCourseLabel(s.courseCode);
    final key = courseKey(code);
    courses.putIfAbsent(
        key,
        () => TermCourse(
            code: code, title: title ?? titles[key], section: s.section));
  }
  return courses.values.toList()..sort((a, b) => a.code.compareTo(b.code));
});

/// The current trimester's code, -1 when UCAM doesn't say.
final currentTermProvider = Provider<int>((ref) {
  final term = ref.watch(homeProvider.select((h) => h.dataOrNull?.currentTerm));
  final byCode = termCode(term?.code);
  return byCode > 0 ? byCode : termCode(term?.name);
});

typedef CourseInTerm = ({String course, int term});

/// Where a course ([courseKey]) of a trimester ([termCode], -1 for the latest)
/// is on UCAM's marks page. Null when it isn't there.
final marksKeyProvider =
    FutureProvider.family<MarkCourseKey?, CourseInTerm>((ref, of) async {
  final overview = await ref.watch(marksOverviewProvider.future);
  final trimester = of.term < 0
      ? overview.selected
      : overview.trimesters
          .where((t) => termCode(t.label) == of.term)
          .firstOrNull
          ?.value;
  if (trimester == null) return null;
  for (final c in await ref.watch(markCoursesProvider(trimester).future)) {
    if (courseKey(c.label) == of.course) {
      return (trimester: trimester, course: c.value);
    }
  }
  return null;
});

/// What the attendance of a course comes down to.
(String, StatusTone) absenceSummary(AttendanceBudget b) => b.isDeducting
    ? ('${formatMarks(b.marksLost)} marks lost to absences', StatusTone.danger)
    : switch (b.freeRemaining) {
        0 => ('The next absence costs marks', StatusTone.warning),
        1 => ('1 free absence left', StatusTone.warning),
        final n => ('$n free absences left', StatusTone.neutral),
      };

/// "4", "4.5" or "4.25".
String formatMarks(double v) => v == v.roundToDouble()
    ? v.toStringAsFixed(0)
    : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
