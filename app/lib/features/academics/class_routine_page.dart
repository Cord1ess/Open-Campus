import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../dashboard/resource_view.dart';
import 'ics_export.dart';
import 'next_class.dart';
import 'routine_schedule.dart';

/// UIU weeks start on Saturday.
const _dayOrder = [
  'Saturday',
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
];

/// Weekly class routine, grouped by day, with a live "next class" countdown and
/// an .ics export. Routine data is part of /student/home.
class ClassRoutinePage extends ConsumerWidget {
  const ClassRoutinePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      title: 'Class Routine',
      onRefresh: () => ref.refreshAll([homeProvider]),
      body: ResourceView(
        provider: homeProvider,
        loadingLabel: 'Loading your routine…',
        errorTitle: 'Couldn’t load your routine',
        builder: (d) => _Content(d.routine),
      ),
    );
  }
}

class _Content extends ConsumerWidget {
  final List<ClassSession> routine;
  const _Content(this.routine);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (routine.isEmpty) {
      return const EmptyState(
          icon: AppIcons.routine,
          title: 'No routine',
          message: 'No class schedule is published yet.');
    }
    final today = weekdayName(ref.watch(todayProvider));
    final days = [
      for (final day in _dayOrder)
        if (sessionsOn(routine, day) case final sessions
            when sessions.isNotEmpty)
          _DayGroup(day: day, sessions: sessions, isToday: day == today),
    ];

    return Stacked(
      children: [
        Reveal(index: 0, child: _NextClassPanel(routine)),
        Reveal(
          index: 1,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _ExportButton(routine),
          ),
        ),
        ResponsiveGrid(
          maxColumns: 2,
          stretch: false,
          spacing: Spacing.xl,
          runSpacing: Spacing.xl,
          children: [
            for (final (i, group) in days.indexed)
              Reveal(index: i + 2, child: group),
          ],
        ),
      ],
    );
  }
}

/// The focal block: the next class, or the one in progress.
class _NextClassPanel extends StatelessWidget {
  final List<ClassSession> routine;
  const _NextClassPanel(this.routine);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      hue: Hue.lavender,
      radius: Radii.xl,
      padding: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 180),
        child: Stack(
          children: [
            Positioned(
              right: -24,
              top: -20,
              child: SpinningShape(size: 120, color: p.container(Hue.peach)),
            ),
            Positioned(
              right: 56,
              bottom: -14,
              child: SpinningShape(
                size: 52,
                color: p.container(Hue.sky),
                kind: ExpressiveShapeKind.clover,
                period: const Duration(seconds: 20),
                reverse: true,
                bob: 3,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.xl, Spacing.xl, 96, Spacing.xl),
              child: NextClassInfo(
                routine: routine,
                emptyKicker: 'Class routine',
                emptyTitle: 'No upcoming classes',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Export-the-routine action.
class _ExportButton extends StatefulWidget {
  final List<ClassSession> routine;
  const _ExportButton(this.routine);

  @override
  State<_ExportButton> createState() => _ExportButtonState();
}

class _ExportButtonState extends State<_ExportButton> {
  bool _busy = false;

  Future<void> _export() async {
    setState(() => _busy = true);
    final ics = routineIcs(widget.routine, calendarName: 'UIU Class Routine');
    final ok = await exportRawIcs(ics, calendarName: 'class-routine');
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Routine exported — open the .ics to add your weekly classes.'
          : 'Couldn’t export here. Try again on the mobile app.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _busy ? null : _export,
      icon: _busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(AppIcons.download, size: 18),
      label: Text(_busy ? 'Exporting…' : 'Export routine (.ics)'),
    );
  }
}

class _DayGroup extends StatelessWidget {
  final String day;
  final List<ClassSession> sessions;
  final bool isToday;
  const _DayGroup({
    required this.day,
    required this.sessions,
    required this.isToday,
  });

  @override
  Widget build(BuildContext context) {
    return RowGroup(
      title: day,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${sessions.length} class${sessions.length == 1 ? '' : 'es'}'),
          if (isToday) ...[
            const SizedBox(width: Spacing.sm),
            const StatusBadge('Today', tone: StatusTone.accent),
          ],
        ],
      ),
      children: [for (final s in sessions) _SessionRow(s)],
    );
  }
}

/// One class session row: course title (code and section below) with the time
/// on the right; a live "Now" marker while the class is in progress.
class _SessionRow extends ConsumerWidget {
  final ClassSession s;
  const _SessionRow(this.s);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final time = sessionTime(s);
    final ongoing =
        ref.watch(minuteProvider.select((now) => isOngoing(s, now)));
    // Not a RowFrame: the time may wrap when text is large.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg + 4, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: CourseName(
                code: s.courseCode,
                extra: sessionSection(s),
                titleStyle: context.text.bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: Spacing.md),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ongoing)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LiveDot(color: p.successInk, size: 6),
                        Text('Now',
                            style: context.text.labelMedium?.copyWith(
                                color: p.successInk,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  if (time != null)
                    Text(time,
                        textAlign: TextAlign.right,
                        style: context.text.labelLarge?.copyWith(
                            color: context.scheme.onSurfaceVariant,
                            fontFeatures: tabularFigures)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
