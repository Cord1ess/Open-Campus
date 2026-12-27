import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import 'cgpa_analysis.dart';
import 'grade_outlook.dart';
import 'next_term.dart';
import 'value_bar.dart';

final _analysisProvider = Provider.autoDispose<CgpaAnalysis?>(
    (ref) => switch (ref.watch(transcriptProvider)) {
          final transcript? => CgpaAnalysis.of(transcript),
          null => null,
        });

/// Which trimesters, courses and retakes made the CGPA what it is.
class ShapedPage extends StatelessWidget {
  const ShapedPage({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'What shaped your CGPA',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) => const _Analysis(),
        ),
      );
}

class _Analysis extends ConsumerWidget {
  const _Analysis();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(_analysisProvider);
    final transcript = ref.watch(transcriptProvider);
    if (a == null || transcript == null || a.shares.isEmpty) {
      return const EmptyState(
        icon: AppIcons.results,
        title: 'No grades yet',
        message: 'This page fills once UCAM has your first grades.',
      );
    }
    // What adds up to the CGPA stays hidden as long as it does.
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final cgpa = transcript.history.cgpa ?? transcript.cgpaWith(const []);
    final mark = shown && cgpa != null ? cgpa / maxGradePoint : null;
    return TwoColumn(
      sideWidth: 420,
      sideOnTop: true,
      side: Stacked(children: [
        Reveal(
            child: _Summary(
                analysis: a, cgpa: cgpa, credits: transcript.creditsCounted)),
        if (a.terms.length > 1)
          Reveal(index: 1, child: _OverTime(a.terms, shown: shown)),
        if (a.hasLoads) Reveal(index: 2, child: _Loads(a.terms)),
      ]),
      main: Stacked(children: [
        Reveal(index: 1, child: _Shares(a.shares, shown: shown)),
        // The only average is the CGPA.
        if (a.subjects.length > 1)
          Reveal(
            index: 2,
            child:
                _Averages(title: 'By subject', groups: a.subjects, mark: mark),
          ),
        if (a.kinds.length > 1)
          Reveal(
            index: 3,
            child: _Averages(
                title: 'Theory and labs', groups: a.kinds, mark: mark),
          ),
        if (a.retakes.isNotEmpty)
          Reveal(index: 4, child: _Retaken(a, shown: shown)),
      ]),
    );
  }
}

class _Summary extends StatelessWidget {
  final CgpaAnalysis analysis;
  final double? cgpa;
  final double credits;
  const _Summary(
      {required this.analysis, required this.cgpa, required this.credits});

  @override
  Widget build(BuildContext context) {
    final terms = analysis.terms;
    TermResult pick(bool Function(TermResult a, TermResult b) first) =>
        terms.reduce((a, b) => first(b, a) ? b : a);
    return Panel(
      colors: context.palette.tone(StatusTone.accent),
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatBlock(
            label: 'CGPA now',
            value: cgpa?.toStringAsFixed(2) ?? '—',
            large: true,
            secretId: cgpa == null ? null : Secrets.cgpa,
            note: 'From ${analysis.shares.length} courses with '
                '${_credits(credits)}',
          ),
          if (terms.length > 1) ...[
            const SizedBox(height: Spacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (label, term) in [
                  ('Best trimester', pick((a, b) => a.gpa > b.gpa)),
                  ('Lowest', pick((a, b) => a.gpa < b.gpa)),
                ]) ...[
                  if (label == 'Lowest') const SizedBox(width: Spacing.md),
                  Expanded(
                    child: StatBlock(
                      label: label,
                      value: term.gpa.toStringAsFixed(2),
                      note: term.name,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _credits(double v) => '${credits(v)} credit${v == 1 ? '' : 's'}';

/// Small print under a group.
class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding:
            const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, Spacing.xs, 0),
        child: Text(text, style: context.text.bodySmall),
      );
}

class _OverTime extends StatelessWidget {
  final List<TermResult> terms;
  final bool shown;
  const _OverTime(this.terms, {required this.shown});

  @override
  Widget build(BuildContext context) => Section(
        title: 'Trimester by trimester',
        child: Panel(
          child: TrendChart(
            labels: [for (final t in terms) t.name],
            series: [
              ChartSeries(
                  name: 'GPA',
                  color: context.scheme.primary,
                  values: [for (final t in terms) t.gpa]),
              if (shown)
                ChartSeries(
                    name: 'CGPA',
                    color: context.scheme.tertiary,
                    values: [for (final t in terms) t.cgpa]),
            ],
          ),
        ),
      );
}

/// What each course adds to the CGPA or takes from it.
class _Shares extends StatefulWidget {
  final List<({HistoryCourse course, double share})> shares;
  final bool shown;
  const _Shares(this.shares, {required this.shown});

  @override
  State<_Shares> createState() => _SharesState();
}

class _SharesState extends State<_Shares> {
  /// How many from either end are shown at first.
  static const _ends = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    const title = 'What each course adds or takes';
    if (!widget.shown) {
      return const Section(
        title: title,
        child: InfoNote(
            icon: AppIcons.visibility,
            text: 'Show your CGPA to see which courses lift it and which pull '
                'it down.'),
      );
    }
    final shares = widget.shares;
    final most = shares.fold(0.0, (m, s) => math.max(m, s.share.abs()));
    Widget bar(({HistoryCourse course, double share}) s) => ValueBar(
          title: s.course.courseName ?? s.course.courseCode!,
          subtitle: [
            s.course.courseCode!,
            s.course.grade ?? letterOf(s.course.point!),
            _credits(s.course.credit!),
          ].join(' · '),
          value: signed(s.share),
          fraction: most == 0 ? 0 : s.share / most,
          bothWays: true,
        );
    final between = shares.length - 2 * _ends;
    final short = !_all && between > 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          title: title,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in short ? shares.take(_ends) : shares) bar(s),
                if (short) ...[
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _all = true),
                      child: Text('Show the $between in between'),
                    ),
                  ),
                  for (final s in shares.skip(shares.length - _ends)) bar(s),
                ],
              ],
            ),
          ),
        ),
        const _Note('Compared with a course at exactly your CGPA. More credits '
            'count more.'),
      ],
    );
  }
}

class _Averages extends StatelessWidget {
  final String title;
  final List<GroupAverage> groups;
  final double? mark;
  const _Averages(
      {required this.title, required this.groups, required this.mark});

  @override
  Widget build(BuildContext context) => Section(
        title: title,
        trailing: mark == null ? null : const Text('The line is your CGPA'),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final g in groups)
                ValueBar(
                  title: g.name,
                  subtitle: '${g.courses} course${g.courses == 1 ? '' : 's'}'
                      ' · ${_credits(g.credits)}',
                  value: g.average.toStringAsFixed(2),
                  fraction: g.average / maxGradePoint,
                  mark: mark,
                ),
            ],
          ),
        ),
      );
}

/// Each trimester by its credits and its GPA.
class _Loads extends StatelessWidget {
  final List<TermResult> terms;
  const _Loads(this.terms);

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final style =
        context.text.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    double least(double Function(TermResult) of) =>
        terms.map(of).reduce(math.min);
    double most(double Function(TermResult) of) =>
        terms.map(of).reduce(math.max);
    final minX = (least((t) => t.credits) - 1).floorToDouble();
    final maxX = (most((t) => t.credits) + 1).ceilToDouble();
    final minY = ((least((t) => t.gpa) - 0.1) * 2).floorToDouble() / 2;
    final step = maxX - minX > 8 ? 3.0 : 1.0;
    AxisTitles axis(String name, double interval, double room,
            String Function(double) format) =>
        AxisTitles(
          axisNameWidget: Text(name, style: style),
          axisNameSize: 20,
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: room,
            interval: interval,
            getTitlesWidget: (v, meta) => (v / interval) % 1 != 0
                ? const SizedBox()
                : SideTitleWidget(
                    axisSide: meta.axisSide,
                    child: Text(format(v), style: style)),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          title: 'Credits and GPA',
          child: Panel(
            child: Semantics(
              label: [
                for (final t in terms)
                  '${t.name}: ${_credits(t.credits)}, GPA '
                      '${t.gpa.toStringAsFixed(2)}',
              ].join('. '),
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 220,
                  child: ScatterChart(
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : Motion.spatialTime,
                    ScatterChartData(
                      minX: minX,
                      maxX: maxX,
                      minY: math.max(0, minY),
                      // Room for a dot at the very top.
                      maxY: maxGradePoint + 0.1,
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 0.5,
                        getDrawingHorizontalLine: (_) => FlLine(
                            color: scheme.outlineVariant, strokeWidth: 1),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles:
                            axis('GPA', 0.5, 32, (v) => v.toStringAsFixed(1)),
                        bottomTitles: axis('Credits in the trimester', step, 24,
                            (v) => v.toStringAsFixed(0)),
                      ),
                      scatterSpots: [
                        for (final t in terms)
                          ScatterSpot(
                            t.credits,
                            t.gpa,
                            dotPainter: FlDotCirclePainter(
                              radius: 6,
                              color: scheme.primary,
                              strokeColor: scheme.surface,
                              strokeWidth: 2,
                            ),
                          ),
                      ],
                      scatterTouchData: ScatterTouchData(
                        touchSpotThreshold: 16,
                        touchTooltipData: ScatterTouchTooltipData(
                          getTooltipColor: (_) => scheme.inverseSurface,
                          tooltipRoundedRadius: Radii.sm,
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipItems: (spot) => ScatterTooltipItem(
                            [
                              for (final t in terms)
                                if (t.credits == spot.x && t.gpa == spot.y)
                                  t.name,
                              '${_credits(spot.x)}, GPA '
                                  '${spot.y.toStringAsFixed(2)}',
                            ].join('\n'),
                            textStyle: context.text.labelMedium!.copyWith(
                                color: scheme.onInverseSurface,
                                fontFeatures: tabularFigures),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const _Note('Each dot is a trimester. The courses differ too, so this '
            'doesn’t show that credits are the reason.'),
      ],
    );
  }
}

class _Retaken extends StatelessWidget {
  final CgpaAnalysis analysis;
  final bool shown;
  const _Retaken(this.analysis, {required this.shown});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            title: 'Courses you took again',
            trailing: shown && analysis.retakes.length > 1
                ? Text('${signed(analysis.retakeChange)} together')
                : null,
            children: [
              for (final (:first, :latest, :change) in analysis.retakes)
                RowFrame(
                  trailing: shown
                      ? Text(signed(change),
                          style: context.text.titleMedium
                              ?.copyWith(fontFeatures: tabularFigures))
                      : null,
                  child: CourseName(
                    code: latest.courseCode!,
                    title: latest.courseName,
                    extra: 'from ${first.grade ?? letterOf(first.point!)} to '
                        '${latest.grade ?? letterOf(latest.point!)}',
                  ),
                ),
            ],
          ),
          if (shown)
            const _Note(
                'Your CGPA now, compared with what it would be with the '
                'first grade.'),
        ],
      );
}
