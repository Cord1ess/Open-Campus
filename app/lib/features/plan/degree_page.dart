import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/advising_model.dart';
import '../academics/course_history_model.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import 'course_state.dart';
import 'curriculum.dart';
import 'degree_map.dart';
import 'majors_page.dart';
import 'next_term.dart';
import 'programmes.dart';
import 'to_graduate.dart';
import 'tuition_page.dart';

/// The whole degree: what is done, what runs, what is open and what waits.
class DegreePage extends ConsumerStatefulWidget {
  const DegreePage({super.key});

  @override
  ConsumerState<DegreePage> createState() => _DegreePageState();
}

class _DegreePageState extends ConsumerState<DegreePage> {
  @override
  void initState() {
    super.initState();
    // For what is on offer.
    ref.ensureLoaded([advisingProvider]);
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Degree map',
        onRefresh: () =>
            ref.refreshAll([courseHistoryProvider, advisingProvider]),
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: _Degree.new,
        ),
      );
}

class _Degree extends ConsumerWidget {
  final CourseHistoryData history;
  const _Degree(this.history);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(degreeMapProvider);
    final waived = history.waivedCredits ?? 0;
    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: Stacked(gap: Spacing.lg, children: [
        Reveal(child: _Progress(history, map)),
        if (map != null) const Reveal(index: 1, child: _CurriculumChoice()),
        if (waived > 0)
          Reveal(
            index: 2,
            child: InfoNote(
              text: 'UCAM has ${_credits(waived)} from before UIU, but doesn’t '
                  'say for which courses. Those still show as not done here.',
            ),
          ),
      ]),
      main: map == null
          ? const Reveal(index: 2, child: _Offer())
          : Stacked(children: [
              if (map.next.isNotEmpty) Reveal(index: 2, child: _Next(map)),
              Reveal(index: 3, child: _Groups(map)),
              if (map.others.isNotEmpty)
                Reveal(index: 4, child: _Others(map.others)),
            ]),
    );
  }
}

String _credits(double v) => '${credits(v)} credit${v == 1 ? '' : 's'}';

class _Progress extends ConsumerWidget {
  final CourseHistoryData history;

  /// Null if the app doesn't have the student's curriculum.
  final DegreeMap? map;
  const _Progress(this.history, this.map);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette.tone(StatusTone.accent);
    final done = history.completedCredits;
    final all = ref.watch(degreeCreditsProvider);
    final after = all == null
        ? null
        : ref.watch(transcriptProvider)?.creditsAfterNow(all);
    final running =
        map?.running ?? history.courses.where((c) => c.isRunning).length;
    Widget figure(String label, String value) =>
        Expanded(child: StatBlock(label: label, value: value));
    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatBlock(
            label: 'Credits completed',
            value: done == null ? '—' : credits(done),
            large: true,
            note: all == null ? null : 'of ${credits(all)} for your degree',
          ),
          if (done != null && all != null) ...[
            const SizedBox(height: Spacing.lg),
            WavyProgress(
              label: 'Degree completed',
              value: done / all,
              trackColor: colors.onCard.withValues(alpha: 0.2),
            ),
          ],
          const SizedBox(height: Spacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              figure('Courses now', '$running'),
              const SizedBox(width: Spacing.md),
              figure('Credits left after this trimester',
                  after == null ? '—' : credits(after)),
            ],
          ),
          const SizedBox(height: Spacing.lg),
          FilledButton(
            onPressed: () =>
                context.push(const TuitionPage(untilGraduation: true)),
            child: const Text('What it will cost'),
          ),
        ],
      ),
    );
  }
}

class _CurriculumChoice extends ConsumerWidget {
  const _CurriculumChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:curriculum, :source) = ref.watch(curriculumProvider)!;
    final programme = ref.watch(programmeProvider)!;
    final several = programme.curricula.length > 1;
    // CSE tells its curricula apart by their credits, the others by the
    // admission.
    final byCredits = curriculum.label == credits(curriculum.credits);
    return Section(
      title: !several
          ? 'Your curriculum'
          : byCredits
              ? 'Credits of your curriculum'
              : 'When you were admitted',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (several) ...[
            SegmentedControl<Curriculum>(
              value: curriculum,
              onChanged: (v) =>
                  ref.read(chosenCurriculumProvider.notifier).state = v,
              options: [
                for (final c in programme.curricula) SegmentOption(c, c.label),
              ],
            ),
            const SizedBox(height: Spacing.sm),
          ],
          Text(
            [
              if (several)
                switch (source) {
                  CurriculumSource.ucam => 'This is the one with the credits '
                      'UCAM asks of you.',
                  CurriculumSource.admission => 'Chosen by when you were '
                      'admitted. Change it if yours is another one.',
                  CurriculumSource.chosen => 'You chose this one.',
                },
              if (programme.note case final note?) note,
              'Your department decides what counts for you.',
            ].join(' '),
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The required courses that can be taken next.
class _Next extends ConsumerStatefulWidget {
  final DegreeMap map;
  const _Next(this.map);

  @override
  ConsumerState<_Next> createState() => _NextState();
}

class _NextState extends ConsumerState<_Next> {
  static const _short = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final next = widget.map.next;
    final short = !_all && next.length > _short + 1;
    final offer = ref.watch(nextTermProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          title: 'Open to you next',
          children: [
            for (final (:course, :waiting) in short ? next.take(_short) : next)
              CourseStateRow(
                course,
                onOffer: offer.isOffered(course),
                extra: [
                  if (course.credit case final c?) _credits(c),
                  if (waiting > 0)
                    '$waiting ${waiting == 1 ? 'course waits' : 'courses wait'}'
                        ' for it',
                ],
              ),
          ],
        ),
        if (short)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: Text('Show all ${next.length}'),
            ),
          ),
        Padding(
          padding:
              const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, Spacing.xs, 0),
          child: Text(
            'What most other courses wait for comes first. By the '
            'prerequisites in ${ref.watch(programmeProvider)?.source}. They '
            'change from time to time.',
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _Groups extends ConsumerWidget {
  final DegreeMap map;
  const _Groups(this.map);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(nextTermProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(title: 'The whole degree'),
        const Padding(
          padding: EdgeInsets.only(left: Spacing.xs, bottom: Spacing.md),
          child: StateLegend(),
        ),
        RowGroup(children: [
          for (final g in map.groups)
            if (g.name == electiveGroup)
              ListRow(
                title: 'Electives and majors',
                subtitle: _progress(g),
                trailing: StateCells(g.slots),
                onTap: () => context.push(const MajorsPage()),
              )
            else
              ExpandRow(
                title: g.name,
                subtitle: _progress(g),
                trailing: StateCells(g.slots),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in g.courses)
                      CourseStateRow(c, onOffer: offer.isOffered(c)),
                  ],
                ),
              ),
        ]),
      ],
    );
  }

  static String _progress(MapGroup g) {
    final done = g.count(CourseState.done);
    final running = g.count(CourseState.running);
    return [
      g.group.choose == null
          ? '$done of ${g.needed} done'
          : '$done done, choose ${g.needed}',
      if (running > 0) '$running now',
      _credits(g.group.credits),
    ].join(' · ');
  }
}

class _Others extends StatelessWidget {
  final List<HistoryCourse> courses;
  const _Others(this.courses);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            title: 'Passed, but not in this curriculum',
            children: [
              for (final c in courses)
                RowFrame(
                  child: CourseName(
                    code: c.courseCode!,
                    title: c.courseName,
                    extra: [
                      if (c.grade != null) c.grade!,
                      _credits(c.credit!),
                    ].join(' · '),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.xs, Spacing.sm, Spacing.xs, 0),
            child: Text(
                'They may count in place of another course. Ask your '
                'department.',
                style: context.text.bodySmall),
          ),
        ],
      );
}

/// What UCAM offers, by its own groups, where the curriculum isn't known.
class _Offer extends ConsumerWidget {
  const _Offer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offered = ref.watch(advisingProvider).dataOrNull?.offered ?? const [];
    final groups = <String, List<OfferedCourse>>{};
    for (final c in offered) {
      final name = c.group?.trim() ?? '';
      (groups[RegExp(r'\w').hasMatch(name) ? name : 'Other courses'] ??= [])
          .add(c);
    }
    final since = ref.watch(programmeProvider)?.since;
    return Stacked(gap: Spacing.lg, children: [
      InfoNote(
        title: 'The courses of your programme aren’t in the app yet',
        text: '${since != null ? 'It has them for students admitted from '
                '${termName(since)} on.' : 'It has those of '
                '${listed([for (final p in Programme.all) p.name])}.'} Your '
            'credits come from UCAM, and so do the courses on offer.',
      ),
      if (groups.isNotEmpty)
        RowGroup(
          title: 'On offer for you',
          children: [
            for (final MapEntry(key: name, value: courses) in groups.entries)
              ExpandRow(
                title: name,
                subtitle:
                    '${courses.length} course${courses.length == 1 ? '' : 's'}',
                initiallyOpen: groups.length == 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in courses)
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: Spacing.sm),
                        child: CourseName(
                          code: c.code ?? '',
                          title: c.title,
                          extra: [
                            if (c.credit case final v?) _credits(v),
                            if (c.mandatory) 'required',
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
    ]);
  }
}
