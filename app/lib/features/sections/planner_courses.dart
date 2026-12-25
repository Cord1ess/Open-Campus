import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_colors.dart';
import '../schedule/week_math.dart';
import 'planner_state.dart';
import 'section_catalog_model.dart';

String _name(CatalogCourse c) => c.name ?? c.formalCode;

/// "Sat, Tue 8:30 – 9:50 AM", with every other time after it.
String sectionTimes(CatalogSection section) {
  final days = <String, List<String>>{};
  for (final slot in section.schedule) {
    final time = slot.weekTime;
    (days[time == null ? slot.start : clockRange(time.start, time.end)] ??= [])
        .add(shortDay(slot.day));
  }
  return days.isEmpty
      ? 'No fixed time'
      : [for (final e in days.entries) '${e.value.join(', ')} ${e.key}']
          .join(' · ');
}

/// The colour of a planned course, by its place in the plan.
ToneColors plannedColors(
    BuildContext context, Plan plan, CatalogCourse course) {
  final colors = context.palette.courses;
  return colors[plan.courses.indexOf(course) % colors.length];
}

/// The courses of the plan, each opening to its sections.
class PlannerCourses extends ConsumerWidget {
  final SectionCatalogData catalog;
  const PlannerCourses(this.catalog, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(plannerProvider);
    return RowGroup(
      title: 'Courses',
      trailing: catalog.trimester == null
          ? null
          : Text('Sections of ${catalog.trimester}'),
      children: [
        for (final c in plan.courses)
          ExpandRow(
            key: ValueKey(c.formalCode),
            leading: CourseTile(c.formalCode,
                colors: plannedColors(context, plan, c)),
            title: _name(c),
            subtitle: switch (plan.picks[c.formalCode]) {
              final s? => 'Section ${s.section ?? '?'} · ${sectionTimes(s)}',
              null => c.sections.isEmpty
                  ? 'No sections listed'
                  : 'Choose from ${c.sections.length} sections',
            },
            child: _Sections(plan, c),
          ),
        ListRow(
          icon: AppIcons.add,
          title: 'Add a course',
          chevron: false,
          onTap: () => showPane<void>(context, _CoursePicker(catalog)),
        ),
      ],
    );
  }
}

class _Sections extends ConsumerWidget {
  final Plan plan;
  final CatalogCourse course;
  const _Sections(this.plan, this.course);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final planner = ref.read(plannerProvider.notifier);
    final picked = plan.picks[course.formalCode];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LazyColumn(
          itemCount: course.sections.length,
          gap: groupGap,
          itemBuilder: (context, i) {
            final s = course.sections[i];
            final clashes = plan.clashes(course, s);
            return GroupSlot(
              index: i,
              count: course.sections.length,
              child: _SectionRow(
                section: s,
                selected: identical(s, picked),
                clash: clashes.isEmpty
                    ? null
                    : 'Clashes with ${clashes.map(_name).join(', ')}',
                onTap: () => planner.pick(course, s),
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => planner.toggleCourse(course),
            icon: const Icon(AppIcons.delete, size: 18),
            label: const Text('Remove course'),
          ),
        ),
      ],
    );
  }
}

class _SectionRow extends StatelessWidget {
  final CatalogSection section;
  final bool selected;
  final String? clash;
  final VoidCallback onTap;
  const _SectionRow({
    required this.section,
    required this.selected,
    required this.clash,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final details = [
      if (section.room case final room?) 'Room $room',
      if (section.capacity case final seats?) '$seats seats in all',
    ];
    return Semantics(
      button: true,
      selected: selected,
      child: GroupItem(
        color: context.palette.canvas,
        selected: selected,
        onTap: onTap,
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(section.section ?? '?',
                    style: context.text.titleMedium),
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sectionTimes(section),
                        style: context.text.titleSmall
                            ?.copyWith(fontFeatures: tabularFigures)),
                    Text(
                        section.facultyName ??
                            section.facultyCode ??
                            'Teacher not announced',
                        style: context.text.bodySmall),
                    if (details.isNotEmpty)
                      Text(details.join(' · '), style: context.text.bodySmall),
                    if (clash != null)
                      Text(clash!,
                          style: context.text.bodySmall?.copyWith(
                              color:
                                  context.palette.tone(StatusTone.danger).ink,
                              fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Icon(selected ? AppIcons.added : AppIcons.addTo,
                  size: 22,
                  color: selected
                      ? context.scheme.onSecondaryContainer
                      : context.scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoursePicker extends ConsumerStatefulWidget {
  final SectionCatalogData catalog;
  const _CoursePicker(this.catalog);

  @override
  ConsumerState<_CoursePicker> createState() => _CoursePickerState();
}

class _CoursePickerState extends ConsumerState<_CoursePicker> {
  late final _all = [...widget.catalog.courses]
    ..sort((a, b) => _name(a).compareTo(_name(b)));
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toUpperCase();
    final found = query.isEmpty
        ? _all
        : [
            for (final c in _all)
              if (c.formalCode.toUpperCase().contains(query) ||
                  _name(c).toUpperCase().contains(query))
                c,
          ];
    final planned = {
      for (final c in ref.watch(plannerProvider).courses) c.formalCode
    };
    return PaneLayout(
      title: 'Add courses',
      header: TextField(
        autofocus: true,
        onChanged: (q) => setState(() => _query = q),
        decoration: const InputDecoration(
          hintText: 'Name or code',
          prefixIcon: Icon(AppIcons.search),
        ),
      ),
      action: 'Done',
      onAction: () => Navigator.of(context).pop(),
      body: found.isEmpty
          ? const EmptyState(icon: AppIcons.search, title: 'No such course')
          : LazyColumn(
              contents: query,
              chunk: 20,
              itemCount: found.length,
              itemBuilder: (context, i) {
                final c = found[i];
                final on = planned.contains(c.formalCode);
                return ListRow(
                  title: _name(c),
                  subtitle: '${c.formalCode} · ${c.sections.length} sections',
                  chevron: false,
                  trailing: Icon(on ? AppIcons.added : AppIcons.addTo,
                      color: on
                          ? context.palette.tone(StatusTone.accent).ink
                          : context.scheme.onSurfaceVariant),
                  onTap: () =>
                      ref.read(plannerProvider.notifier).toggleCourse(c),
                );
              },
            ),
    );
  }
}
