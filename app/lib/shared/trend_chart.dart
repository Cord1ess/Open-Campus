import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';
import 'status_badge.dart';

/// The values of one line, or of one set of bars, in a [TrendChart].
class ChartSeries {
  final String name;
  final Color color;

  /// One per label; null leaves a gap.
  final List<double?> values;
  const ChartSeries(
      {required this.name, required this.color, required this.values});
}

/// How something went over the trimesters: lines for a level such as a GPA,
/// [bars] for amounts. Touching it shows the figures.
class TrendChart extends StatelessWidget {
  /// "Spring 2026" and the like.
  final List<String> labels;
  final List<ChartSeries> series;
  final bool bars;
  final double height;
  final String Function(double v) format;

  const TrendChart({
    super.key,
    required this.labels,
    required this.series,
    this.bars = false,
    this.height = 200,
    this.format = _twoDecimals,
  });

  static String _twoDecimals(double v) => v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (series.length > 1) ...[
            Wrap(
              spacing: Spacing.lg,
              runSpacing: Spacing.xs,
              children: [
                for (final s in series)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusDot(s.color, size: 10),
                      const SizedBox(width: 6),
                      Text(s.name, style: context.text.labelMedium),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: Spacing.md),
          ],
          RepaintBoundary(
            child: Semantics(
              label: [
                for (final s in series)
                  '${s.name}: ${[
                    for (final (i, v) in s.values.indexed)
                      if (v != null) '${labels[i]} ${format(v)}',
                  ].join(', ')}',
              ].join('. '),
              child: ExcludeSemantics(
                child: SizedBox(
                  height: height,
                  child: bars ? _bars(context) : _lines(context),
                ),
              ),
            ),
          ),
        ],
      );

  (double, double) get _range {
    final all = [for (final s in series) ...s.values.nonNulls];
    if (all.isEmpty) return (0, 1);
    final hi = all.reduce(math.max);
    if (bars) return (0, hi <= 0 ? 1 : hi * 1.1);
    final lo = all.reduce(math.min);
    final pad = lo == hi ? 0.5 : (hi - lo) * 0.2;
    return (math.max(0, lo - pad), hi + pad);
  }

  static Duration _time(BuildContext context) =>
      reduceMotion(context) ? Duration.zero : Motion.spatialTime;

  FlGridData _grid(BuildContext context, double interval) => FlGridData(
        drawVerticalLine: false,
        horizontalInterval: interval,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: context.scheme.outlineVariant, strokeWidth: 1),
      );

  FlTitlesData _titles(BuildContext context, double minY, double maxY) {
    final style = context.text.labelSmall
        ?.copyWith(color: context.scheme.onSurfaceVariant);
    final interval = (maxY - minY) / 4;
    // Names every so many labels when they would run into each other.
    final step = labels.length > 6 ? (labels.length / 5).ceil() : 1;
    final last = labels.length - 1;
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 44,
          interval: interval,
          getTitlesWidget: (v, meta) =>
              v <= minY + interval * 0.2 || v >= maxY - interval * 0.2
                  ? const SizedBox()
                  : SideTitleWidget(
                      axisSide: meta.axisSide,
                      child: Text(format(v), style: style),
                    ),
        ),
      ),
      rightTitles: const AxisTitles(),
      topTitles: const AxisTitles(),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 28,
          interval: 1,
          getTitlesWidget: (v, meta) {
            final i = v.toInt();
            return v != i || i < 0 || i > last || (last - i) % step != 0
                ? const SizedBox()
                : SideTitleWidget(
                    axisSide: meta.axisSide,
                    child: Text(_short(labels[i]), style: style),
                  );
          },
        ),
      ),
    );
  }

  static final _termLabel = RegExp(r'^(\w{3})\w*\s+\d{2}(\d{2})$');

  /// "Spring 2026" to "Spr 26".
  static String _short(String label) {
    final m = _termLabel.firstMatch(label.trim());
    return m == null ? label : '${m[1]} ${m[2]}';
  }

  static const _tooltipPadding =
      EdgeInsets.symmetric(horizontal: Spacing.md, vertical: Spacing.sm);

  TextStyle _tooltipStyle(BuildContext context) =>
      context.text.labelMedium!.copyWith(
          color: context.scheme.onInverseSurface, fontFeatures: tabularFigures);

  Widget _lines(BuildContext context) {
    final scheme = context.scheme;
    final (minY, maxY) = _range;
    return LineChart(
      duration: _time(context),
      curve: Motion.settle,
      LineChartData(
        minY: minY,
        maxY: maxY,
        minX: -0.25,
        maxX: labels.length - 0.75,
        gridData: _grid(context, (maxY - minY) / 4),
        titlesData: _titles(context, minY, maxY),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchSpotThreshold: 32,
          getTouchedSpotIndicator: (bar, spots) => [
            for (final _ in spots)
              TouchedSpotIndicatorData(
                FlLine(color: scheme.outline, strokeWidth: 1.5),
                FlDotData(
                  getDotPainter: (_, __, bar, ____) => FlDotCirclePainter(
                    radius: 6,
                    color: bar.color ?? scheme.primary,
                    strokeColor: scheme.surface,
                    strokeWidth: 3,
                  ),
                ),
              ),
          ],
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => scheme.inverseSurface,
            tooltipRoundedRadius: Radii.sm,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: _tooltipPadding,
            getTooltipItems: (spots) => [
              for (final (i, spot) in spots.indexed)
                LineTooltipItem(
                  '${i == 0 ? '${labels[spot.x.toInt()]}\n' : ''}'
                  '${series[spot.barIndex].name} ${format(spot.y)}',
                  _tooltipStyle(context),
                ),
            ],
          ),
        ),
        lineBarsData: [
          for (final s in series)
            LineChartBarData(
              spots: [
                for (final (x, v) in s.values.indexed)
                  if (v != null) FlSpot(x.toDouble(), v),
              ],
              isCurved: true,
              curveSmoothness: 0.3,
              preventCurveOverShooting: true,
              color: s.color,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: FlDotData(
                getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                    radius: 3.5, color: s.color, strokeWidth: 0),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bars(BuildContext context) {
    final (minY, maxY) = _range;
    return LayoutBuilder(builder: (context, c) {
      final slot = (c.maxWidth - 44) / math.max(labels.length, 1);
      final width = (slot * 0.62 / series.length).clamp(4.0, 28.0);
      return BarChart(
        duration: _time(context),
        curve: Motion.settle,
        BarChartData(
          minY: minY,
          maxY: maxY,
          gridData: _grid(context, (maxY - minY) / 4),
          titlesData: _titles(context, minY, maxY),
          borderData: FlBorderData(show: false),
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => context.scheme.inverseSurface,
              tooltipRoundedRadius: Radii.sm,
              tooltipPadding: _tooltipPadding,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItem: (group, _, rod, i) => BarTooltipItem(
                '${labels[group.x]}\n${series[i].name} ${format(rod.toY)}',
                _tooltipStyle(context),
              ),
            ),
          ),
          barGroups: [
            for (var x = 0; x < labels.length; x++)
              BarChartGroupData(
                x: x,
                barsSpace: groupGap,
                barRods: [
                  for (final s in series)
                    BarChartRodData(
                      toY: s.values[x] ?? 0,
                      width: width,
                      color: s.color,
                      borderRadius: BorderRadius.circular(
                          math.min(width / 2, Radii.sm)),
                    ),
                ],
              ),
          ],
        ),
      );
    });
  }
}
