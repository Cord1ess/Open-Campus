import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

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

  /// Short facts below the title, the most important first: the section, the
  /// room.
  final List<String> details;
  final ToneColors? colors;
  final VoidCallback? onTap;

  /// Overlaps with something it must not overlap with.
  final bool clash;

  const WeekEvent({
    required this.id,
    required this.day,
    required this.start,
    required this.end,
    required this.title,
    this.details = const [],
    this.colors,
    this.onTap,
    this.clash = false,
  });
}

const _dayGap = 4.0;

/// A week of [events]: a column for each day, hours from top to bottom. A day is
/// never narrower than its words need; where they don't all fit, the days
/// scroll sideways beside the hours, starting with today.
class WeekCalendar extends StatefulWidget {
  final List<WeekEvent> events;

  /// The current time. Marks today and the hour; null shows a week in general.
  final DateTime? now;

  /// What a day is about as a whole, e.g. a holiday.
  final Map<int, String> dayNotes;
  final double hourHeight;

  /// Days to keep even when nothing is on; others with events are added.
  final int minDays;

  const WeekCalendar({
    super.key,
    required this.events,
    this.now,
    this.dayNotes = const {},
    this.hourHeight = 72,
    this.minDays = 5,
  });

  @override
  State<WeekCalendar> createState() => _WeekCalendarState();
}

class _WeekCalendarState extends State<WeekCalendar> {
  static const _minDayWidth = 116.0;

  /// Beside another event at the same time.
  static const _minLaneWidth = 100.0;

  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  List<int> get _days {
    final today = widget.now == null ? -1 : weekIndex(widget.now!);
    return [
      for (var d = 0; d < 7; d++)
        if (d < widget.minDays ||
            (d == today && widget.minDays > 0) ||
            widget.events.any((e) => e.day == d))
          d,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    if (days.isEmpty) return const SizedBox();
    final now = widget.now;
    final events = [
      for (final e in widget.events)
        if (e.end > e.start) e,
    ];
    final from = events.isEmpty
        ? 8 * 60
        : events.map((e) => e.start).reduce(math.min) ~/ 60 * 60;
    final to = events.isEmpty
        ? 16 * 60
        : (events.map((e) => e.end).reduce(math.max) + 59) ~/ 60 * 60;
    final large = MediaQuery.textScalerOf(context).scale(10) / 10;
    final hour = widget.hourHeight * large.clamp(1.0, 1.6);
    double top(int minutes) => (minutes - from) / 60 * hour;

    return LayoutBuilder(builder: (context, c) {
      final gutter = (c.maxWidth < 480 ? 40.0 : 52.0) * math.min(large, 1.3);
      final room = c.maxWidth - gutter;
      final placed = [
        for (final day in days)
          _lanes([
            for (final e in events)
              if (e.day == day) e
          ])
      ];
      final widths = _widths([
        for (final day in placed)
          math.max(_minDayWidth,
                  _minLaneWidth * day.fold(1, (n, p) => math.max(n, p.of))) *
              large.clamp(1.0, 1.3)
      ], room);
      final lefts = [0.0];
      for (final w in widths) {
        lefts.add(lefts.last + w + _dayGap);
      }
      final width = lefts.last - _dayGap;
      final today = now == null ? -1 : days.indexOf(weekIndex(now));
      final scroll = _scroll ??= ScrollController(
          initialScrollOffset: lefts[math.max(0, today)]
              .clamp(0, math.max(0, width - room))
              .toDouble());

      return Row(
        // The hours stand beside the grid, whatever is above it.
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: gutter,
            height: top(to) + Spacing.sm,
            child: _Hours(from: from, to: to, hourHeight: hour),
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior: const _DragWithAnything(),
              child: SingleChildScrollView(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                physics: width <= room + 0.5
                    ? const NeverScrollableScrollPhysics()
                    : const ClampingScrollPhysics(),
                child: SizedBox(
                  width: math.max(width, room),
                  child: _grid(days, placed, widths, lefts, from, to, top),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  /// The days share [room] equally, except for those that need more.
  static List<double> _widths(List<double> needed, double room) {
    final free = room - _dayGap * (needed.length - 1);
    final equal = free / needed.length;
    final wide = needed.where((w) => w > equal);
    final rest = needed.length - wide.length;
    final share =
        rest == 0 ? 0.0 : (free - wide.fold(0.0, (a, b) => a + b)) / rest;
    return [for (final w in needed) w > equal ? w : math.max(w, share)];
  }

  Widget _grid(List<int> days, List<List<_Placed>> placed, List<double> widths,
      List<double> lefts, int from, int to, double Function(int minutes) top) {
    final now = widget.now;
    final today = now == null ? null : weekIndex(now);
    final minute = now == null ? -1 : now.hour * 60 + now.minute;
    final height = top(to);
    final nowIn = days.contains(today) && minute >= from && minute <= to
        ? days.indexOf(today!)
        : null;

    Widget row(Widget Function(int day) cell) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, day) in days.indexed) ...[
              if (i > 0) const SizedBox(width: _dayGap),
              SizedBox(width: widths[i], child: cell(day)),
            ],
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        row((day) => _DayHeader(
              day: day,
              date: now == null
                  ? null
                  : DateTime(
                      now.year, now.month, now.day + day - weekIndex(now)),
              today: day == today,
            )),
        if (days.any(widget.dayNotes.containsKey))
          Padding(
            padding: const EdgeInsets.only(bottom: _dayGap),
            child: row((day) => _DayNote(widget.dayNotes[day])),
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
                  left: lefts[i],
                  top: 0,
                  width: widths[i],
                  height: height,
                  child:
                      _DayColumn(hours: (to - from) ~/ 60, today: day == today),
                ),
              // During an event the dot at its side is enough.
              if (nowIn != null &&
                  !placed[nowIn].any(
                      (p) => p.event.start <= minute && p.event.end >= minute))
                Positioned(
                  left: lefts[nowIn],
                  top: top(minute) - 1,
                  width: widths[nowIn],
                  height: 2,
                  child: ColoredBox(color: context.scheme.onSurface),
                ),
              for (var i = 0; i < days.length; i++)
                for (final p in placed[i])
                  AnimatedPositioned(
                    key: ValueKey(p.event.id),
                    duration: _time(context),
                    curve: Motion.settle,
                    left: lefts[i] + 2 + p.lane * (widths[i] - 4) / p.of,
                    top: top(p.event.start) + 1,
                    width: (widths[i] - 4) / p.of - (p.lane < p.of - 1 ? 2 : 0),
                    height:
                        math.max(top(p.event.end) - top(p.event.start) - 2, 8),
                    child: _Appear(child: _Block(p.event)),
                  ),
              if (nowIn != null)
                Positioned(
                    left: lefts[nowIn] - 4,
                    top: top(minute) - 5,
                    child: StatusDot(context.scheme.onSurface, size: 10)),
            ],
          ),
        ),
      ],
    );
  }

  static Duration _time(BuildContext context) =>
      reduceMotion(context) ? Duration.zero : Motion.spatialTime;

  /// Places a day's events next to each other where they overlap.
  static List<_Placed> _lanes(List<WeekEvent> events) {
    final sorted = [...events]..sort((a, b) => a.start.compareTo(b.start));
    final placed = <_Placed>[];
    for (var i = 0; i < sorted.length;) {
      // A run of events that each overlap an earlier one.
      var end = sorted[i].end;
      var j = i + 1;
      while (j < sorted.length && sorted[j].start < end) {
        end = math.max(end, sorted[j++].end);
      }
      final ends = <int>[];
      final lanes = <int>[];
      for (final e in sorted.sublist(i, j)) {
        var lane = ends.indexWhere((end) => end <= e.start);
        if (lane < 0) {
          lane = ends.length;
          ends.add(0);
        }
        ends[lane] = e.end;
        lanes.add(lane);
      }
      for (var k = i; k < j; k++) {
        placed.add((event: sorted[k], lane: lanes[k - i], of: ends.length));
      }
      i = j;
    }
    return placed;
  }
}

/// An event in one of the lanes that share the width of its day.
typedef _Placed = ({WeekEvent event, int lane, int of});

/// Lets a mouse drag the days too; most have no wheel for going sideways.
class _DragWithAnything extends MaterialScrollBehavior {
  const _DragWithAnything();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();

  @override
  Widget buildScrollbar(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

/// The hours at the side, each beside the line it names.
class _Hours extends StatelessWidget {
  final int from;
  final int to;
  final double hourHeight;
  const _Hours(
      {required this.from, required this.to, required this.hourHeight});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var t = from; t <= to; t += 60)
              Positioned(
                left: 0,
                right: Spacing.sm,
                top: (t - from) / 60 * hourHeight - (t == from ? 0 : 8),
                child: Text(clockLabel(t, short: true),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    softWrap: false,
                    style: context.text.labelSmall
                        ?.copyWith(color: context.scheme.onSurfaceVariant)),
              ),
          ],
        ),
      );
}

class _DayHeader extends StatelessWidget {
  final int day;
  final DateTime? date;
  final bool today;
  const _DayHeader(
      {required this.day, required this.date, required this.today});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final name = _dayNames[day];
    return Semantics(
      header: true,
      label: '$name${date == null ? '' : ' ${date!.day}'}'
          '${today ? ', today' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Spacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(shortDay(name),
                style: context.text.labelMedium?.copyWith(
                    color: today ? scheme.onSurface : scheme.onSurfaceVariant,
                    fontWeight: today ? FontWeight.w700 : null)),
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

/// An event: its title in full, then as many of its details as there is room for
/// in whole lines, and the time last, which its place already tells.
class _Block extends StatelessWidget {
  final WeekEvent event;
  const _Block(this.event);

  @override
  Widget build(BuildContext context) {
    final range = clockRange(event.start, event.end);
    // The hours beside the calendar say whether it is morning.
    final brief = range.replaceAll(RegExp(' [AP]M'), '');
    final colors = event.colors ?? context.palette.tone(StatusTone.neutral);
    final ink = colors.onContainer;
    final title = context.text.labelMedium!
        .copyWith(color: ink, fontWeight: FontWeight.w600, height: 1.2);
    final small = context.text.labelSmall!
        .copyWith(color: ink.withValues(alpha: 0.85), height: 1.25);
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;

    final whole = [event.title, ...event.details, range].join('\n');
    return Semantics(
      button: event.onTap != null,
      label: [
        event.title,
        ...event.details,
        '${_dayNames[event.day]} $range',
        if (event.clash) 'clashes',
      ].join(', '),
      excludeSemantics: true,
      onTap: event.onTap,
      child: Tooltip(
        message: whole,
        waitDuration: const Duration(milliseconds: 500),
        child: Material(
          color: colors.container,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.sm),
            side: event.clash
                ? BorderSide(color: context.scheme.error, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: event.onTap,
            child: LayoutBuilder(builder: (context, c) {
              final short = c.maxHeight < line(title) + 10;
              final pad = EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: short ? 0 : math.min(6, c.maxHeight * 0.08));
              final room = c.maxHeight - pad.vertical;

              final painter = TextPainter(
                  text: TextSpan(text: event.title, style: title),
                  textDirection: TextDirection.ltr,
                  textScaler: scaler)
                ..layout(maxWidth: math.max(0, c.maxWidth - pad.horizontal));
              final wanted = painter.computeLineMetrics().length;
              painter.dispose();

              final lines = wanted.clamp(
                  1, math.max<int>(1, (room / line(title)).floor()));
              final left =
                  ((room - lines * line(title)) / line(small) + 0.05).floor();
              final details =
                  [...event.details, brief].take(math.max<int>(0, left));

              return Padding(
                padding: pad,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: short ? Alignment.centerLeft : Alignment.topLeft,
                    maxHeight: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(event.title,
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                            style: title),
                        for (final d in details)
                          Text(d,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  small.copyWith(fontFeatures: tabularFigures)),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
