import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_icons.dart';
import 'dates.dart';
import 'expressive_shape.dart';
import 'group.dart';

/// Something on one or more days of a [MonthCalendar].
class MonthEvent {
  final Object id;
  final String title;
  final DateTime start;
  final DateTime end;
  final ToneColors colors;
  const MonthEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.colors,
  });
}

/// A month of days with bars for its events: with their names where there is
/// room, thin otherwise.
class MonthCalendar extends StatelessWidget {
  /// Any day of the month to show.
  final DateTime month;
  final DateTime today;
  final DateTime? selected;
  final List<MonthEvent> events;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onDay;
  const MonthCalendar({
    super.key,
    required this.month,
    required this.today,
    this.selected,
    required this.events,
    required this.onMonth,
    required this.onDay,
  });

  static const _days = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final last = DateTime(month.year, month.month + 1, 0);
    final lead = weekIndex(first);
    final weeks = (lead + last.day + 6) ~/ 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: Spacing.xs),
                child: AnimatedSwitcher(
                  duration: Motion.effectsTime,
                  layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [...previous, if (current != null) current]),
                  child: Text(monthYear(first),
                      key: ValueKey(first), style: context.text.titleLarge),
                ),
              ),
            ),
            if (first.year != today.year || first.month != today.month)
              TextButton(
                  onPressed: () => onMonth(today), child: const Text('Today')),
            IconButton(
              icon: const Icon(AppIcons.chevronLeft),
              tooltip: 'Previous month',
              onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
            ),
            IconButton(
              icon: const Icon(AppIcons.chevron),
              tooltip: 'Next month',
              onPressed: () => onMonth(DateTime(month.year, month.month + 1)),
            ),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final d in _days)
                Expanded(
                  child: Text(d,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: context.text.labelMedium
                          ?.copyWith(color: context.scheme.onSurfaceVariant)),
                ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.xs),
        AnimatedSize(
          duration: Motion.spatialFastTime,
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              for (var w = 0; w < weeks; w++) ...[
                if (w > 0) const SizedBox(height: groupGap),
                _Week(
                  month: this,
                  from: DateTime(first.year, first.month, 1 - lead + w * 7),
                  row: w,
                  rows: weeks,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Week extends StatelessWidget {
  final MonthCalendar month;
  final DateTime from;
  final int row;
  final int rows;
  const _Week(
      {required this.month,
      required this.from,
      required this.row,
      required this.rows});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final named = c.maxWidth >= 640;
        final cell = (c.maxWidth - 6 * groupGap) / 7;
        final scale =
            math.min(MediaQuery.textScalerOf(context).scale(10) / 10, 1.4);
        final barH = named ? 20.0 * scale : 5.0;
        final barTop = 34.0 * scale;
        const maxLanes = 3;

        // The bars of this week, each in the first lane that is free.
        final bars = <(MonthEvent, int, int, int)>[]; // event, from, to, lane
        final taken = <int>[];
        for (final e in month.events) {
          final a = daysBetween(from, e.start), b = daysBetween(from, e.end);
          if (b < 0 || a > 6) continue;
          final start = math.max(a, 0);
          var lane = taken.indexWhere((end) => end < start);
          if (lane < 0) {
            lane = taken.length;
            taken.add(0);
          }
          taken[lane] = math.min(b, 6);
          if (lane < maxLanes) bars.add((e, start, math.min(b, 6), lane));
        }

        return SizedBox(
          height: barTop + maxLanes * (barH + 2) + 6,
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var d = 0; d < 7; d++) ...[
                    if (d > 0) const SizedBox(width: groupGap),
                    Expanded(child: _day(context, d, scale)),
                  ],
                ],
              ),
              for (final (e, a, b, lane) in bars)
                Positioned(
                  left: a * (cell + groupGap) + 4,
                  width: (b - a + 1) * (cell + groupGap) - groupGap - 8,
                  top: barTop + lane * (barH + 2),
                  height: barH,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Container(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: named ? e.colors.container : e.colors.ink,
                          borderRadius: BorderRadius.circular(named ? 6 : 3),
                        ),
                        child: named
                            ? Text(e.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.labelSmall
                                    ?.copyWith(color: e.colors.onContainer))
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      });

  Widget _day(BuildContext context, int d, double scale) {
    final scheme = context.scheme;
    final date = DateTime(from.year, from.month, from.day + d);
    final outside = date.month != month.month.month;
    final isToday = daysBetween(date, month.today) == 0;
    final selected =
        month.selected != null && daysBetween(date, month.selected!) == 0;
    final names = [
      for (final e in month.events)
        if (daysBetween(e.start, date) >= 0 && daysBetween(date, e.end) >= 0)
          e.title,
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: [
        '${weekdayName(date)} ${date.day} ${monthShort(date)}',
        if (isToday) 'today',
        ...names,
      ].join(', '),
      excludeSemantics: true,
      onTap: () => month.onDay(date),
      child: GroupItem(
        corners: groupCorners(row: row, rows: rows, col: d, cols: 7),
        color:
            outside ? scheme.surface.withValues(alpha: 0.45) : scheme.surface,
        selected: selected,
        onTap: () => month.onDay(date),
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: const EdgeInsets.only(top: 3),
            width: 28 * scale,
            height: 28 * scale,
            alignment: Alignment.center,
            decoration: isToday
                ? ShapeDecoration(
                    color: scheme.primary, shape: const CookieBorder())
                : null,
            child: Text('${date.day}',
                style: context.text.labelLarge?.copyWith(
                    color: isToday
                        ? scheme.onPrimary
                        : outside
                            ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
                            : null,
                    fontFeatures: tabularFigures)),
          ),
        ),
      ),
    );
  }
}
