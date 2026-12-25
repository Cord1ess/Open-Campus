import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/models.dart';
import '../dashboard/resource_view.dart';
import 'course_page.dart';

/// A trimester with its result and courses.
class _Term {
  final int code;
  final String name;
  final double? gpa;
  final double? cgpa;
  final List<HistoryCourse> courses;
  const _Term(this.code, this.name, this.gpa, this.cgpa, this.courses);

  bool get running => courses.any((c) => c.isRunning);
  double get credits => courses.fold(0, (sum, c) => sum + (c.credit ?? 0));

  /// Newest first. The results are there long before the slower course history,
  /// so either alone is enough.
  static List<_Term> merge(ResultsData? results, CourseHistoryData? history) {
    final gpa = <int, (double?, double?)>{}, names = <int, String>{};
    for (final s in results?.semesters ?? const <SemesterResult>[]) {
      final label = '${s.semester} ${s.year}';
      gpa[termCode(label)] = (s.gpa, s.cgpa);
      names[termCode(label)] = label;
    }
    for (final t in history?.trimesterGpas ?? const <TrimesterGpa>[]) {
      final code = termCode(t.trimester);
      if (t.gpa != null || t.cgpa != null) {
        gpa.putIfAbsent(code, () => (t.gpa, t.cgpa));
      }
    }
    final courses = <int, List<HistoryCourse>>{};
    for (final MapEntry(:key, :value)
        in (history?.byTrimester ?? const {}).entries) {
      (courses[termCode(key)] ??= []).addAll(value);
      names.putIfAbsent(termCode(key), () => key);
    }
    final codes = {...gpa.keys, ...courses.keys}.toList()
      ..sort((a, b) => b.compareTo(a));
    return [
      for (final c in codes)
        _Term(c, termName(c) ?? names[c] ?? 'Other', gpa[c]?.$1, gpa[c]?.$2,
            courses[c] ?? const []),
    ];
  }
}

/// Every trimester: the CGPA and how far the degree is, the GPAs, and all courses
/// with their grades.
class AllTerms extends ConsumerStatefulWidget {
  const AllTerms({super.key});

  @override
  ConsumerState<AllTerms> createState() => _AllTermsState();
}

class _AllTermsState extends ConsumerState<AllTerms> {
  @override
  void initState() {
    super.initState();
    ref.ensureLoaded([courseHistoryProvider]);
  }

  @override
  Widget build(BuildContext context) => ResourceView(
        provider: resultsProvider,
        loadingLabel: 'Loading your results…',
        errorTitle: 'Couldn’t load your results',
        builder: _content,
      );

  Widget _content(ResultsData results) {
    final historyState = ref.watch(courseHistoryProvider);
    final history = historyState.dataOrNull;
    final terms = _Term.merge(results, history);
    if (terms.isEmpty && historyState is! ResLoading) {
      return const EmptyState(
          icon: AppIcons.results, title: 'No results published yet');
    }
    final graded = [
      for (final t in terms.reversed)
        if (t.gpa != null) t
    ];
    // Past CGPAs give the current one away, so they hide together.
    final cgpaShown = ref
        .watch(revealedSecretsProvider.select((s) => s.contains(Secrets.cgpa)));
    final scheme = context.scheme;

    return TwoColumn(
      sideOnTop: true,
      sideWidth: 420,
      side: Stacked(
        children: [
          Reveal(
              child: _Degree(
                  cgpa: results.latestCgpa ?? history?.cgpa, history: history)),
          if (graded.length > 1)
            Reveal(
              index: 1,
              child: Section(
                title: 'GPA by trimester',
                child: Panel(
                  child: TrendChart(
                    labels: [for (final t in graded) t.name],
                    series: [
                      ChartSeries(
                          name: 'GPA',
                          color: scheme.primary,
                          values: [for (final t in graded) t.gpa]),
                      if (cgpaShown)
                        ChartSeries(
                            name: 'CGPA',
                            color: scheme.tertiary,
                            values: [for (final t in graded) t.cgpa]),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      main: Stacked(
        gap: Spacing.lg,
        children: [
          RowGroup(
            title: 'Trimesters',
            children: [
              for (final (i, t) in terms.indexed)
                Reveal(
                  index: Reveal.firstScreen(i, after: 1),
                  child: _TermRow(t,
                      open: i == 0,
                      // The only GPA so far is the CGPA.
                      showGpa: cgpaShown || graded.length > 1),
                ),
            ],
          ),
          if (historyState case ResError(:final message))
            ErrorState(
              title: 'Couldn’t load the courses',
              message: message,
              compact: true,
              onRetry: () => ref.refreshAll([courseHistoryProvider]),
            )
          else if (historyState is ResLoading)
            const LoadingState(label: 'Loading the courses of each term…'),
        ],
      ),
    );
  }
}

/// CGPA, credits, and the pace that finishes the degree in time.
class _Degree extends StatelessWidget {
  final double? cgpa;
  final CourseHistoryData? history;
  const _Degree({required this.cgpa, required this.history});

  static const _maxTrimesters = 12;

  @override
  Widget build(BuildContext context) {
    final h = history;
    final done = h?.completedCredits;
    final needed = h?.degreeRequirement;
    final left = done == null || needed == null
        ? null
        : (needed - done).clamp(0, needed);
    final terms =
        h == null ? 1 : (_maxTrimesters - h.trimesterGpas.length).clamp(1, 12);
    final colors = context.palette.tone(StatusTone.accent);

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
                child: StatBlock(
                  large: true,
                  label: 'CGPA',
                  value: cgpa?.toStringAsFixed(2) ?? '—',
                  secretId: cgpa == null ? null : Secrets.cgpa,
                ),
              ),
              if (done != null)
                Expanded(
                  child: StatBlock(
                    large: true,
                    label: 'Credits',
                    value: done.toStringAsFixed(0),
                    numeric: done,
                    format: (v) => v.toStringAsFixed(0),
                    note: needed == null
                        ? null
                        : 'of ${needed.toStringAsFixed(0)}',
                  ),
                ),
            ],
          ),
          if (h != null && left != null) ...[
            const SizedBox(height: Spacing.lg),
            WavyProgress(
              label: 'Degree completed',
              value: h.progress,
              trackColor: colors.onCard.withValues(alpha: 0.16),
            ),
            const SizedBox(height: Spacing.xs),
            Text(
              left == 0
                  ? 'All credits done'
                  : '${left.toStringAsFixed(0)} credits to go: about '
                      '${(left / terms).ceil()} a trimester to finish within '
                      '$_maxTrimesters trimesters',
              style: context.text.bodySmall?.copyWith(color: colors.onCard),
            ),
          ],
          if (h?.program != null || h?.batch != null) ...[
            const SizedBox(height: Spacing.md),
            Text([h!.program, h.batch].nonNulls.join(' · '),
                style: context.text.bodySmall?.copyWith(color: colors.onCard)),
          ],
          if (h?.probation != null) ...[
            const SizedBox(height: Spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(h!.probation!,
                  tone: StatusTone.danger, icon: AppIcons.warning),
            ),
          ],
        ],
      ),
    );
  }
}

class _TermRow extends StatelessWidget {
  final _Term term;
  final bool open;
  final bool showGpa;
  const _TermRow(this.term, {required this.open, required this.showGpa});

  static String _credits(double v) =>
      '${v.toStringAsFixed(v % 1 == 0 ? 0 : 1)} credits';

  @override
  Widget build(BuildContext context) {
    final t = term;
    final trailing = t.running
        ? const StatusBadge('Running', tone: StatusTone.accent)
        : t.gpa == null || !showGpa
            ? null
            : Text(t.gpa!.toStringAsFixed(2),
                style: context.text.titleMedium
                    ?.copyWith(fontFeatures: tabularFigures));
    if (t.courses.isEmpty) {
      return RowFrame(
          trailing: trailing,
          child: Text(t.name, style: context.text.titleSmall));
    }
    final n = t.courses.length;
    return ExpandRow(
      initiallyOpen: open,
      title: t.name,
      subtitle: '$n course${n == 1 ? '' : 's'} · ${_credits(t.credits)}',
      trailing: trailing,
      child: Column(
        children: [
          for (final c in t.courses)
            // Not part of the group any more, but of this row.
            GroupItem(
              corners: BorderRadius.circular(Radii.sm),
              color: Colors.transparent,
              onTap: c.courseCode == null
                  ? null
                  : () => context.push(CoursePage(
                      code: c.courseCode!,
                      title: c.courseName,
                      term: t.running ? null : t.code)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.sm, vertical: Spacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: CourseName(
                        code: c.courseCode ?? '—',
                        title: c.courseName,
                        extra: c.credit == null ? null : _credits(c.credit!),
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    if (!c.isRunning)
                      _Grade(letter: c.grade ?? '—', point: c.point),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Grade extends StatelessWidget {
  final String letter;
  final double? point;
  const _Grade({required this.letter, required this.point});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(letter,
              style: context.text.titleMedium?.copyWith(
                  color: letter.startsWith('F')
                      ? context.palette.tone(StatusTone.danger).ink
                      : null)),
          if (point != null)
            Text(point!.toStringAsFixed(2),
                style: context.text.bodySmall
                    ?.copyWith(fontFeatures: tabularFigures)),
        ],
      );
}
