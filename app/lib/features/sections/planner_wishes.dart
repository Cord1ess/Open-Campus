import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'planner_state.dart';
import 'section_catalog_model.dart';

/// Asks what a suggested week should be like. Null when it was dismissed.
Future<PlannerWishes?> askWishes(BuildContext context, Plan plan) =>
    showPane<PlannerWishes>(context, _Wishes(plan));

class _Wishes extends StatefulWidget {
  final Plan plan;
  const _Wishes(this.plan);

  @override
  State<_Wishes> createState() => _WishesState();
}

class _WishesState extends State<_Wishes> {
  late final PlannerWishes _old = widget.plan.wishes;
  late final Map<String, List<String>> _teachers = {
    for (final e in _old.teachers.entries) e.key: [...e.value],
  };
  late int? _notBefore = _old.notBefore;
  late int? _notAfter = _old.notAfter;
  late final Set<String> _freeDays = {..._old.freeDays};
  late bool _fewDays = _old.fewDays;

  @override
  Widget build(BuildContext context) => PaneLayout(
        title: 'What suits you?',
        action: 'Find weeks',
        onAction: () => Navigator.of(context).pop(PlannerWishes(
          teachers: _teachers,
          notBefore: _notBefore,
          notAfter: _notAfter,
          freeDays: _freeDays,
          fewDays: _fewDays,
        )),
        body: Stacked(
          children: [
            Section(
              title: 'Days off',
              child: Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final d in kWeekDays.take(6))
                    FilterChip(
                      label: Text(shortDay(d)),
                      selected: _freeDays.contains(d),
                      onSelected: (on) => setState(
                          () => on ? _freeDays.add(d) : _freeDays.remove(d)),
                    ),
                ],
              ),
            ),
            Section(
              title: 'Hours',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _TimeField(
                          label: 'Start after',
                          value: _notBefore,
                          onPick: (t) => setState(() => _notBefore = t),
                        ),
                      ),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: _TimeField(
                          label: 'End before',
                          value: _notAfter,
                          onPick: (t) => setState(() => _notAfter = t),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('As few days as possible'),
                    value: _fewDays,
                    onChanged: (v) => setState(() => _fewDays = v),
                  ),
                ],
              ),
            ),
            Section(
              title: 'Teachers',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Tap them in the order you’d like them.',
                      style: context.text.bodySmall),
                  const SizedBox(height: Spacing.sm),
                  for (final c in widget.plan.courses)
                    if (c.facultyByCode.isNotEmpty) _teachersOf(c),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _teachersOf(CatalogCourse course) {
    final code = course.formalCode;
    final chosen = _teachers[code] ?? const <String>[];
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm, bottom: Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(course.name ?? code, style: context.text.titleSmall),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final MapEntry(key: teacher, value: name)
                  in course.facultyByCode.entries)
                FilterChip(
                  showCheckmark: false,
                  selected: chosen.contains(teacher),
                  label: Text(chosen.contains(teacher)
                      ? '${chosen.indexOf(teacher) + 1} · $name'
                      : name),
                  onSelected: (on) => setState(() => _teachers[code] = on
                      ? [...chosen, teacher]
                      : ([...chosen]..remove(teacher))),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  final String label;

  /// Minutes since midnight.
  final int? value;
  final ValueChanged<int?> onPick;
  const _TimeField(
      {required this.label, required this.value, required this.onPick});

  Future<void> _pick(BuildContext context) async {
    final minutes = value ?? 9 * 60;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (time != null) onPick(time.hour * 60 + time.minute);
  }

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => _pick(context),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: value == null
                ? const Icon(AppIcons.time, size: 20)
                : IconButton(
                    icon: const Icon(AppIcons.clear, size: 20),
                    tooltip: 'Any time',
                    onPressed: () => onPick(null),
                  ),
          ),
          child: Text(value == null ? 'Any time' : clockLabel(value!),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
}
