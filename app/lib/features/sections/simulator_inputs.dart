import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import 'section_catalog_model.dart';
import 'section_widgets.dart';

/// The courses to schedule, with a picker to add more.
class CourseSelector extends StatelessWidget {
  final SectionCatalogData catalog;
  final Map<String, CatalogCourse> selected;
  final void Function(CatalogCourse) onRemove;
  final void Function(CatalogCourse) onAdd;

  const CourseSelector({
    super.key,
    required this.catalog,
    required this.selected,
    required this.onRemove,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Section(
      title: 'Courses to schedule',
      trailing: Text('${selected.length}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            selected.isEmpty
                ? 'Add the courses you want to schedule.'
                : 'Your pre-advised courses. Remove any you don’t want, or add more.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Spacing.md),
          if (selected.isNotEmpty) ...[
            RowGroup(
              children: [
                for (final c in selected.values)
                  ListRow(
                    title: c.name ?? c.formalCode,
                    subtitle: '${c.formalCode} · ${c.sections.length} sections',
                    chevron: false,
                    trailing: IconButton(
                      icon: const Icon(AppIcons.clear, size: 18),
                      tooltip: 'Remove',
                      onPressed: () => onRemove(c),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Spacing.md),
          ],
          OutlinedButton.icon(
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _CoursePickerSheet(
                  catalog: catalog,
                  alreadyIn: selected.keys.toSet(),
                  onPick: onAdd,
                ),
              );
            },
            icon: const Icon(AppIcons.add, size: 18),
            label: const Text('Add courses'),
          ),
        ],
      ),
    );
  }
}

class _CoursePickerSheet extends StatefulWidget {
  final SectionCatalogData catalog;
  final Set<String> alreadyIn;
  final void Function(CatalogCourse) onPick;
  const _CoursePickerSheet({
    required this.catalog,
    required this.alreadyIn,
    required this.onPick,
  });

  @override
  State<_CoursePickerSheet> createState() => _CoursePickerSheetState();
}

class _CoursePickerSheetState extends State<_CoursePickerSheet> {
  final _q = TextEditingController();

  /// What can still be added, by name.
  late final _courses = [
    for (final c in widget.catalog.courses)
      if (!widget.alreadyIn.contains(c.formalCode)) c,
  ]..sort(
      (a, b) => (a.name ?? a.formalCode).compareTo(b.name ?? b.formalCode));

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _q.text.trim().toUpperCase();
    final available = query.isEmpty
        ? _courses
        : _courses.where((c) => c.matches(query)).toList();

    return Padding(
      padding: EdgeInsets.only(
        left: Spacing.lg,
        right: Spacing.lg,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Spacing.lg,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add a course', style: context.text.titleMedium),
            const SizedBox(height: Spacing.md),
            TextField(
              controller: _q,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search by course name or code',
                prefixIcon: Icon(AppIcons.search),
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Expanded(
              child: available.isEmpty
                  ? const EmptyState(
                      icon: AppIcons.search,
                      title: 'No courses found',
                      compact: true)
                  : ListView.separated(
                      itemCount: available.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final c = available[i];
                        return ListRow(
                          title: c.name ?? c.formalCode,
                          subtitle:
                              '${c.formalCode} · ${c.sections.length} sections',
                          chevron: false,
                          trailing: Icon(AppIcons.add,
                              size: 20, color: context.palette.accentInk),
                          onTap: () {
                            widget.onPick(c);
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Which faculty the student would rather have, per course, in tap order.
class FacultyPrefsCard extends StatelessWidget {
  final Map<String, CatalogCourse> selected;
  final Map<String, List<String>> facultyPrefs;
  final VoidCallback onChanged;

  const FacultyPrefsCard({
    super.key,
    required this.selected,
    required this.facultyPrefs,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final keys = selected.keys.toList();
    return Section(
      title: 'Preferred faculty',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tap faculty in the order you want them. The number shows priority — '
            'the simulator tries your #1 first. Optional.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Spacing.md),
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const Divider(height: Spacing.xl),
            _CourseFacultyPicker(
              course: selected[keys[i]]!,
              chosen: facultyPrefs[keys[i]] ?? const [],
              onChanged: (list) {
                if (list.isEmpty) {
                  facultyPrefs.remove(keys[i]);
                } else {
                  facultyPrefs[keys[i]] = list;
                }
                onChanged();
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _CourseFacultyPicker extends StatelessWidget {
  final CatalogCourse course;
  final List<String> chosen;
  final ValueChanged<List<String>> onChanged;

  const _CourseFacultyPicker({
    required this.course,
    required this.chosen,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final faculties = course.facultyByCode; // code -> name
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CourseName(code: course.formalCode, title: course.name),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final code in faculties.keys)
              Builder(builder: (context) {
                final priority = chosen.indexOf(code);
                final name = faculties[code] ?? code;
                return FilterChip(
                  showCheckmark: false,
                  label: Text(priority >= 0 ? '${priority + 1} · $name' : name),
                  selected: priority >= 0,
                  onSelected: (_) {
                    final next = [...chosen];
                    if (next.contains(code)) {
                      next.remove(code);
                    } else {
                      next.add(code);
                    }
                    onChanged(next);
                  },
                );
              }),
          ],
        ),
      ],
    );
  }
}

/// Preferred hours, days to keep free, and compactness.
class TimeAndDayCard extends StatelessWidget {
  final TimeOfDay? earliest;
  final TimeOfDay? latest;
  final Set<String> avoidDays;
  final bool preferFewerDays;
  final ValueChanged<TimeOfDay?> onEarliest;
  final ValueChanged<TimeOfDay?> onLatest;
  final void Function(String, bool) onToggleDay;
  final ValueChanged<bool> onFewerDays;

  const TimeAndDayCard({
    super.key,
    required this.earliest,
    required this.latest,
    required this.avoidDays,
    required this.preferFewerDays,
    required this.onEarliest,
    required this.onLatest,
    required this.onToggleDay,
    required this.onFewerDays,
  });

  @override
  Widget build(BuildContext context) {
    return Section(
      title: 'Time & days',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FormWidth(
            child: Row(
              children: [
                Expanded(
                  child: _TimeField(
                    label: 'No class before',
                    value: earliest,
                    onPick: onEarliest,
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: _TimeField(
                    label: 'No class after',
                    value: latest,
                    onPick: onLatest,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.lg),
          Text('Days to keep free', style: context.text.titleSmall),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final d in kWeekDays.take(5))
                FilterChip(
                  label: Text(shortDay(d)),
                  selected: avoidDays.contains(d),
                  onSelected: (on) => onToggleDay(d, on),
                ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Prefer fewer days on campus'),
            subtitle: const Text('Bunch classes into as few days as possible'),
            value: preferFewerDays,
            onChanged: onFewerDays,
          ),
        ],
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  final String label;
  final TimeOfDay? value;
  final ValueChanged<TimeOfDay?> onPick;

  const _TimeField(
      {required this.label, required this.value, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.sm),
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: value ?? const TimeOfDay(hour: 9, minute: 0),
        );
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: value == null
              ? const Icon(AppIcons.time, size: 18)
              : IconButton(
                  icon: const Icon(AppIcons.clear, size: 18),
                  tooltip: 'Clear',
                  onPressed: () => onPick(null),
                ),
        ),
        child: Text(
          value?.format(context) ?? 'Any',
          style: context.text.bodyMedium?.copyWith(
              color:
                  value == null ? scheme.onSurfaceVariant : scheme.onSurface),
        ),
      ),
    );
  }
}
