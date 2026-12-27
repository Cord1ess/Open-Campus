import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../dashboard/dashboard_controller.dart';

final _courseLabel =
    RegExp(r'^\s*([A-Za-z]{2,5})\s*-?\s*(\d{3,4}[A-Za-z]?)\s*[:\-–]?\s*(.*)$');

final _credits = RegExp(r'\s+\d+\.\d+$');

/// Splits a combined label such as "CSE 2217: Data Structure (A)" or
/// "CSE 4165 Web Programming Laboratory" into (code, title). UCAM's marks page
/// repeats the code and adds the credits: "CSE 2217: CSE 2217: … (A) 3.00".
(String code, String? title) splitCourseLabel(String label) {
  final m = _courseLabel.firstMatch(label);
  if (m == null) return (label.trim(), null);
  final code = '${m.group(1)!.toUpperCase()} ${m.group(2)!}';
  final rest = m.group(3)!.trim().replaceFirst(_credits, '');
  final again = _courseLabel.firstMatch(rest);
  if (again != null && '${again.group(1)} ${again.group(2)}' == code) {
    return splitCourseLabel(rest);
  }
  return (code, rest.isEmpty ? null : rest);
}

final _sectionSuffix = RegExp(r'\s*\([^()]*\)$');

/// The name alone out of "CSE 2217: Data Structure (A) 3.00", or else the code.
String courseTitle(String label) {
  final (code, title) = splitCourseLabel(label);
  return title?.replaceFirst(_sectionSuffix, '') ?? code;
}

/// Every course title the app already knows, keyed by normalised code. Merged
/// from the class routine, attendance, course history, pre-advising and the
/// section catalogue — whichever are loaded — so that what only carries a code,
/// like a bill, can still show the course name.
final courseTitlesProvider = Provider<Map<String, String>>((ref) {
  final map = <String, String>{};
  void put(String? code, String? title) {
    if (code == null || title == null) return;
    final t = title.trim();
    if (t.isEmpty) return;
    map.putIfAbsent(normalizeCourseCode(code), () => t);
  }

  for (final s
      in ref.watch(homeProvider).dataOrNull?.routine ?? const <Never>[]) {
    put(s.courseCode, s.title);
  }
  for (final c
      in ref.watch(attendanceProvider).dataOrNull?.courses ?? const <Never>[]) {
    put(c.courseCode, c.title);
  }
  for (final c in ref.watch(courseHistoryProvider).dataOrNull?.courses ??
      const <Never>[]) {
    put(c.courseCode, c.courseName);
  }
  final advising = ref.watch(advisingProvider).dataOrNull;
  for (final c in [...?advising?.offered, ...?advising?.taken]) {
    put(c.code, c.title);
  }
  for (final c in ref.watch(sectionCatalogProvider).dataOrNull?.courses ??
      const <Never>[]) {
    put(c.formalCode, c.name);
  }
  return map;
});

/// The course label used everywhere: the course TITLE as the main line and the
/// code (plus optional extra, e.g. section) underneath in smaller text. Falls
/// back to the code alone when no title is known.
class CourseName extends ConsumerWidget {
  final String code;
  final String? title;
  final String? extra;
  final TextStyle? titleStyle;
  final TextStyle? codeStyle;
  final int maxLines;
  final Color? color;
  const CourseName({
    super.key,
    required this.code,
    this.title,
    this.extra,
    this.titleStyle,
    this.codeStyle,
    this.maxLines = 2,
    this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (cleanCode, inline) = splitCourseLabel(code);
    final name = (title != null && title!.trim().isNotEmpty)
        ? title!.trim()
        : (ref.watch(courseTitlesProvider
                .select((titles) => titles[normalizeCourseCode(cleanCode)])) ??
            inline);
    final ts = (titleStyle ?? context.text.titleSmall)
        ?.copyWith(color: color ?? titleStyle?.color);
    final cs = (codeStyle ?? context.text.bodySmall)
        ?.copyWith(color: color?.withValues(alpha: 0.75) ?? codeStyle?.color);
    final sub =
        [cleanCode, if (extra != null && extra!.isNotEmpty) extra!].join(' · ');
    if (name == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(cleanCode,
              maxLines: maxLines, overflow: TextOverflow.ellipsis, style: ts),
          if (extra != null && extra!.isNotEmpty)
            Text(extra!,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: cs),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name,
            maxLines: maxLines, overflow: TextOverflow.ellipsis, style: ts),
        const SizedBox(height: 1),
        Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: cs),
      ],
    );
  }
}
