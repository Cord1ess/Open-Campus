import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/exam_slots_model.dart';
import '../common/course_colors.dart';
import 'exam_clashes.dart';
import 'next_term.dart';

const _days = 7, _slots = 3;
const _timeWidth = 38.0;

/// The seven exam days with their three slots, and the picked courses in them. What
/// is in one slot together clashes.
class ExamWeek extends ConsumerWidget {
  final List<PlannedCourse> courses;
  final ExamPlan exams;
  const ExamWeek({super.key, required this.courses, required this.exams});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = <ExamSlot, List<PlannedCourse>>{};
    for (final c in courses) {
      if (exams[c.key]?.slot case final slot?) (at[slot] ??= []).add(c);
    }
    final small = context.text.labelSmall
        ?.copyWith(color: context.scheme.onSurfaceVariant);

    Widget label(String text) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, textAlign: TextAlign.center, style: small),
          ),
        );

    const side = SizedBox(width: _timeWidth);
    return Panel(
      padding: const EdgeInsets.all(Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                side,
                for (var day = 1; day <= _days; day++) ...[
                  if (day > 1) const SizedBox(width: groupGap),
                  Expanded(child: label('Day $day')),
                ],
              ],
            ),
          ),
          for (var slot = 1; slot <= _slots; slot++) ...[
            SizedBox(height: slot == 1 ? Spacing.xs : groupGap),
            SizedBox(
              height: 52,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: _timeWidth,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ExcludeSemantics(
                        child: label(
                            switch (exams.times.elementAtOrNull(slot - 1)) {
                          final time? =>
                            clockLabel(time.start).replaceFirst(' ', '\n'),
                          null => '$slot',
                        }),
                      ),
                    ),
                  ),
                  for (var day = 1; day <= _days; day++) ...[
                    if (day > 1) const SizedBox(width: groupGap),
                    Expanded(
                      child: _Cell(
                        at[(day: day, slot: slot)] ?? const [],
                        exams,
                        place: 'Day $day, slot $slot',
                        corners: groupCorners(
                          row: slot - 1,
                          rows: _slots,
                          col: day - 1,
                          cols: _days,
                          outer: Radii.md,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Cell extends ConsumerWidget {
  final List<PlannedCourse> courses;
  final ExamPlan exams;
  final String place;
  final BorderRadius corners;
  const _Cell(this.courses, this.exams,
      {required this.place, required this.corners});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = switch (courses.length) {
      0 => null,
      1 => ref.courseColors(context, courses.single.code),
      _ => context.palette.tone(StatusTone.danger),
    };
    return Semantics(
      container: true,
      label: courses.isEmpty
          ? null
          : '$place: ${listed([for (final c in courses) c.title ?? c.code])}'
              '${courses.length > 1 ? ', at the same time' : ''}',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: Motion.effectsTime,
          curve: Motion.effects,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors?.container ?? context.palette.canvas,
            borderRadius: corners,
          ),
          child: colors == null
              ? null
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    // "CSE 4509" on two lines, unless there is another course.
                    courses.length == 1
                        ? courses.single.code.replaceFirst(' ', '\n')
                        : [for (final c in courses) c.code].join('\n'),
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium?.copyWith(
                      color: colors.onContainer,
                      height: 1.15,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
