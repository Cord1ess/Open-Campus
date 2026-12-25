import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import 'image_export.dart';
import 'schedule_calendar.dart';
import 'section_catalog_model.dart';
import 'simulator_engine.dart';

/// Full-screen detail for one built schedule: status, the weekly calendar grid
/// with a course legend, the per-class list, and any trade-offs. Exportable as
/// an image.
class ScheduleDetailPage extends StatefulWidget {
  final ScheduleCandidate candidate;
  final int rank;
  final String? trimester;

  const ScheduleDetailPage({
    super.key,
    required this.candidate,
    required this.rank,
    this.trimester,
  });

  @override
  State<ScheduleDetailPage> createState() => _ScheduleDetailPageState();
}

class _ScheduleDetailPageState extends State<ScheduleDetailPage> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    final ok = await _exportImage();
    if (!mounted) return;
    setState(() => _exporting = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Calendar image saved.'
          : 'Couldn’t export. Try a screenshot instead.'),
    ));
  }

  /// Draws the card once more, outside the screen and wide enough for every
  /// day: on a phone the one on the page shows only part of the week.
  Future<bool> _exportImage() async {
    final key = GlobalKey();
    final width = math.max(
        math.min(Breakpoints.width(context), Breakpoints.contentMaxWidth),
        ScheduleCalendarView.fullWidth(widget.candidate) + Spacing.md * 2);
    final theme = Theme.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -width - 100,
        top: 0,
        width: width,
        child: ExcludeSemantics(
          child: Theme(
            data: theme,
            child: RepaintBoundary(key: key, child: _card()),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = key.currentContext?.findRenderObject();
      return boundary is RenderRepaintBoundary &&
          await exportBoundaryPng(boundary,
              filename: 'open-campus-schedule-${widget.rank}-'
                  '${widget.trimester ?? "cal"}.png');
    } finally {
      entry
        ..remove()
        ..dispose();
    }
  }

  Widget _card() =>
      _CalendarCard(candidate: widget.candidate, trimester: widget.trimester);

  @override
  Widget build(BuildContext context) {
    final c = widget.candidate;

    return PageScaffold(
      title: 'Schedule ${widget.rank}',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _exporting ? null : _export,
        icon: _exporting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(AppIcons.export),
        label: const Text('Export'),
      ),
      body: Stacked(
        gap: Spacing.lg,
        children: [
          Reveal(child: _StatusHeader(c)),
          Reveal(index: 1, child: _card()),
          const SizedBox(height: Spacing.sm),
          Reveal(index: 2, child: _ClassList(c)),
          if (c.sacrifices.isNotEmpty)
            InfoNote(
              title: 'Trade-offs',
              tone: StatusTone.warning,
              icon: AppIcons.warning,
              text: c.sacrifices.join('\n'),
            ),
        ],
      ),
    );
  }
}

StatusTone scheduleTone(ScheduleCandidate c) => c.isPerfect
    ? StatusTone.accent
    : (c.conflictFree ? StatusTone.success : StatusTone.danger);

String scheduleLabel(ScheduleCandidate c) => c.isPerfect
    ? 'Perfect match'
    : (c.conflictFree ? 'Conflict-free' : 'Has a time clash');

class _StatusHeader extends StatelessWidget {
  final ScheduleCandidate c;
  const _StatusHeader(this.c);

  @override
  Widget build(BuildContext context) {
    final days = c.daysOnCampus.length;
    return Row(
      children: [
        StatusBadge(scheduleLabel(c), tone: scheduleTone(c)),
        const Spacer(),
        Text(
          days == 0 ? '—' : '$days day${days == 1 ? "" : "s"} / week',
          style: context.text.labelMedium
              ?.copyWith(color: context.scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// The weekly calendar with its course legend: what gets exported as an image.
class _CalendarCard extends StatelessWidget {
  final ScheduleCandidate candidate;
  final String? trimester;
  const _CalendarCard({required this.candidate, required this.trimester});

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 460),
            child: ScheduleCalendarView(candidate: candidate),
          ),
          const SizedBox(height: Spacing.md),
          _Legend(candidate),
          const SizedBox(height: Spacing.xs),
          Text('Open Campus · ${trimester ?? "schedule"}',
              style: context.text.labelSmall
                  ?.copyWith(color: context.scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final ScheduleCandidate candidate;
  const _Legend(this.candidate);

  @override
  Widget build(BuildContext context) {
    final names = {
      for (final p in candidate.picks.reversed)
        p.formalCode: p.courseName ?? p.formalCode,
    };
    return Wrap(
      spacing: Spacing.lg,
      runSpacing: Spacing.xs,
      children: [
        for (final MapEntry(key: code, value: color)
            in courseColors(context, candidate).entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusDot(color, size: 10),
              const SizedBox(width: Spacing.xs + Spacing.xxs),
              Flexible(
                child: Text(names[code]!,
                    style: context.text.labelMedium
                        ?.copyWith(color: context.scheme.onSurface)),
              ),
            ],
          ),
      ],
    );
  }
}

class _ClassList extends StatelessWidget {
  final ScheduleCandidate c;
  const _ClassList(this.c);

  @override
  Widget build(BuildContext context) {
    return RowGroup(
      title: 'Your classes',
      children: [for (final p in c.picks) _ClassRow(p)],
    );
  }
}

class _ClassRow extends StatelessWidget {
  final PickedSection pick;
  const _ClassRow(this.pick);

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final p = context.palette;
    final s = pick.section;
    final scheduled = s.section != null && s.schedule.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg, vertical: Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CourseName(
                      code: pick.formalCode,
                      title: pick.courseName,
                      extra: scheduled
                          ? (s.facultyName ?? s.facultyCode ?? 'Faculty TBA')
                          : null,
                    ),
                  ],
                ),
              ),
              if (s.section != null) ...[
                const SizedBox(width: Spacing.md),
                StatusBadge('Sec ${s.section}', tone: StatusTone.accent),
              ],
            ],
          ),
          const SizedBox(height: Spacing.xs),
          if (!scheduled)
            Text('No fitting section / no fixed time',
                style: context.text.bodySmall?.copyWith(color: p.dangerInk))
          else
            for (final slot in s.schedule)
              Text(
                '${shortDay(slot.day)} · ${to12h(slot.start)} – ${to12h(slot.end)}'
                '${s.room != null ? " · Room ${s.room}" : ""}',
                style: context.text.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
        ],
      ),
    );
  }
}
