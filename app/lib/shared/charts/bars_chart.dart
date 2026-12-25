import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../app_icons.dart';
import 'chart_chips.dart';
import 'chart_style.dart';

/// One bar in a [BarsChart].
class BarItem {
  final String label;
  final String? detail;
  final double value;
  final Color color;
  const BarItem(
      {required this.label,
      required this.value,
      required this.color,
      this.detail});
}

/// A categorical bar chart (e.g. attendance % per course) with a threshold
/// line, sorting control, value labels, and touch tooltips.
class BarsChart extends StatefulWidget {
  final List<BarItem> items;
  final double maxY;
  final (double, String)? threshold;
  final String Function(double v) format;
  final double height;
  const BarsChart({
    super.key,
    required this.items,
    required this.maxY,
    this.threshold,
    this.format = _pct,
    this.height = 220,
  });

  static String _pct(double v) => '${v.toStringAsFixed(0)}%';

  @override
  State<BarsChart> createState() => _BarsChartState();
}

class _BarsChartState extends State<BarsChart> {
  bool _sorted = false;
  bool _values = true;

  @override
  Widget build(BuildContext context) {
    final items = [...widget.items];
    if (_sorted) items.sort((a, b) => a.value.compareTo(b.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Two ends of a row; the second wraps below when text is large.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 4,
          children: [
            Wrap(spacing: 4, runSpacing: 4, children: [
              ChartChip(
                label: 'Course order',
                selected: !_sorted,
                onTap: () => setState(() => _sorted = false),
              ),
              ChartChip(
                label: 'Lowest first',
                selected: _sorted,
                onTap: () => setState(() => _sorted = true),
              ),
            ]),
            ChartChip(
              label: '',
              icon: AppIcons.showValues,
              tooltip: 'Show values',
              selected: _values,
              onTap: () => setState(() => _values = !_values),
            ),
          ],
        ),
        const SizedBox(height: Spacing.lg),
        RepaintBoundary(
          child: Semantics(
            label: [
              for (final it in items) '${it.label} ${widget.format(it.value)}',
            ].join(', '),
            child: ExcludeSemantics(
              child: SizedBox(
                  height: widget.height, child: _chart(context, items)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _chart(BuildContext context, List<BarItem> items) {
    final scheme = context.scheme;
    final p = context.palette;
    final n = items.length;
    final labelStyle =
        context.text.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    final rodW = (240 / math.max(n, 1)).clamp(10.0, 30.0);
    return BarChart(
      duration: chartDuration(context),
      curve: Curves.easeOutCubic,
      BarChartData(
        maxY: widget.maxY * (_values ? 1.12 : 1),
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: chartGrid(context, widget.maxY / 4),
        extraLinesData: widget.threshold == null
            ? null
            : ExtraLinesData(horizontalLines: [
                HorizontalLine(
                  y: widget.threshold!.$1,
                  color: p.dangerInk.withValues(alpha: 0.75),
                  strokeWidth: 1.5,
                  dashArray: [6, 4],
                  label: HorizontalLineLabel(
                    show: true,
                    alignment: Alignment.topRight,
                    style: labelStyle?.copyWith(color: p.dangerInk),
                    labelResolver: (_) => widget.threshold!.$2,
                  ),
                ),
              ]),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: widget.maxY / 4,
              getTitlesWidget: (v, meta) => v > widget.maxY
                  ? const SizedBox()
                  : SideTitleWidget(
                      axisSide: meta.axisSide,
                      space: 6,
                      child: Text(widget.format(v), style: labelStyle),
                    ),
            ),
          ),
          rightTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= n) return const SizedBox();
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  space: 8,
                  child: Text(items[i].label, style: labelStyle),
                );
              },
            ),
          ),
        ),
        barTouchData: barTouch(
          context,
          values: _values,
          text: (x, _, y) => _values
              ? widget.format(y)
              : '${items[x].detail ?? items[x].label}\n${widget.format(y)}',
        ),
        barGroups: [
          for (var x = 0; x < n; x++)
            BarChartGroupData(
              x: x,
              showingTooltipIndicators: _values ? const [0] : const [],
              barRods: [
                BarChartRodData(
                  toY: items[x].value,
                  width: rodW,
                  color: items[x].color,
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(rodW / 2)),
                  backDrawRodData: BackgroundBarChartRodData(
                    show: true,
                    toY: widget.maxY,
                    color: scheme.surfaceContainer,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
