import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../app_icons.dart';
import 'chart_chips.dart';
import 'chart_style.dart';

/// One data series for [TrendChart].
class ChartSeries {
  final String name;
  final Color color;

  /// One per x label; null = gap.
  final List<double?> values;
  const ChartSeries(
      {required this.name, required this.color, required this.values});
}

enum ChartMode { line, bars }

/// Multi-series trend chart with controls: Line/Bars, time range, value
/// labels, average line, and a toggleable legend. Smooth curves with a soft
/// area fill, an animated draw-in, and a touch crosshair with a tooltip.
class TrendChart extends StatefulWidget {
  final List<String> labels;
  final List<ChartSeries> series;
  final double height;
  final ChartMode initialMode;
  final String Function(double v) format;

  const TrendChart({
    super.key,
    required this.labels,
    required this.series,
    this.height = 230,
    this.initialMode = ChartMode.line,
    this.format = _twoDp,
  });

  static String _twoDp(double v) => v.toStringAsFixed(2);

  @override
  State<TrendChart> createState() => _TrendChartState();
}

/// What the chart draws: the switched-on series cut to the chosen range, and
/// the y axis that fits them.
class _Plot {
  final List<String> labels;
  final List<ChartSeries> series;
  final double minY;
  final double maxY;
  const _Plot(this.labels, this.series, this.minY, this.maxY);

  int get length => labels.length;
  double get interval => ((maxY - minY) / 4).clamp(0.0001, double.infinity);
}

class _TrendChartState extends State<TrendChart> {
  static const _ranges = [0, 6, 3]; // 0 = all, otherwise the last N

  late List<bool> _on = List.filled(widget.series.length, true);
  late ChartMode _mode = widget.initialMode;
  int _range = 0;
  bool _values = false;
  bool _average = false;

  @override
  void didUpdateWidget(TrendChart old) {
    super.didUpdateWidget(old);
    if (old.series.length != widget.series.length) {
      _on = List.filled(widget.series.length, true);
    }
  }

  void _toggleSeries(int i) {
    // The last one on stays on.
    if (_on[i] && _on.where((on) => on).length == 1) return;
    setState(() => _on[i] = !_on[i]);
  }

  _Plot _plot() {
    final count = widget.labels.length;
    final start = _range == 0 ? 0 : math.max(0, count - _range);
    final series = [
      for (final (i, s) in widget.series.indexed)
        if (_on[i])
          ChartSeries(name: s.name, color: s.color, values: [
            for (var x = start; x < count; x++)
              x < s.values.length ? s.values[x] : null,
          ]),
    ];
    final (minY, maxY) =
        _yRange([for (final s in series) ...s.values.whereType<double>()]);
    return _Plot(widget.labels.sublist(start), series, minY, maxY);
  }

  (double, double) _yRange(List<double> values) {
    if (values.isEmpty) return (0, 1);
    final bars = _mode == ChartMode.bars;
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if (bars) lo = math.min(0, lo);
    if (lo == hi) {
      lo -= 0.5;
      hi += 0.5;
    }
    final pad = (hi - lo) * 0.18;
    return (bars ? lo : math.max(0, lo - pad), hi + pad * (_values ? 1.8 : 1));
  }

  static double? _averageOf(ChartSeries s) {
    final v = s.values.whereType<double>().toList();
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }

  TextStyle? get _labelStyle => context.text.labelSmall
      ?.copyWith(color: context.scheme.onSurfaceVariant);

  @override
  Widget build(BuildContext context) {
    final plot = _plot();
    final lead = plot.series.isEmpty ? null : plot.series.first;
    final latest = lead?.values.whereType<double>().lastOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _controls(),
        const SizedBox(height: Spacing.lg),
        RepaintBoundary(
          child: Semantics(
            label: lead == null
                ? 'Chart'
                : '${lead.name}: latest ${widget.format(latest ?? 0)}',
            child: SizedBox(
              height: widget.height,
              child: AnimatedSwitcher(
                duration: chartDuration(context) == Duration.zero
                    ? Duration.zero
                    : Motion.medium,
                child: KeyedSubtree(
                  key: ValueKey(_mode),
                  child: _mode == ChartMode.line
                      ? _lineChart(plot)
                      : _barChart(plot),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.xs,
          children: [
            for (final (i, s) in widget.series.indexed)
              LegendChip(
                name: s.name,
                color: s.color,
                on: _on[i],
                onTap: () => _toggleSeries(i),
              ),
          ],
        ),
      ],
    );
  }

  Widget _controls() {
    const gap = SizedBox(width: 4);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChartChip(
            label: '',
            icon: AppIcons.lineChart,
            tooltip: 'Line chart',
            selected: _mode == ChartMode.line,
            onTap: () => setState(() => _mode = ChartMode.line),
          ),
          gap,
          ChartChip(
            label: '',
            icon: AppIcons.barChart,
            tooltip: 'Bar chart',
            selected: _mode == ChartMode.bars,
            onTap: () => setState(() => _mode = ChartMode.bars),
          ),
          const SizedBox(width: Spacing.md),
          if (widget.labels.length > 4) ...[
            for (final r in _ranges)
              if (r == 0 || widget.labels.length > r) ...[
                ChartChip(
                  label: r == 0 ? 'All' : 'Last $r',
                  selected: _range == r,
                  onTap: () => setState(() => _range = r),
                ),
                gap,
              ],
            const SizedBox(width: Spacing.sm),
          ],
          ChartChip(
            label: 'Values',
            icon: AppIcons.showValues,
            selected: _values,
            onTap: () => setState(() => _values = !_values),
          ),
          gap,
          ChartChip(
            label: 'Average',
            icon: Icons.horizontal_rule,
            selected: _average,
            onTap: () => setState(() => _average = !_average),
          ),
        ],
      ),
    );
  }

  ExtraLinesData _averageLine(_Plot plot) {
    final avg = _average && plot.series.isNotEmpty
        ? _averageOf(plot.series.first)
        : null;
    return ExtraLinesData(horizontalLines: [
      if (avg != null)
        HorizontalLine(
          y: avg,
          color: context.palette.ink.withValues(alpha: 0.55),
          strokeWidth: 1.5,
          dashArray: [4, 4],
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.topLeft,
            style: _labelStyle?.copyWith(color: context.scheme.onSurface),
            labelResolver: (_) => 'avg ${widget.format(avg)}',
          ),
        ),
    ]);
  }

  FlTitlesData _titles(_Plot plot) {
    final style = _labelStyle;
    final n = plot.length;
    final interval = plot.interval;
    // Thin the x labels when crowded.
    final step = n > 8 ? (n / 7).ceil() : 1;
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40,
          interval: interval,
          getTitlesWidget: (v, meta) {
            if (v <= plot.minY + interval * 0.2 ||
                v >= plot.maxY - interval * 0.2) {
              return const SizedBox();
            }
            return SideTitleWidget(
              axisSide: meta.axisSide,
              space: 6,
              child: Text(widget.format(v), style: style),
            );
          },
        ),
      ),
      rightTitles: const AxisTitles(),
      topTitles: const AxisTitles(),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 30,
          interval: 1,
          getTitlesWidget: (v, meta) {
            final i = v.toInt();
            if (i < 0 || i >= n || v != i) return const SizedBox();
            if (i % step != 0 && i != n - 1) return const SizedBox();
            return SideTitleWidget(
              axisSide: meta.axisSide,
              space: 8,
              child: Text(_short(plot.labels[i]), style: style),
            );
          },
        ),
      ),
    );
  }

  static final _whitespace = RegExp(r'\s+');
  static final _fourDigits = RegExp(r'^\d{4}$');

  /// "Spring 2026" to "Spr '26".
  static String _short(String label) {
    final parts = label.trim().split(_whitespace);
    if (parts.length >= 2 && _fourDigits.hasMatch(parts.last)) {
      final season = parts.sublist(0, parts.length - 1).join(' ');
      final s = season.length > 3 ? season.substring(0, 3) : season;
      return "$s '${parts.last.substring(2)}";
    }
    return label.length > 10 ? '${label.substring(0, 9)}…' : label;
  }

  Widget _lineChart(_Plot plot) {
    final scheme = context.scheme;
    final bars = [
      for (final s in plot.series)
        LineChartBarData(
          spots: [
            for (final (x, v) in s.values.indexed)
              if (v != null) FlSpot(x.toDouble(), v),
          ],
          isCurved: true,
          curveSmoothness: 0.32,
          preventCurveOverShooting: true,
          color: s.color,
          barWidth: 3.5,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
              radius: 4,
              color: scheme.surface,
              strokeColor: s.color,
              strokeWidth: 2.5,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                s.color
                    .withValues(alpha: plot.series.length == 1 ? 0.28 : 0.16),
                s.color.withValues(alpha: 0),
              ],
            ),
          ),
        ),
    ];
    return LineChart(
      duration: chartDuration(context),
      curve: Curves.easeOutCubic,
      LineChartData(
        minY: plot.minY,
        maxY: plot.maxY,
        minX: -0.3,
        maxX: plot.length - 0.7,
        gridData: chartGrid(context, plot.interval),
        titlesData: _titles(plot),
        borderData: FlBorderData(show: false),
        extraLinesData: _averageLine(plot),
        showingTooltipIndicators: [
          if (_values)
            for (final (b, bar) in bars.indexed)
              for (final spot in bar.spots)
                ShowingTooltipIndicators([LineBarSpot(bar, b, spot)]),
        ],
        lineTouchData: _values ? _valueLabels() : _crosshair(plot),
        lineBarsData: bars,
      ),
    );
  }

  /// A plain number above every point.
  LineTouchData _valueLabels() => LineTouchData(
        enabled: false,
        handleBuiltInTouches: false,
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => Colors.transparent,
          tooltipPadding: EdgeInsets.zero,
          tooltipMargin: 6,
          getTooltipItems: (spots) => [
            for (final s in spots)
              LineTooltipItem(
                widget.format(s.y),
                (_labelStyle ?? const TextStyle()).copyWith(
                    color: context.scheme.onSurface,
                    fontWeight: FontWeight.w700),
              ),
          ],
        ),
      );

  /// A guide line and a dark bubble that follow the finger.
  LineTouchData _crosshair(_Plot plot) {
    final scheme = context.scheme;
    final p = context.palette;
    return LineTouchData(
      touchSpotThreshold: 28,
      getTouchedSpotIndicator: (bar, spots) => [
        for (final _ in spots)
          TouchedSpotIndicatorData(
            FlLine(
                color: scheme.outline, strokeWidth: 1.5, dashArray: [4, 3]),
            FlDotData(
              getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                radius: 6,
                color: bar.color ?? p.accent,
                strokeColor: scheme.surface,
                strokeWidth: 3,
              ),
            ),
          ),
      ],
      touchTooltipData: LineTouchTooltipData(
        getTooltipColor: (_) => p.ink,
        tooltipRoundedRadius: Radii.sm,
        fitInsideHorizontally: true,
        fitInsideVertically: true,
        tooltipPadding: const EdgeInsets.symmetric(
            horizontal: Spacing.md, vertical: Spacing.sm),
        getTooltipItems: (spots) => [
          for (final (order, spot) in spots.indexed)
            _tooltip(plot, spot, withLabel: order == 0),
        ],
      ),
    );
  }

  LineTooltipItem _tooltip(_Plot plot, LineBarSpot spot,
      {required bool withLabel}) {
    final p = context.palette;
    // While a series is being switched off the chart can still report it.
    final s = plot.series[math.min(spot.barIndex, plot.series.length - 1)];
    final x = spot.x.toInt();
    final label = x >= 0 && x < plot.length ? plot.labels[x] : '';
    final base = context.text.labelMedium ?? const TextStyle();
    return LineTooltipItem(
      '',
      base,
      children: [
        if (withLabel)
          TextSpan(
              text: '$label\n',
              style: base.copyWith(color: p.onInk.withValues(alpha: 0.7))),
        TextSpan(text: '● ', style: base.copyWith(color: s.color)),
        TextSpan(
            text: '${s.name}  ',
            style: base.copyWith(color: p.onInk.withValues(alpha: 0.85))),
        TextSpan(
            text: widget.format(spot.y),
            style: base.copyWith(
                color: p.onInk,
                fontWeight: FontWeight.w700,
                fontFeatures: tabularFigures)),
      ],
    );
  }

  Widget _barChart(_Plot plot) {
    final groupW = 280 / math.max(plot.length, 1);
    final rodW = (groupW / (plot.series.length + 0.8)).clamp(6.0, 22.0);
    return BarChart(
      duration: chartDuration(context),
      curve: Curves.easeOutCubic,
      BarChartData(
        minY: plot.minY,
        maxY: plot.maxY,
        gridData: chartGrid(context, plot.interval),
        titlesData: _titles(plot),
        borderData: FlBorderData(show: false),
        extraLinesData: _averageLine(plot),
        alignment: BarChartAlignment.spaceAround,
        barTouchData: barTouch(
          context,
          values: _values,
          text: (x, rod, y) => _values
              ? widget.format(y)
              : '${plot.labels[x]}\n'
                  '${plot.series[rod].name}  ${widget.format(y)}',
        ),
        barGroups: [
          for (var x = 0; x < plot.length; x++)
            BarChartGroupData(
              x: x,
              barsSpace: 4,
              showingTooltipIndicators: _values
                  ? [for (var r = 0; r < plot.series.length; r++) r]
                  : const [],
              barRods: [
                for (final s in plot.series)
                  BarChartRodData(
                    toY: s.values[x] ?? 0,
                    fromY: plot.minY,
                    width: rodW,
                    color: s.color,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(rodW / 2)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
