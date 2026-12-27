import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/exam_slots_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../common/open_ucam.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import '../sections/planner_page.dart';
import '../sections/planner_state.dart';
import 'exam_clashes.dart';
import 'exam_week.dart';
import 'next_term.dart';
import 'to_graduate.dart';

/// The courses for next trimester: what they cost, when their exams are and what is
/// missing before them. Pre-advising itself happens on UCAM.
class NextTermPage extends ConsumerStatefulWidget {
  const NextTermPage({super.key});

  @override
  ConsumerState<NextTermPage> createState() => _NextTermPageState();
}

class _NextTermPageState extends ConsumerState<NextTermPage> {
  @override
  void initState() {
    super.initState();
    ref.ensureLoaded(
        [courseHistoryProvider, billProvider, sectionCatalogProvider]);
  }

  Future<void> _refresh() {
    ref.invalidate(examSlotsProvider);
    return ref
        .refreshAll([advisingProvider, courseHistoryProvider, billProvider]);
  }

  @override
  Widget build(BuildContext context) {
    final term = termName(ref.watch(plannedTermProvider) ?? -1);
    final open = ref.watch(advisingProvider).dataOrNull != null &&
        ref.watch(nextTermProvider).isOpen;
    final wide = Breakpoints.isExpanded(context) && open;
    return PageScaffold(
      title: term == null ? 'Next trimester' : 'Next trimester · $term',
      onRefresh: _refresh,
      side: wide ? const _Check() : null,
      sideWidth: 420,
      body: ResourceView(
        provider: advisingProvider,
        loadingLabel: 'Loading the courses on offer…',
        errorTitle: 'Couldn’t load pre-advising',
        builder: (_) => !open
            ? const Stacked(children: [
                EmptyState(
                  icon: AppIcons.advising,
                  title: 'Nothing on offer right now',
                  message: 'The courses appear here when pre-advising opens.',
                ),
                _OnUcam(),
              ])
            : Stacked(children: [
                if (!wide) const _Check(),
                const _Courses(),
                if (!wide) const _OnUcam(),
              ]),
      ),
    );
  }
}

class _OnUcam extends StatelessWidget {
  const _OnUcam();

  @override
  Widget build(BuildContext context) => InfoNote(
        icon: AppIcons.advising,
        title: 'Choose your courses on UCAM',
        text: 'This page is for planning. Pre-advising itself can’t be done in '
            'the app.',
        action: OutlinedButton.icon(
          onPressed: () => openUcam(context),
          icon: const Icon(AppIcons.external, size: 18),
          label: const Text('Open UCAM'),
        ),
      );
}

/// The picked courses together: their sum, what is wrong with them, their exams.
class _Check extends ConsumerWidget {
  const _Check();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = ref.watch(pickedCoursesProvider);
    return Stacked(children: [
      Reveal(child: _Summary(picked)),
      if (picked.isNotEmpty) ...[
        Reveal(index: 1, child: _Findings(picked)),
        Reveal(index: 2, child: _Exams(picked)),
      ],
      if (Breakpoints.isExpanded(context))
        const Reveal(index: 3, child: _OnUcam()),
    ]);
  }
}

class _Summary extends ConsumerWidget {
  final List<PlannedCourse> picked;
  const _Summary(this.picked);

  void _plan(BuildContext context, WidgetRef ref) {
    ref.read(plannerProvider.notifier).want(
      [for (final c in picked) (code: c.code, title: c.title)],
      ref.read(sectionCatalogProvider).dataOrNull,
    );
    context.push(const PlannerPage());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette.tone(StatusTone.accent);
    final cost = ref.watch(nextCostProvider);
    final exams = ref.watch(examPlanProvider).valueOrNull;
    final keys = [for (final c in picked) c.key];
    final clashes = exams?.clashes(keys).length ?? 0;
    final known = exams != null && keys.any((k) => exams[k] != null);
    final all = known && !picked.any((c) => _isUnknown(c, exams));
    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: StatBlock(
                  label: 'Credits',
                  value: credits(picked.fold(0, (sum, c) => sum + c.credit)),
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                flex: 3,
                child: StatBlock(label: 'Costs about', value: bdt(cost?.total)),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                flex: 3,
                child: StatBlock(
                  label: 'Exam clashes',
                  value: !known
                      ? '—'
                      : clashes > 0
                          ? '$clashes'
                          : all
                              ? 'None'
                              : 'None known',
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.lg),
          FilledButton.icon(
            onPressed: picked.isEmpty ? null : () => _plan(context, ref),
            icon: const Icon(AppIcons.routine, size: 20),
            label: Text(picked.isEmpty
                ? 'Pick your courses first'
                : 'Plan the week with these'),
          ),
        ],
      ),
    );
  }
}

String _name(PlannedCourse c) => c.title ?? c.code;

/// "9:00 – 11:00 AM", or the slot while its time isn't known.
String _clock(ExamTime? time, ExamSlot at) =>
    time == null ? 'slot ${at.slot}' : clockRange(time.start, time.end);

/// What to know before choosing these.
class _Findings extends ConsumerWidget {
  final List<PlannedCourse> picked;
  const _Findings(this.picked);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final byKey = {for (final c in picked) c.key: c};
    final exams = ref.watch(examPlanProvider).valueOrNull;
    final transcript = ref.watch(transcriptProvider);
    final titles = ref.watch(courseTitlesProvider);

    final rows = <Widget>[];
    void add(StatusTone tone, IconData icon, String title, String text) =>
        rows.add(ListRow(
          leading: Icon(icon, size: 22, color: context.palette.tone(tone).ink),
          title: title,
          subtitle: text,
          subtitleLines: 5,
        ));

    final clashes = exams?.clashes(byKey.keys) ?? const <ExamClash>[];
    for (final (:a, :b, :kind, :at) in clashes) {
      final names = listed([_name(byKey[a]!), _name(byKey[b]!)]);
      final when = 'Day ${at.day}, ${_clock(exams![a]!.time, at)}';
      switch (kind) {
        case ClashKind.both:
          add(StatusTone.danger, AppIcons.error, 'Exams at the same time',
              '$names: mid-term and final, both on $when.');
        case ClashKind.finals:
          add(StatusTone.danger, AppIcons.error, 'Finals at the same time',
              '$names: $when. Not the mid-terms, since one of them has none.');
        case ClashKind.possible:
          add(StatusTone.warning, AppIcons.warning, 'Exams may clash',
              '$names: it depends on your section.');
      }
    }
    for (final MapEntry(key: day, value: codes)
        in (exams?.busyDays(byKey.keys) ?? const <int, List<String>>{})
            .entries) {
      // Without a mid-term there are fewer exams that day in the mid-term week.
      final withMid = codes.where((c) => !exams![c]!.onlyFinal).length;
      add(
          StatusTone.warning,
          AppIcons.time,
          '${codes.length} exams on Day $day',
          '${listed([for (final c in codes) _name(byKey[c]!)])}'
              '${withMid < 2 ? ', in the finals only' : ''}.');
    }
    final prerequisites =
        ref.watch(curriculumProvider)?.curriculum.prerequisites;
    if (transcript != null) {
      for (final c in picked) {
        // Who took it before was let in then.
        if (c.timesTaken > 0) continue;
        final missing = prerequisites?.missing(c.key, transcript);
        if (missing == null) continue;
        String name(String code) => titles[normalizeCourseCode(code)] ?? code;
        final running = missing.courses.where(missing.running.contains);
        final lacking =
            missing.courses.where((c) => !missing.running.contains(c));
        final certain = lacking.isNotEmpty || missing.credits != null;
        add(
          certain ? StatusTone.warning : StatusTone.info,
          certain ? AppIcons.warning : AppIcons.info,
          certain ? '${_name(c)} may not be open to you yet' : _name(c),
          [
            if (lacking.isNotEmpty)
              'You haven’t passed ${lacking.length > 3 ? '${lacking.length} of the '
                      'courses it needs' : listed(lacking.map(name))}, as far as '
                  'UCAM shows.',
            if (running.isNotEmpty)
              'You have to pass ${listed(running.map(name))} this trimester.',
            if (missing.credits case final needed?)
              'It needs ${credits(needed)} completed credits.',
          ].join(' '),
        );
      }
    }
    final certainlyNone =
        exams != null && clashes.isEmpty && exams.sheets.isNotEmpty;
    if (rows.isEmpty) {
      return certainlyNone && byKey.keys.any((k) => exams[k] != null)
          ? InfoNote(
              tone: StatusTone.success,
              icon: AppIcons.added,
              text: picked.any((c) => _isUnknown(c, exams))
                  ? 'No clashes among the exams that are known.'
                  : 'These courses have no exam clashes.')
          : const SizedBox();
    }
    return RowGroup(title: 'Before you choose', children: rows);
  }
}

bool _isUnknown(PlannedCourse c, ExamPlan exams) =>
    exams[c.key] == null && !c.isWithoutExam;

/// The exam weeks of the picked courses and where that is from.
class _Exams extends ConsumerWidget {
  final List<PlannedCourse> picked;
  const _Exams(this.picked);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final term = termName(ref.watch(plannedTermProvider) ?? -1);
    return ref.watch(examPlanProvider).when(
          loading: () => const Section(
              title: 'Exams', child: LoadingState(label: 'Loading the exams…')),
          error: (e, _) => Section(
            title: 'Exams',
            child: ErrorState(
              title: 'Couldn’t load the exam routines',
              message: '$e',
              compact: true,
              onRetry: () => ref.invalidate(examSlotsProvider),
            ),
          ),
          data: (exams) => Section(
            title: 'Exams',
            trailing: exams.sheets.isEmpty
                ? null
                : const Text('Same days in mid-term and final'),
            child: exams.sheets.isEmpty
                ? InfoNote(
                    icon: AppIcons.pending,
                    text: 'The exam routine '
                        '${term == null ? '' : 'of $term '}can’t be read yet, '
                        'so clashes aren’t known. Look at UIU’s routines under '
                        'Schedule > Exams.')
                : _Routine(picked, exams),
          ),
        );
  }
}

class _Routine extends StatelessWidget {
  final List<PlannedCourse> picked;
  final ExamPlan exams;
  const _Routine(this.picked, this.exams);

  @override
  Widget build(BuildContext context) {
    String names(Iterable<PlannedCourse> courses) => listed(courses.map(_name));
    final unknown = picked.where((c) => _isUnknown(c, exams));
    final bySection =
        picked.where((c) => (exams[c.key]?.slots.length ?? 0) > 1);
    final onlyFinal = picked.where((c) => exams[c.key]?.onlyFinal ?? false);
    final notes = [
      if (unknown.isNotEmpty) 'Exam time not known: ${names(unknown)}.',
      if (bySection.isNotEmpty) 'Depends on your section: ${names(bySection)}.',
      if (onlyFinal.isNotEmpty) 'Only a final exam: ${names(onlyFinal)}.',
    ];
    final used = {
      for (final c in picked)
        for (final s in exams.sheets)
          if (s.courses.any((x) => normalizeCourseCode(x.code) == c.key)) s,
    };
    final read = [
      for (final s in used)
        if (s.readAt case final at?) at,
    ]..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExamWeek(courses: picked, exams: exams),
        const SizedBox(height: Spacing.sm),
        for (final note in notes)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.xs, Spacing.xs, Spacing.xs, 0),
            child: Text(note, style: context.text.bodyMedium),
          ),
        Padding(
          padding:
              const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, Spacing.xs, 0),
          child: Text(
            'From UIU’s tentative routine'
            '${read.isEmpty ? '' : ', read on ${read.first.day} ${monthShort(read.first)}'}. It can '
            'still change, and a Friday has other times.',
            style: context.text.bodySmall,
          ),
        ),
        if (used.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          RowGroup(children: [
            for (final s in used)
              ListRow(
                icon: AppIcons.exams,
                title: s.label,
                external: true,
                onTap: () => openExternal(context, s.url,
                    failure: 'Couldn’t open the routine.'),
              ),
          ]),
        ],
      ],
    );
  }
}

class _Courses extends ConsumerWidget {
  const _Courses();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref.watch(nextTermProvider);
    final chosen = next.from(CourseSource.chosen);
    final offered = next.from(CourseSource.offered);
    final again = next.from(CourseSource.retake);
    return Stacked(children: [
      if (chosen.isNotEmpty)
        Reveal(
          index: 1,
          child: RowGroup(
            title: 'You chose in pre-advising',
            children: [for (final c in chosen) _CourseRow(c)],
          ),
        ),
      if (offered.isNotEmpty)
        Reveal(
          index: 2,
          child: RowGroup(
            title: 'On offer',
            trailing: Text('${offered.length}'),
            children: [for (final c in offered) _CourseRow(c)],
          ),
        ),
      if (again.isNotEmpty)
        Reveal(
          index: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RowGroup(
                title: 'Take again',
                trailing: Text('${again.length}'),
                children: [for (final c in again) _CourseRow(c)],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    Spacing.xs, Spacing.sm, Spacing.xs, 0),
                child: Text(
                  'From your course history: below a B, failed or withdrawn. The '
                  'new grade counts, even if it is lower. Ask UIU whether the '
                  'course runs next trimester.',
                  style: context.text.bodySmall,
                ),
              ),
            ],
          ),
        ),
    ]);
  }
}

class _CourseRow extends ConsumerWidget {
  final PlannedCourse course;
  const _CourseRow(this.course);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = course;
    final picked = ref.watch(pickedCoursesProvider);
    final on = picked.any((p) => p.key == c.key);
    final bill = ref.watch(billProvider).dataOrNull;
    final exams = ref.watch(examPlanProvider).valueOrNull;
    final exam = exams?[c.key];

    // What picking it would do, or does.
    final clashes = [
      for (final other in picked)
        if (exams?.between(c.key, other.key) case final clash?)
          if (clash.kind != ClashKind.possible) _name(other),
    ];
    final examText = switch (exam) {
      null => exams == null || exams.sheets.isEmpty || c.isWithoutExam
          ? null
          : 'Exam time not known',
      CourseExam(slot: null) => 'Exam depends on your section',
      CourseExam(slot: final at?, :final time, :final onlyFinal) =>
        '${onlyFinal ? 'Final' : 'Exams'} Day ${at.day}, ${_clock(time, at)}',
    };
    return MergeSemantics(
      child: Semantics(
        checked: on,
        child: RowFrame(
          onTap: () => ref.togglePicked(c),
          trailing:
              CheckMark(on: on, colors: ref.courseColors(context, c.code)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CourseName(
                code: c.code,
                title: c.title,
                extra: [
                  '${credits(c.credit)} cr',
                  if (bill != null) bdt(c.cost(pricesOf(bill).perCredit)),
                  if (c.lastGrade case final grade?)
                    grade.trim().toUpperCase() == 'W'
                        ? 'withdrawn'
                        : 'you got $grade',
                  if (c.priceNote case final note?) note,
                  if (c.mandatory && c.source == CourseSource.offered)
                    'required',
                ].join(' · '),
              ),
              if (examText != null)
                Text(examText,
                    style: context.text.bodySmall
                        ?.copyWith(fontFeatures: tabularFigures)),
              if (clashes.isNotEmpty)
                Text(
                  'Same exam time as ${listed(clashes)}',
                  style: context.text.bodySmall?.copyWith(
                      color: context.palette.tone(StatusTone.danger).ink,
                      fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
