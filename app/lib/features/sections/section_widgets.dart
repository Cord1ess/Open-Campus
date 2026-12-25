import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import 'section_catalog_model.dart';

/// Credits without a trailing ".0" (3.0 -> "3", 1.5 -> "1.5").
String _credits(double c) =>
    c == c.roundToDouble() ? c.toStringAsFixed(0) : c.toString();

/// Compact "Sat & Tue · 8:30 AM – 9:50 AM" summary of a section's schedule.
String scheduleSummary(CatalogSection s) {
  if (s.schedule.isEmpty) return 'No fixed time';
  final days = s.days.map(shortDay).join(' & ');
  final first = s.schedule.first;
  return '$days · ${to12h(first.start)} – ${to12h(first.end)}';
}

extension CourseSearch on CatalogCourse {
  /// Whether the name or code contains [query], given in upper case.
  bool matches(String query) =>
      formalCode.toUpperCase().contains(query) ||
      (name?.toUpperCase().contains(query) ?? false);
}

/// One course with all its sections: a section heading (course name, count
/// summary), the code + credits line, then a bordered group of its sections.
class CourseSectionsCard extends StatelessWidget {
  final CatalogCourse course;
  const CourseSectionsCard({super.key, required this.course});

  @override
  Widget build(BuildContext context) {
    final sections = course.sections;
    final facultyCount = course.facultyByCode.length;
    final credits = course.credits != null
        ? '${_credits(course.credits!)} credit${course.credits == 1 ? "" : "s"}'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CourseName(
                  code: course.formalCode,
                  title: course.name,
                  extra: credits,
                  titleStyle: context.text.titleLarge,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child:
                    StatusBadge('${sections.length} sec · $facultyCount fac'),
              ),
            ],
          ),
        ),
        if (sections.isEmpty)
          Text('No sections listed for this course.',
              style: context.text.bodySmall)
        else
          RowGroup(children: [for (final s in sections) _SectionRow(s)]),
      ],
    );
  }
}

/// One section line: section badge, faculty, schedule + room, and capacity.
class _SectionRow extends StatelessWidget {
  final CatalogSection section;
  const _SectionRow(this.section);

  @override
  Widget build(BuildContext context) {
    final muted = context.scheme.onSurfaceVariant;
    return ListRow(
      leading:
          StatusBadge('Sec ${section.section ?? '?'}', tone: StatusTone.accent),
      title: section.facultyName ?? section.facultyCode ?? 'TBA',
      subtitle: [
        scheduleSummary(section),
        if (section.room != null) 'Room ${section.room}',
      ].join(' · '),
      trailing: section.capacity == null
          ? null
          : Tooltip(
              message: 'Section size (not live seats)',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.seat, size: 14, color: muted),
                  const SizedBox(width: Spacing.xs),
                  Text('${section.capacity}',
                      style: context.text.labelMedium?.copyWith(
                          color: muted, fontFeatures: tabularFigures)),
                ],
              ),
            ),
    );
  }
}
