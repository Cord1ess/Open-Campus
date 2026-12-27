import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'course_state.dart';
import 'curriculum.dart';
import 'degree_map.dart';
import 'next_term.dart';
import 'to_graduate.dart';

/// The electives by area, and how far the student is with each.
class MajorsPage extends StatelessWidget {
  const MajorsPage({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Electives and majors',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) => const _Majors(),
        ),
      );
}

class _Majors extends ConsumerWidget {
  const _Majors();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(degreeMapProvider);
    final electives =
        map?.groups.where((g) => g.name == electiveGroup).firstOrNull;
    if (map == null || electives == null) {
      return const EmptyState(
        icon: AppIcons.degree,
        title: 'Not known for your programme',
        message: 'The app has no majors for it.',
      );
    }
    final taken = electives.taken.toList();
    final left = electives.needed - taken.length;
    final closest = [...map.majors, ...map.newerMajors]
        .where((m) => m.taken > 0)
        .fold<MapMajor?>(
            null,
            (best, m) => best == null ||
                    m.taken / m.major.needs > best.taken / best.major.needs
                ? m
                : best);
    final both = map.newerMajors.isNotEmpty;

    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: Stacked(gap: Spacing.lg, children: [
        Reveal(
          child: Panel(
            colors: context.palette.tone(StatusTone.accent),
            padding: const EdgeInsets.all(Spacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatBlock(
                  label: 'Electives taken',
                  value: '${taken.length} of ${electives.needed}',
                  large: true,
                  note: left > 0
                      ? '$left more to choose'
                      : 'That is as many as your degree needs',
                ),
                if (closest != null) ...[
                  const SizedBox(height: Spacing.lg),
                  Text(
                    closest.taken >= closest.major.needs
                        ? 'Enough for the major ${closest.major.name}.'
                        : 'Closest major: ${closest.major.name}, '
                            '${closest.taken} of ${closest.major.needs}.',
                  ),
                ],
              ],
            ),
          ),
        ),
        Reveal(
          index: 1,
          child: InfoNote(
            text: '${map.curriculum.majorRule ?? ''} Your department decides '
                    'which electives it offers in a trimester, so few of these '
                    'are open at once.'
                .trim(),
          ),
        ),
        if (taken.isNotEmpty)
          Reveal(
            index: 2,
            child: RowGroup(title: 'Yours', children: [
              for (final c in taken) CourseStateRow(c, extra: [c.state.label]),
            ]),
          ),
      ]),
      main: Stacked(children: [
        Reveal(
          index: 2,
          child:
              _List(both ? 'Majors of your curriculum' : 'Majors', map.majors),
        ),
        if (both)
          Reveal(
            index: 3,
            child: _List('Majors since 2026, open to you too', map.newerMajors),
          ),
      ]),
    );
  }
}

class _List extends ConsumerWidget {
  final String title;
  final List<MapMajor> majors;
  const _List(this.title, this.majors);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(nextTermProvider);
    return RowGroup(title: title, children: [
      for (final m in majors)
        ExpandRow(
          title: m.major.name,
          subtitle: [
            '${m.taken} of ${m.major.needs} courses',
            if (m.courses
                    .where((c) => !c.state.isTaken && offer.isOffered(c))
                    .length
                case final n when n > 0)
              '$n on offer',
          ].join(' · '),
          trailing: StateCells([
            for (final c in m.courses.where((c) => c.state.isTaken)) c.state,
            for (var i = m.taken; i < m.major.needs; i++) CourseState.locked,
          ].take(m.major.needs).toList()),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, courses) in [
                ('All of these', m.required),
                (
                  'And ${m.major.needs - m.major.required} of these',
                  m.optional
                ),
              ]) ...[
                if (m.required.isNotEmpty && courses.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Spacing.sm),
                    child: Text(label, style: context.text.labelLarge),
                  ),
                for (final c in courses)
                  CourseStateRow(c, onOffer: offer.isOffered(c)),
              ],
            ],
          ),
        ),
    ]);
  }
}
