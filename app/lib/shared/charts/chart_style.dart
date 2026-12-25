import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';

/// How long charts take to draw in or change.
Duration chartDuration(BuildContext context) => reduceMotion(context)
    ? Duration.zero
    : const Duration(milliseconds: 650);

/// Dotted horizontal lines every [interval].
FlGridData chartGrid(BuildContext context, double interval) => FlGridData(
      show: true,
      drawVerticalLine: false,
      horizontalInterval: interval,
      getDrawingHorizontalLine: (_) => FlLine(
          color: context.scheme.outlineVariant,
          strokeWidth: 1,
          dashArray: [3, 4]),
    );

/// Bar tooltips: a dark bubble on touch, or, with [values] on, a plain number
/// above every bar.
BarTouchData barTouch(
  BuildContext context, {
  required bool values,
  required String Function(int x, int rod, double y) text,
}) {
  final p = context.palette;
  final style = context.text.labelSmall ?? const TextStyle();
  return BarTouchData(
    enabled: !values,
    touchTooltipData: BarTouchTooltipData(
      getTooltipColor: (_) => values ? Colors.transparent : p.ink,
      tooltipRoundedRadius: Radii.sm,
      tooltipPadding: values
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(
              horizontal: Spacing.md, vertical: Spacing.sm),
      tooltipMargin: 4,
      fitInsideHorizontally: true,
      fitInsideVertically: true,
      getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
        text(group.x, rodIndex, rod.toY),
        style.copyWith(
            color: values ? context.scheme.onSurface : p.onInk,
            fontWeight: FontWeight.w700),
      ),
    ),
  );
}
