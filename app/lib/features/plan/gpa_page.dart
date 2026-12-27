import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/fees.dart';
import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'compare_page.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'next_term.dart';
import 'retakes_page.dart';
import 'transcript.dart';

/// Where the CGPA is heading: the running courses with the grades their marks
/// point to, the lines that matter, and a goal for the degree.
class GpaPage extends StatelessWidget {
  const GpaPage({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'GPA planner',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) => const _Planner(),
        ),
      );
}

class _Planner extends ConsumerWidget {
  const _Planner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The CGPA stays hidden here too until it's revealed.
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final transcript = ref.watch(transcriptProvider)!;
    final running = ref.watch(runningCoursesProvider);
    final outlook = ref.watch(outlookProvider);
    // As UCAM rounds it, so that it is the same everywhere.
    final computed = transcript.cgpaWith(const []);
    final now = computed == null ? null : transcript.history.cgpa ?? computed;
    if (now == null && running.isEmpty) {
      return const EmptyState(
        icon: AppIcons.results,
        title: 'No courses yet',
        message: 'Your courses appear here once UCAM lists them.',
      );
    }
    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: Stacked(children: [
        Reveal(child: _Outcome(outlook: outlook, now: now, shown: shown)),
        if (outlook.term != null)
          Reveal(index: 1, child: _Lines(outlook, shown: shown)),
      ]),
      main: Stacked(
        children: [
          if (running.isNotEmpty) Reveal(index: 1, child: _Running(running)),
          if (now != null && transcript.creditsLeft != null)
            Reveal(
              index: 2,
              child: _Goal(transcript: transcript, now: shown ? now : null),
            ),
          const Reveal(index: 3, child: _More()),
          const Reveal(index: 4, child: _GradeScale()),
        ],
      ),
    );
  }
}

/// This trimester's courses with the grades to expect.
class _Running extends ConsumerWidget {
  final List<RunningCourse> running;
  const _Running(this.running);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grades = ref.watch(runningGradesProvider);
    final picked = ref.watch(expectedGradesProvider);

    String about(RunningCourse c) {
      final marks = c.marks.valueOrNull;
      final range = c.outlook;
      return [
        if (marks != null)
          '${marks.percent.round()}% so far'
        else if (c.marks.isLoading)
          'Loading the marks…'
        else if (c.marks.hasError)
          'Marks couldn’t be loaded'
        else
          'No marks yet',
        if (picked.containsKey(c.key))
          'your choice'
        else if (range != null)
          marks == null ? 'usually ${letterRange(range)}' : letterRange(range),
      ].join(' · ');
    }

    final usual = running.any((c) =>
        c.outlook != null &&
        c.marks.valueOrNull == null &&
        !picked.containsKey(c.key));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          title: 'This trimester',
          trailing: picked.isEmpty
              ? null
              : TextButton(
                  onPressed: () => ref
                      .read(expectedGradesProvider.notifier)
                      .state = const {},
                  child: const Text('Undo my choices'),
                ),
          children: [
            for (final c in running)
              RowFrame(
                trailing: ChoiceMenu<double?>(
                  label: 'Expected grade',
                  width: 116,
                  options: [
                    const ChoiceOption(null, 'Not sure'),
                    for (final g in uiuGrades)
                      ChoiceOption(g.point, g.letter,
                          note: g.point.toStringAsFixed(2)),
                  ],
                  value: grades[c.key]?.likely,
                  onChanged: (v) => ref
                      .read(expectedGradesProvider.notifier)
                      .update((all) => {...all, c.key: v}),
                ),
                child: CourseName(
                  code: c.course.courseCode!,
                  title: c.course.courseName,
                  extra: about(c),
                ),
              ),
          ],
        ),
        Padding(
          padding:
              const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, Spacing.xs, 0),
          child: Text(
              [
                'Filled in as if the rest of each course goes like your marks '
                    'so far. The range is for $outlookSwing points out of 100 '
                    'worse or better.',
                if (usual)
                  'Courses without marks have the grades you usually get, from '
                      'the middle half of your own.',
                'Change any grade to see what it does.',
              ].join(' '),
              style: context.text.bodySmall),
        ),
      ],
    );
  }
}

/// What the page is about: the CGPA after this trimester.
class _Outcome extends StatelessWidget {
  final Outlook outlook;
  final double? now;
  final bool shown;
  const _Outcome(
      {required this.outlook, required this.now, required this.shown});

  @override
  Widget build(BuildContext context) {
    final (:term, :cgpa) = outlook;
    return Panel(
      colors: context.palette.tone(StatusTone.accent),
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatBlock(
            label: 'CGPA after this trimester',
            value: cgpa?.likely.toStringAsFixed(2) ?? '—',
            large: true,
            secretId: cgpa == null ? null : Secrets.cgpa,
            note: cgpa == null ? 'Pick the grades you expect' : null,
          ),
          if (shown && cgpa != null && _isWide(cgpa)) ...[
            const SizedBox(height: Spacing.md),
            _RangeLine(cgpa),
          ],
          const SizedBox(height: Spacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  label: 'CGPA now',
                  value: now?.toStringAsFixed(2) ?? '—',
                  secretId: now == null ? null : Secrets.cgpa,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: StatBlock(
                  label: 'This trimester',
                  value: term?.likely.toStringAsFixed(2) ?? '—',
                  note: term != null && _isWide(term)
                      ? '${term.low.toStringAsFixed(2)} to '
                          '${term.high.toStringAsFixed(2)}'
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static bool _isWide(GradeRange r) =>
      r.low.toStringAsFixed(2) != r.high.toStringAsFixed(2);
}

/// From the low end to the high one, with a mark where it is likely to end.
class _RangeLine extends StatelessWidget {
  final GradeRange range;
  const _RangeLine(this.range);

  @override
  Widget build(BuildContext context) {
    final ink = DefaultTextStyle.of(context).style.color!;
    final (:low, :likely, :high) = range;
    Widget end(double v, String label, CrossAxisAlignment side) => Expanded(
          child: Column(
            crossAxisAlignment: side,
            children: [
              Text(v.toStringAsFixed(2),
                  style: context.text.titleMedium
                      ?.copyWith(color: ink, fontFeatures: tabularFigures)),
              Text(label,
                  textAlign: side == CrossAxisAlignment.end
                      ? TextAlign.end
                      : TextAlign.start,
                  style: context.text.bodySmall
                      ?.copyWith(color: ink.withValues(alpha: 0.78))),
            ],
          ),
        );
    return Column(
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 20,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                AnimatedAlign(
                  duration: Motion.spatialFastTime,
                  curve: Motion.settle,
                  alignment:
                      Alignment(2 * (likely - low) / (high - low) - 1, 0),
                  child: Container(
                    width: 4,
                    height: 20,
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            end(low, 'if it goes worse', CrossAxisAlignment.start),
            const SizedBox(width: Spacing.md),
            end(high, 'if it goes better', CrossAxisAlignment.end),
          ],
        ),
      ],
    );
  }
}

/// How far it is to the grades and averages UIU has rules about.
class _Lines extends ConsumerWidget {
  final Outlook outlook;
  final bool shown;
  const _Lines(this.outlook, {required this.shown});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grades = ref.watch(runningGradesProvider);
    final projects = [
      for (final c in ref.watch(runningCoursesProvider))
        if (grades[c.key] case final range?)
          // A rule of the CSE and Data Science curricula.
          if (isProjectCourse(c.course.courseName) &&
              c.key.startsWith(RegExp('CSE|DS')))
            (c.course, range),
    ];
    return RowGroup(
      title: 'Lines that matter',
      children: [
        _LineRow(
          title: '3.50 this trimester',
          subtitle: 'For the merit scholarship, if you were admitted in Spring '
              '2025 or later',
          line: 3.5,
          range: outlook.term!,
        ),
        if (outlook.cgpa case final cgpa?)
          _LineRow(
            title: 'CGPA of 2.00',
            subtitle: 'To graduate and to stay off probation',
            line: 2,
            range: shown ? cgpa : null,
          ),
        for (final (course, range) in projects)
          _LineRow(
            title: 'C in the project',
            subtitle: course.courseName!,
            line: 2,
            range: range,
          ),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final double line;

  /// Null while it is hidden.
  final GradeRange? range;
  const _LineRow({
    required this.title,
    required this.subtitle,
    required this.line,
    required this.range,
  });

  @override
  Widget build(BuildContext context) {
    final r = range;
    final (icon, tone, text) =
        switch (r == null ? null : LineReach.of(r, line)) {
      null => (AppIcons.visibility, StatusTone.neutral, 'Hidden'),
      LineReach.safe => (AppIcons.success, StatusTone.success, 'Safe'),
      LineReach.likely => (AppIcons.success, StatusTone.success, 'Likely'),
      LineReach.possible => (AppIcons.warning, StatusTone.warning, 'Possible'),
      LineReach.beyond => (AppIcons.error, StatusTone.danger, 'Not in sight'),
    };
    return ListRow(
      leading: Icon(icon, size: 22, color: context.palette.tone(tone).ink),
      title: title,
      subtitle: subtitle,
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (r != null)
            Text(signed(r.likely - line),
                style: context.text.titleMedium
                    ?.copyWith(fontFeatures: tabularFigures)),
          Text(text, textAlign: TextAlign.end, style: context.text.bodySmall),
        ],
      ),
    );
  }
}

/// The CGPA to finish with, and the average that takes.
class _Goal extends StatefulWidget {
  final Transcript transcript;

  /// The current CGPA, null while it is hidden. The card then says nothing that
  /// would give it away.
  final double? now;
  const _Goal({required this.transcript, required this.now});

  @override
  State<_Goal> createState() => _GoalState();
}

class _GoalState extends State<_Goal> {
  double _goal = 3.5;

  @override
  Widget build(BuildContext context) => Section(
        title: 'Your goal',
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Graduate with',
                        style: context.text.bodyMedium
                            ?.copyWith(color: context.scheme.onSurfaceVariant)),
                  ),
                  Text(_goal.toStringAsFixed(2),
                      style: context.text.headlineSmall
                          ?.copyWith(fontFeatures: tabularFigures)),
                ],
              ),
              Slider(
                value: _goal,
                min: 2,
                max: maxGradePoint,
                divisions: 40,
                label: _goal.toStringAsFixed(2),
                onChanged: (v) => setState(() => _goal = v),
              ),
              const SizedBox(height: Spacing.sm),
              _answer(),
            ],
          ),
        ),
      );

  Widget _answer() {
    if (widget.now == null) {
      return const InfoNote(
          icon: AppIcons.visibility,
          text: 'Show your CGPA to see what it takes.');
    }
    final left = widget.transcript.creditsLeft!.toStringAsFixed(0);
    final (:needed, :best) = widget.transcript.towards(_goal)!;
    if (needed > maxGradePoint + 1e-9) {
      return InfoNote(
        tone: StatusTone.warning,
        icon: AppIcons.warning,
        title: 'Out of reach',
        text: 'With an A in all $left credits left you’d finish with '
            '${best.toStringAsFixed(2)}. Retakes can add to that.',
      );
    }
    if (needed <= 2) {
      return InfoNote(
        tone: StatusTone.success,
        icon: AppIcons.success,
        text: 'A C average over your last $left credits is enough.',
      );
    }
    return InfoNote(
      tone: StatusTone.success,
      icon: AppIcons.success,
      title: 'You need ${needed.toStringAsFixed(2)} on average',
      text:
          'About ${nearestGradeAtOrAbove(needed).letter} in each course, over '
          'the $left credits you have left.',
    );
  }
}

/// What opens from here.
class _More extends ConsumerWidget {
  const _More();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(retakeOptionsProvider).length;
    final picked = ref.watch(pickedRetakesProvider).length;
    return RowGroup(
      title: 'Go further',
      children: [
        ListRow(
          leading: const ShapeIcon(AppIcons.refresh, size: 44),
          title: 'Retakes',
          subtitle: picked > 0
              ? '$picked chosen'
              : switch (options) {
                  0 => 'You have no grade below a B',
                  1 => 'One course below a B, and what it would add',
                  final n => '$n courses below a B, and what they would add',
                },
          onTap: () => context.push(const RetakesPage()),
        ),
        ListRow(
          leading: const ShapeIcon(AppIcons.compare, size: 44),
          title: 'Compare plans',
          subtitle: 'Up to $maxPlans, with other grades or retakes',
          onTap: () => context.push(const ComparePage()),
        ),
      ],
    );
  }
}

/// UIU's letters, points and marks.
class _GradeScale extends StatelessWidget {
  const _GradeScale();

  @override
  Widget build(BuildContext context) => RowGroup(
        children: [
          ExpandRow(
            title: 'UIU grade scale',
            subtitle: 'Marks and points of each letter',
            child: Column(
              children: [
                for (final g in uiuGrades)
                  KeyValueRow(
                    label: '${g.letter} · ${g.minMark}–${g.maxMark} marks',
                    value: g.point.toStringAsFixed(2),
                  ),
              ],
            ),
          ),
        ],
      );
}
