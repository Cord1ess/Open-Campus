import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../courses/course_standing.dart';
import '../courses/term_courses.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'transcript.dart';

/// Where the CGPA is heading: the running courses with the grades their marks
/// point to, a goal for the degree, and the retakes that would help.
class GpaPage extends StatelessWidget {
  const GpaPage({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'GPA planner',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: _Planner.new,
        ),
      );
}

/// How the marks of a running course look so far; null without marks.
final _standingProvider =
    Provider.autoDispose.family<CourseStanding?, String>((ref, code) {
  final key = ref
      .watch(marksKeyProvider(
          (course: courseKey(code), term: ref.watch(currentTermProvider))))
      .valueOrNull;
  return key == null
      ? null
      : CourseStanding.of(ref.watch(markCourseProvider(key)).valueOrNull);
});

class _Planner extends ConsumerStatefulWidget {
  final CourseHistoryData history;
  const _Planner(this.history);

  @override
  ConsumerState<_Planner> createState() => _PlannerState();
}

class _PlannerState extends ConsumerState<_Planner> {
  /// The grades the student picked, by course code.
  final _picked = <String, double?>{};
  late var _transcript = Transcript(widget.history);

  @override
  void initState() {
    super.initState();
    // For what a retake costs.
    ref.ensureLoaded([billProvider]);
  }

  @override
  void didUpdateWidget(_Planner old) {
    super.didUpdateWidget(old);
    if (old.history != widget.history) _transcript = Transcript(widget.history);
  }

  @override
  Widget build(BuildContext context) {
    // The CGPA stays hidden here too until it's revealed.
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final running = [
      for (final c in widget.history.courses)
        if (c.isRunning && c.courseCode != null && (c.credit ?? 0) > 0) c
    ];
    final standings = {
      for (final c in running)
        c.courseCode!: ref.watch(_standingProvider(c.courseCode!)),
    };
    double? grade(HistoryCourse c) => _picked.containsKey(c.courseCode)
        ? _picked[c.courseCode]
        : standings[c.courseCode]?.pace.point;
    final expected = <CourseGrade>[
      for (final c in running)
        if (grade(c) case final point?)
          (code: c.courseCode!, credits: c.credit!, point: point),
    ];
    // As UCAM rounds it, so that it is the same everywhere.
    final computed = _transcript.cgpaWith(const []);
    final now = computed == null ? null : widget.history.cgpa ?? computed;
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
      side: Reveal(
        child: _Outcome(
          term: weightedGpa(
              [for (final g in expected) (credits: g.credits, point: g.point)]),
          cgpa: expected.isEmpty ? null : _transcript.cgpaWith(expected),
          now: now,
        ),
      ),
      main: Stacked(
        children: [
          if (running.isNotEmpty)
            Reveal(
              index: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RowGroup(
                    title: 'This trimester',
                    children: [
                      for (final c in running)
                        RowFrame(
                          trailing: _GradeDropdown(
                            value: grade(c),
                            onChanged: (v) =>
                                setState(() => _picked[c.courseCode!] = v),
                          ),
                          child: CourseName(
                            code: c.courseCode!,
                            title: c.courseName,
                            extra: switch (standings[c.courseCode]) {
                              final s? => '${s.percent.round()}% so far',
                              null => 'No marks yet',
                            },
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        Spacing.xs, Spacing.sm, Spacing.xs, 0),
                    child: Text(
                        'Filled in from your marks so far. Change any grade to '
                        'see what it does.',
                        style: context.text.bodySmall),
                  ),
                ],
              ),
            ),
          if (now != null && _transcript.creditsLeft != null)
            Reveal(
              index: 2,
              child: _Goal(transcript: _transcript, now: shown ? now : null),
            ),
          Reveal(index: 3, child: _Retakes(_transcript)),
          const Reveal(index: 4, child: _GradeScale()),
        ],
      ),
    );
  }
}

/// What the page is about: the CGPA after this trimester.
class _Outcome extends StatelessWidget {
  final double? term;
  final double? cgpa;
  final double? now;
  const _Outcome({required this.term, required this.cgpa, required this.now});

  @override
  Widget build(BuildContext context) => Panel(
        colors: context.palette.tone(StatusTone.accent),
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatBlock(
              label: 'CGPA after this trimester',
              value: cgpa?.toStringAsFixed(2) ?? '—',
              large: true,
              secretId: cgpa == null ? null : Secrets.cgpa,
              note: cgpa == null ? 'Pick the grades you expect' : null,
            ),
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
                    value: term?.toStringAsFixed(2) ?? '—',
                  ),
                ),
              ],
            ),
          ],
        ),
      );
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

/// The earlier courses whose retake would lift the CGPA most.
class _Retakes extends ConsumerWidget {
  final Transcript transcript;
  const _Retakes(this.transcript);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gains = [
      for (final c in transcript.counted)
        if (c.point! < 3 &&
            !transcript.isRunning(normalizeCourseCode(c.courseCode!)))
          (course: c, gain: transcript.gainFrom(c)),
    ]..sort((a, b) => b.gain.compareTo(a.gain));
    if (gains.isEmpty) return const SizedBox();
    final perCredit = ref
        .watch(billProvider.select((b) => b.dataOrNull?.pricedFees?.perCredit));
    // The hidden CGPA could be worked out from these.
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final green = context.palette.tone(StatusTone.success).ink;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          title: 'Retakes that help most',
          trailing: shown ? const Text('with an A') : null,
          children: [
            for (final (:course, :gain) in gains.take(4))
              RowFrame(
                trailing: shown
                    ? Text('+${gain.toStringAsFixed(2)}',
                        style: context.text.titleMedium?.copyWith(
                            color: green, fontFeatures: tabularFigures))
                    : null,
                child: CourseName(
                  code: course.courseCode!,
                  title: course.courseName,
                  extra: [
                    'You got ${course.grade ?? course.point!.toStringAsFixed(2)}',
                    if (perCredit != null)
                      'costs ${bdt(perCredit * course.credit! * _price(course))}',
                  ].join(' · '),
                ),
              ),
          ],
        ),
        Padding(
          padding:
              const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, Spacing.xs, 0),
          child: Text(
              'The new grade replaces the old one. The first retake of a course '
              'is half price.',
              style: context.text.bodySmall),
        ),
      ],
    );
  }

  double _price(HistoryCourse c) =>
      transcript.attempts(normalizeCourseCode(c.courseCode!)) == 1 ? 0.5 : 1;
}

class _GradeDropdown extends StatelessWidget {
  final double? value;
  final ValueChanged<double?> onChanged;
  const _GradeDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 116,
        child: DropdownButtonFormField<double?>(
          // Follows the marks as they arrive.
          key: ValueKey(value),
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
                horizontal: Spacing.md, vertical: Spacing.sm),
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Grade')),
            for (final g in uiuGrades)
              DropdownMenuItem(
                value: g.point,
                child: Text('${g.letter}  ${g.point.toStringAsFixed(2)}'),
              ),
          ],
          onChanged: onChanged,
        ),
      );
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
