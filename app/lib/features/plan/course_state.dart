import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../finance/fee_sum.dart';
import 'curriculum.dart';
import 'degree_map.dart';
import 'next_term.dart';

IconData _icon(CourseState s) => switch (s) {
      CourseState.done => AppIcons.added,
      CourseState.running => AppIcons.time,
      CourseState.open => AppIcons.addTo,
      CourseState.soon => AppIcons.pending,
      CourseState.locked => AppIcons.locked,
    };

Color _color(BuildContext context, CourseState s) => switch (s) {
      CourseState.done => context.palette.tone(StatusTone.success).ink,
      CourseState.running => context.scheme.primary,
      _ => context.scheme.onSurfaceVariant,
    };

/// One mark: filled if taken, an outline if it can be next, faint if it waits.
class _Cell extends StatelessWidget {
  final CourseState state;
  const _Cell(this.state);

  @override
  Widget build(BuildContext context) => Container(
        width: 7,
        height: 16,
        decoration: BoxDecoration(
          color: state.isTaken
              ? _color(context, state)
              : state == CourseState.locked
                  ? context.scheme.outlineVariant
                  : null,
          border: state.isNext
              ? Border.all(color: _color(context, state), width: 1.5)
              : null,
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

/// A mark for each course of a group. What it says is in the text beside it.
class StateCells extends StatelessWidget {
  final List<CourseState> states;
  const StateCells(this.states, {super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, s) in ([...states]
                ..sort((a, b) => a.index.compareTo(b.index)))
              .indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            _Cell(s),
          ],
        ]),
      );
}

class StateLegend extends StatelessWidget {
  const StateLegend({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Wrap(spacing: Spacing.lg, runSpacing: Spacing.xs, children: [
          for (final (state, label) in const [
            (CourseState.done, 'Done'),
            (CourseState.running, 'This trimester'),
            (CourseState.open, 'Open next'),
            (CourseState.locked, 'Waits for others'),
          ])
            Row(mainAxisSize: MainAxisSize.min, children: [
              _Cell(state),
              const SizedBox(width: Spacing.sm),
              Text(label, style: context.text.bodySmall),
            ]),
        ]),
      );
}

/// A course with its state and what is still missing for it.
class CourseStateRow extends ConsumerWidget {
  final MapCourse course;
  final bool onOffer;

  /// In place of the grade and credits.
  final List<String>? extra;
  const CourseStateRow(this.course,
      {super.key, this.onOffer = false, this.extra});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = course;
    final credit = c.credit;
    final grade = c.taken?.grade;
    final row = MergeSemantics(
      child: Row(children: [
        Icon(_icon(c.state),
            size: 22,
            color: _color(context, c.state),
            semanticLabel: c.state.label),
        const SizedBox(width: Spacing.lg),
        Expanded(
          child: CourseName(
            code: c.taken?.courseCode ?? c.code,
            title: c.title,
            extra: [
              ...?extra,
              if (extra == null) ...[
                if (c.state == CourseState.done && grade != null) grade,
                if (credit != null)
                  '${credits(credit)} credit${credit == 1 ? '' : 's'}',
              ],
              if (c.isFailed)
                grade == 'W' ? 'withdrawn before' : 'failed before',
              if (_waitsFor(c) case final text?) text,
            ].join(' · '),
          ),
        ),
        if (onOffer && !c.state.isTaken) ...[
          const SizedBox(width: Spacing.md),
          const StatusBadge('On offer', tone: StatusTone.accent),
        ],
      ]),
    );
    // Inside a card, or a row of its own in a group.
    return extra == null
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
            child: row)
        : RowFrame(child: row);
  }

  static String? _waitsFor(MapCourse c) {
    final missing = c.missing;
    if (missing == null || c.state.isTaken) return null;
    final courses = [
      for (final code in missing.courses) curriculumTitles[code] ?? code,
    ];
    return c.state == CourseState.soon
        ? 'once you pass ${courses.length > 3 ? 'the ${courses.length} courses '
            'of this trimester' : listed(courses)}'
        : [
            if (courses.length > 3)
              'after ${courses.length} more courses'
            else if (courses.isNotEmpty)
              'after ${listed(courses)}',
            if (missing.credits case final needed?)
              'from ${credits(needed)} completed credits',
          ].join(', ');
  }
}

extension OnOffer on NextTerm {
  /// Whether UCAM has the course on its list for next trimester.
  bool isOffered(MapCourse c) =>
      [c.key, normalizeCourseCode(c.code)].any((key) => switch (courses[key]) {
            final found? => found.source != CourseSource.retake,
            null => false,
          });
}
