import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';
import 'dates.dart';
import 'expressive_shape.dart';
import 'status_badge.dart';

const _dayNames = [
  'Saturday', 'Sunday', 'Monday', 'Tuesday', //
  'Wednesday', 'Thursday', 'Friday',
];

/// "8:30 AM" for minutes since midnight; "8 AM" with [short] on a full hour.
String clockLabel(int minutes, {bool short = false}) {
  final h = minutes ~/ 60 % 24, m = minutes % 60;
  final minute = short && m == 0 ? '' : ':${m.toString().padLeft(2, '0')}';
  return '${(h + 11) % 12 + 1}$minute ${h < 12 ? 'AM' : 'PM'}';
}

/// "8:30 – 9:50 AM", naming AM or PM twice only when they differ.
String clockRange(int start, int end) {
  final from = clockLabel(start), to = clockLabel(end);
  final same = from.substring(from.length - 2) == to.substring(to.length - 2);
  return '${same ? from.substring(0, from.length - 3) : from} – $to';
}

enum WeekEventStyle {
  /// A filled block.
  block,

  /// A thin strip at the side of the day, behind which other events stay
  /// readable: something that is on, but not for you.
  strip,

  /// Words on the empty column, for a gap between events.
  gap,
}

/// Something that happens at the same time every week.
class WeekEvent {
  /// The same event keeps its id, and so moves instead of blinking.
  final Object id;

  /// 0 is Saturday.
  final int day;

  /// Minutes since midnight.
  final int start;
  final int end;
  final String title;
  final String? subtitle;
  final ToneColors? colors;
  final WeekEventStyle style;
  final VoidCallback? onTap;

  /// Overlaps with something it must not overlap with.
  final bool clash;

  const WeekEvent({
    required this.id,
    required this.day,
    required this.start,
    required this.end,
    required this.title,
    this.subtitle,
    this.colors,
    this.style = WeekEventStyle.block,
    this.onTap,
    this.clash = false,
  });
}

/// A week of [events]: a column for each day, hours from top to bottom.
class WeekCalendar extends StatelessWidget {
  final List<WeekEvent> events;

  /// The current time. Marks today and the hour; null shows a week in general.
  final DateTime? now;

  /// Shows this day alone, below the names of all days.
  final int? focusDay;
  final ValueChanged<int>? onDayTap;

  /// What a day is about as a whole, e.g. a holiday.
  final Map<int, String> dayNotes;
  final double hourHeight;

  /// Days to keep even when nothing is on; others with events are added.
  final int minDays;

  const WeekCalendar({
    super.key,
    required this.events,
    this.now,
    this.focusDay,
    this.onDayTap,
    this.dayNotes = const {},
    this.hourHeight = 56,
    this.minDays = 5,
  });

  static const _dayGap = 4.0;

  List<int> get _weekDays {
    final today = now == null ? -1 : weekIndex(now!);
    return [
      for (var d = 0; d < 7; d++)
        if (d < minDays ||
            d == today ||
            d == focusDay ||
            events.any((e) => e.day == d))
          d,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final weekDays = _weekDays;
    final days = focusDay == null ? weekDays : [focusDay!];
    final shown = [
      for (final e in events)
        if (days.contains(e.day) && e.end > e.start) e,
    ];
    final timed = shown.where((e) => e.style != WeekEventStyle.gap);
    final from = timed.isEmpty
        ? 8 * 60
        : timed.map((e) => e.start).reduce(math.min) ~/ 60 * 60;
    final to = timed.isEmpty
        ? 16 * 60
        : math.max(from + 4 * 60,
            (timed.map((e) => e.end).reduce(math.max) + 59) ~/ 60 * 60);
    final notes = days.any(dayNotes.containsKey);
    final large = MediaQuery.textScalerOf(context).scale(10) / 10;

    return LayoutBuilder(builder: (context, c) {
      final gutter = (c.maxWidth < 480 ? 38.0 : 52.0) * math.min(large, 1.3);
      final colW = (c.maxWidth - gutter + _dayGap) / days.length - _dayGap;
      double left(int column) => gutter + column * (colW + _dayGap);
      double top(int minutes) => (minutes - from) / 60 * hourHeight;
      final height = top(to);
      final today = now == null ? null : weekIndex(now!);
      final minute = now == null ? -1 : now!.hour * 60 + now!.minute;
      final nowLine = days.contains(today) && minute >= from && minute <= to
          ? (left(days.indexOf(today!)), top(minute))
          : null;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.only(left: gutter),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, day) in weekDays.indexed) ...[
                  if (i > 0) const SizedBox(width: _dayGap),
                  Expanded(
                    child: _DayHeader(
                      day: day,
                      date: switch (now) {
                        final n? =>
                          DateTime(n.year, n.month, n.day + day - weekIndex(n)),
                        null => null,
                      },
                      today: day == today,
                      selected: day == focusDay,
                      onTap: onDayTap == null ? null : () => onDayTap!(day),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (notes)
            Padding(
              padding: EdgeInsets.only(left: gutter, bottom: _dayGap),
              child: Row(
                children: [
                  for (final (i, day) in days.indexed) ...[
                    if (i > 0) const SizedBox(width: _dayGap),
                    Expanded(child: _DayNote(dayNotes[day])),
                  ],
                ],
              ),
            ),
          SizedBox(
            height: height + Spacing.sm,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (i, day) in days.indexed)
                  AnimatedPositioned(
                    key: ValueKey('day $day'),
                    duration: _time(context),
                    curve: Motion.settle,
                    left: left(i),
                    top: 0,
                    width: colW,
                    height: height,
                    child: _DayColumn(
                      hours: (to - from) ~/ 60,
                      today: day == today,
                    ),
                  ),
                for (var t = from; t <= to; t += 60)
                  Positioned(
                    left: 0,
                    width: gutter - Spacing.sm,
                    // Beside the line it names; the first and last stay inside.
                    top: top(t) - (t == from ? 0 : 8),
                    child: ExcludeSemantics(
                      child: Text(clockLabel(t, short: true),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          softWrap: false,
                          style: context.text.labelSmall?.copyWith(
                              color: context.scheme.onSurfaceVariant)),
                    ),
                  ),
                // Behind the events, which would be hard to read through it.
                if (nowLine != null)
                  Positioned(
                    left: nowLine.$1,
                    top: nowLine.$2 - 1,
                    width: colW - 4,
                    height: 2,
                    child: ColoredBox(color: context.scheme.onSurface),
                  ),
                for (final (i, day) in days.indexed)
                  for (final p in _lanes([
                    for (final e in shown)
                      if (e.day == day) e
                  ]))
                    AnimatedPositioned(
                      key: ValueKey(p.event.id),
                      duration: _time(context),
                      curve: Motion.settle,
                      left: left(i) + 2 + p.offset * (colW - 4),
                      top: top(p.event.start) + 1,
                      width: math.max(p.width * (colW - 4) - p.gap, 3),
                      height: math.max(
                          top(p.event.end) - top(p.event.start) - 2, 8),
                      child: _Appear(child: _Block(p.event)),
                    ),
                if (nowLine != null)
                  Positioned(
                      left: nowLine.$1 - 4,
                      top: nowLine.$2 - 5,
                      child: StatusDot(context.scheme.onSurface, size: 10)),
              ],
            ),
          ),
        ],
      );
    });
  }

  static Duration _time(BuildContext context) =>
      reduceMotion(context) ? Duration.zero : Motion.spatialTime;

  /// Places a day's events next to each other where they overlap. Strips and
  /// gaps take no room from the blocks.
  static List<_Placed> _lanes(List<WeekEvent> events) {
    final placed = <_Placed>[];
    final strips = events.where((e) => e.style == WeekEventStyle.strip);
    for (final e in events) {
      switch (e.style) {
        case WeekEventStyle.strip:
          placed.add(_Placed(e, 0, 0, 0));
        case WeekEventStyle.gap:
          placed.add(_Placed(e, 0, 1, 0));
        case WeekEventStyle.block:
      }
    }
    final blocks = [
      for (final e in events)
        if (e.style == WeekEventStyle.block) e
    ]..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < blocks.length;) {
      // A run of blocks that each overlap an earlier one.
      var end = blocks[i].end;
      var j = i + 1;
      while (j < blocks.length && blocks[j].start < end) {
        end = math.max(end, blocks[j++].end);
      }
      final ends = <int>[];
      final lanes = <int>[];
      for (final e in blocks.sublist(i, j)) {
        var lane = ends.indexWhere((end) => end <= e.start);
        if (lane < 0) {
          lane = ends.length;
          ends.add(0);
        }
        ends[lane] = e.end;
        lanes.add(lane);
      }
      for (var k = i; k < j; k++) {
        final e = blocks[k];
        final inset = strips.any((s) => s.start < e.end && e.start < s.end);
        // Room for the strip at the left edge.
        final from = inset ? 0.1 : 0.0;
        final width = (1 - from) / ends.length;
        placed.add(_Placed(e, from + lanes[k - i] * width, width,
            lanes[k - i] < ends.length - 1 ? 2 : 0));
      }
      i = j;
    }
    return placed;
  }
}

class _Placed {
  final WeekEvent event;

  /// Share of the column.
  final double offset;
  final double width;
  final double gap;
  const _Placed(this.event, this.offset, this.width, this.gap);
}

class _DayHeader extends StatelessWidget {
  final int day;
  final DateTime? date;
  final bool today;
  final bool selected;
  final VoidCallback? onTap;
  const _DayHeader({
    required this.day,
    required this.date,
    required this.today,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final name = _dayNames[day];
    return Semantics(
      header: true,
      button: onTap != null,
      selected: selected,
      onTap: onTap,
      label: '$name${date == null ? '' : ' ${date!.day}'}'
          '${today ? ', today' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: AnimatedContainer(
          duration: Motion.effectsTime,
          curve: Motion.effects,
          margin: const EdgeInsets.only(bottom: Spacing.xs),
          padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
          decoration: BoxDecoration(
            color: selected
                ? scheme.secondaryContainer
                : scheme.secondaryContainer.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(shortDay(name),
                    style: context.text.labelMedium?.copyWith(
                        color:
                            today ? scheme.onSurface : scheme.onSurfaceVariant,
                        fontWeight: today ? FontWeight.w700 : null)),
              ),
              if (date != null)
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: today
                      ? ShapeDecoration(
                          color: scheme.primary, shape: const CookieBorder())
                      : null,
                  child: FittedBox(
                    child: Text('${date!.day}',
                        style: context.text.titleMedium?.copyWith(
                            color: today ? scheme.onPrimary : null,
                            fontFeatures: tabularFigures)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayNote extends StatelessWidget {
  final String? note;
  const _DayNote(this.note);

  @override
  Widget build(BuildContext context) {
    final text = note;
    if (text == null) return const SizedBox(height: 24);
    final scheme = context.scheme;
    return Tooltip(
      message: text,
      child: Container(
        height: 24,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Text(text,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: context.text.labelSmall
                ?.copyWith(color: scheme.onSecondaryContainer)),
      ),
    );
  }
}

/// The empty day: a card scored by the hours.
class _DayColumn extends StatelessWidget {
  final int hours;
  final bool today;
  const _DayColumn({required this.hours, required this.today});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final surface = scheme.surface;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ColumnPainter(
          hours: hours,
          fill: !today
              ? surface
              : scheme.brightness == Brightness.dark
                  ? scheme.surfaceContainerHigh
                  : Color.alphaBlend(
                      scheme.primaryContainer.withValues(alpha: 0.35), surface),
          line: context.palette.canvas,
        ),
      ),
    );
  }
}

class _ColumnPainter extends CustomPainter {
  final int hours;
  final Color fill;
  final Color line;
  const _ColumnPainter(
      {required this.hours, required this.fill, required this.line});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Offset.zero & size, const Radius.circular(Radii.md)),
        Paint()..color = fill);
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 1.5;
    for (var h = 1; h < hours; h++) {
      final y = size.height * h / hours;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), stroke);
    }
  }

  @override
  bool shouldRepaint(_ColumnPainter old) =>
      old.hours != hours || old.fill != fill || old.line != line;
}

/// Grows an event into place when it is added.
class _Appear extends StatelessWidget {
  final Widget child;
  const _Appear({required this.child});

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.spatialTime,
      curve: Motion.spatial,
      builder: (_, t, child) => Opacity(
        opacity: (t * 1.6).clamp(0, 1),
        child: Transform.scale(scale: 0.88 + 0.12 * t, child: child),
      ),
      child: child,
    );
  }
}

/// An event. It shows as much as fits: the title first, then the time, then the
/// rest.
class _Block extends StatelessWidget {
  final WeekEvent event;
  const _Block(this.event);

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final range = clockRange(event.start, event.end);
    final label = [
      event.title,
      event.subtitle,
      '${_dayNames[event.day]} $range',
      if (event.clash) 'clashes',
    ].nonNulls.join(', ');

    switch (event.style) {
      case WeekEventStyle.gap:
        return ExcludeSemantics(
          child: Center(
            child: Text(event.title,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.clip,
                style: context.text.labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        );
      case WeekEventStyle.strip:
        return OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: 5,
          maxWidth: 5,
          child: Tooltip(
            message: '${event.title}\n$range',
            child: Semantics(
              label: label,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: event.colors?.ink ?? scheme.outline,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      case WeekEventStyle.block:
    }

    final colors = event.colors ?? context.palette.tone(StatusTone.neutral);
    final ink = colors.onContainer;
    return Semantics(
      button: event.onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: event.onTap,
      child: Material(
        color: colors.container,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sm),
          side: event.clash
              ? BorderSide(color: scheme.error, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: event.onTap,
          child: LayoutBuilder(builder: (context, c) {
            final narrow = c.maxWidth < 72;
            final title = context.text.labelMedium!.copyWith(
                color: ink,
                fontWeight: FontWeight.w600,
                fontSize: narrow ? 11 : null,
                height: 1.2);
            final small = context.text.labelSmall!
                .copyWith(color: ink.withValues(alpha: 0.85), height: 1.25);
            final scale = MediaQuery.textScalerOf(context);
            double line(TextStyle s) => scale.scale(s.fontSize!) * s.height!;
            final pad = c.maxHeight < 30
                ? const EdgeInsets.symmetric(horizontal: 6)
                : EdgeInsets.symmetric(horizontal: narrow ? 5 : 8, vertical: 5);

            var room = c.maxHeight - pad.vertical - line(title);
            final time = !narrow && room >= line(small);
            if (time) room -= line(small);
            final titleLines =
                1 + math.max(0, room ~/ line(title)).clamp(0, narrow ? 3 : 1);
            room -= (titleLines - 1) * line(title);
            final sub = event.subtitle != null && room >= line(small);
            return Padding(
              padding: pad,
              child: ClipRect(
                child: OverflowBox(
                  alignment: c.maxHeight < 30
                      ? Alignment.centerLeft
                      : Alignment.topLeft,
                  maxHeight: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(event.title,
                          maxLines: titleLines,
                          overflow: narrow
                              ? TextOverflow.clip
                              : TextOverflow.ellipsis,
                          style: title),
                      if (time)
                        Text(range,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
                            style:
                                small.copyWith(fontFeatures: tabularFigures)),
                      if (sub)
                        Text(event.subtitle!,
                            maxLines: math.max(1, room ~/ line(small)),
                            overflow: TextOverflow.ellipsis,
                            style: small),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
