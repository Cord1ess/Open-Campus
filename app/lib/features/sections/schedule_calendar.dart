import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'section_catalog_model.dart';
import 'simulator_engine.dart';

/// One colour per course of a schedule, by code, in the order the courses were
/// picked. The calendar and its legend both use it.
Map<String, Color> courseColors(
    BuildContext context, ScheduleCandidate candidate) {
  final series = context.palette.series;
  final colors = <String, Color>{};
  for (final pick in candidate.picks) {
    colors.putIfAbsent(
        pick.formalCode, () => series[colors.length % series.length]);
  }
  return colors;
}

/// Weekly calendar grid of one built schedule: days are columns, time runs
/// down, each class is a block positioned/sized by its real start/end time.
///
/// Block top = (start - dayStart) and height = duration on one minutes-per-
/// pixel scale, so overlaps and gaps are truthful. As tall as the day is long;
/// scrolls sideways when the columns don't fit.
class ScheduleCalendarView extends StatelessWidget {
  final ScheduleCandidate candidate;
  const ScheduleCalendarView({super.key, required this.candidate});

  static const _minPerPx = 1.6; // vertical scale: minutes per logical pixel
  static const _hourLabelW = 44.0; // left gutter for hour labels
  static const _headerH = 34.0; // day-name header height
  static const _pad = 6.0;
  static const _minColumnW = 96.0;

  /// The narrowest width that shows every day of [candidate] at once.
  static double fullWidth(ScheduleCandidate candidate) =>
      _hourLabelW + _minColumnW * _daysOf(_meetingsOf(candidate)).length;

  static List<_Meeting> _meetingsOf(ScheduleCandidate candidate) => [
        for (final pick in candidate.picks)
          for (final slot in pick.section.schedule)
            if ((slot.startMin, slot.endMin) case (final start?, final end?))
              _Meeting(pick, slot.day, start, end),
      ];

  static List<String> _daysOf(List<_Meeting> meetings) =>
      {for (final m in meetings) m.day}.toList()
        ..sort((a, b) => weekdayRank(a).compareTo(weekdayRank(b)));

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final meetings = _meetingsOf(candidate);
    final days = _daysOf(meetings);

    if (days.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Text('This schedule has no timed classes to plot.',
              style: context.text.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ),
      );
    }

    // Whole hours around the first and last class.
    final from = meetings.map((m) => m.startMin).reduce(math.min) ~/ 60 * 60;
    final to = (meetings.map((m) => m.endMin).reduce(math.max) + 59) ~/ 60 * 60;
    final colors = courseColors(context, candidate);

    return LayoutBuilder(builder: (context, constraints) {
      final colW = ((constraints.maxWidth - _hourLabelW) / days.length)
          .clamp(_minColumnW, 240.0);
      final gridW = _hourLabelW + colW * days.length;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: gridW,
          height: _headerH + (to - from) / _minPerPx + _pad * 2,
          child: Stack(
            children: [
              for (var t = from; t <= to; t += 60)
                Positioned(
                  left: 0,
                  top: _y(t, from),
                  width: gridW,
                  child: _HourLine(t),
                ),
              for (final (d, day) in days.indexed) ...[
                Positioned(
                  left: _hourLabelW + d * colW,
                  top: 0,
                  width: colW,
                  height: _headerH,
                  child: Center(
                    child: Text(shortDay(day),
                        style: context.text.titleSmall
                            ?.copyWith(color: scheme.onSurface)),
                  ),
                ),
                for (final placed in _layoutLanes(
                    [for (final m in meetings) if (m.day == day) m]))
                  _block(placed,
                      left: _hourLabelW + d * colW + 2,
                      width: colW - 4,
                      from: from,
                      color: colors[placed.meeting.pick.formalCode]!),
              ],
            ],
          ),
        ),
      );
    });
  }

  static double _y(int minutes, int from) =>
      _headerH + _pad + (minutes - from) / _minPerPx;

  Widget _block(
    _PlacedMeeting placed, {
    required double left,
    required double width,
    required int from,
    required Color color,
  }) {
    final m = placed.meeting;
    final laneW = width / placed.laneCount;
    final height = (m.endMin - m.startMin) / _minPerPx;
    return Positioned(
      left: left + placed.lane * laneW,
      top: _y(m.startMin, from),
      width: laneW - (placed.laneCount > 1 ? 2 : 0),
      height: math.max(height - 2, 14),
      child: _ClassBlock(m, color: color),
    );
  }

  /// Give each of a day's [meetings] a lane so overlapping classes render
  /// side-by-side (the clash case). Non-overlapping classes get lane 0 of 1.
  static List<_PlacedMeeting> _layoutLanes(List<_Meeting> meetings) {
    final sorted = [...meetings]
      ..sort((a, b) => a.startMin.compareTo(b.startMin));
    final placed = <_PlacedMeeting>[];
    var i = 0;
    while (i < sorted.length) {
      // A cluster: classes that overlap at least one other in the run.
      var clusterEnd = sorted[i].endMin;
      var j = i + 1;
      while (j < sorted.length && sorted[j].startMin < clusterEnd) {
        clusterEnd = math.max(clusterEnd, sorted[j].endMin);
        j++;
      }
      final cluster = sorted.sublist(i, j);
      final laneEnds = <int>[];
      final lanes = [
        for (final m in cluster)
          () {
            var lane = laneEnds.indexWhere((end) => m.startMin >= end);
            if (lane < 0) {
              lane = laneEnds.length;
              laneEnds.add(0);
            }
            laneEnds[lane] = m.endMin;
            return lane;
          }(),
      ];
      for (final (k, m) in cluster.indexed) {
        placed.add(_PlacedMeeting(m, lanes[k], laneEnds.length));
      }
      i = j;
    }
    return placed;
  }
}

class _HourLine extends StatelessWidget {
  final int minutes;
  const _HourLine(this.minutes);

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Row(
      children: [
        SizedBox(
          width: ScheduleCalendarView._hourLabelW,
          child: Text(
            _clock(minutes).replaceAll(':00', ''),
            textAlign: TextAlign.right,
            style: context.text.labelSmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(width: Spacing.xs),
        Expanded(child: Container(height: 1, color: scheme.outlineVariant)),
      ],
    );
  }
}

/// A class on the calendar. It shows what fits: the time always has priority
/// over the section and a second line of the name.
class _ClassBlock extends StatelessWidget {
  final _Meeting m;
  final Color color;
  const _ClassBlock(this.m, {required this.color});

  @override
  Widget build(BuildContext context) {
    const lineHeight = 1.1;
    final style = (context.text.labelSmall ?? const TextStyle())
        .copyWith(color: onColor(color), height: lineHeight);
    final lineH = (MediaQuery.textScalerOf(context)
                .scale(style.fontSize ?? 11) *
            lineHeight)
        .ceilToDouble();
    final section = m.pick.section.section;

    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs + Spacing.xxs, vertical: Spacing.xs),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(Radii.xs),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final lines = c.maxHeight ~/ lineH;
        final showTime = lines >= 2;
        final showSection = section != null && lines >= 3;
        final nameLines =
            lines - (showTime ? 1 : 0) - (showSection ? 1 : 0) >= 2 ? 2 : 1;
        return ClipRect(
          child: OverflowBox(
            // A very short class may not even fit its name.
            alignment: Alignment.topLeft,
            maxHeight: math.max(c.maxHeight, lineH + 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.pick.courseName ?? m.pick.formalCode,
                  maxLines: nameLines,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(fontWeight: FontWeight.w600),
                ),
                if (showSection)
                  Text('Sec $section', maxLines: 1, style: style),
                if (showTime) ...[
                  const Spacer(),
                  Text(
                    '${_clock(m.startMin)}–${_clock(m.endMin)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(fontFeatures: tabularFigures),
                  ),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// "8:30 AM" for minutes since midnight.
String _clock(int minutes) => to12h('${minutes ~/ 60}:${minutes % 60}');

class _PlacedMeeting {
  final _Meeting meeting;
  final int lane;
  final int laneCount;
  const _PlacedMeeting(this.meeting, this.lane, this.laneCount);
}

/// One weekly class time of a picked section.
class _Meeting {
  final PickedSection pick;
  final String day;
  final int startMin;
  final int endMin;
  const _Meeting(this.pick, this.day, this.startMin, this.endMin);
}
