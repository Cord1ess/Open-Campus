import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/clock.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/date_tile.dart';
import '../academics/next_class.dart';
import '../academics/routine_schedule.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../courses/course_page.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../schedule/schedule_state.dart';

/// The days of this week, and the classes of the chosen one: today, until the
/// student picks another.
class DayAgenda extends ConsumerStatefulWidget {
  const DayAgenda({super.key});

  @override
  ConsumerState<DayAgenda> createState() => _DayAgendaState();
}

class _DayAgendaState extends ConsumerState<DayAgenda> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    if (ref.watch(homeProvider).dataOrNull == null) return const SizedBox();
    final routine = ref.watch(routineProvider);
    final today = ref.watch(todayProvider);
    final day = _picked ?? weekIndex(today);
    final saturday =
        DateTime(today.year, today.month, today.day - weekIndex(today));

    final date = DateTime(saturday.year, saturday.month, saturday.day + day);
    final note = ref.watch(dayNoteProvider(date));
    final days = ref.watch(classDaysProvider);
    // The weekday whose classes are held on a date, null if none are.
    int? held(DateTime date) => days == null ? weekIndex(date) : days.on(date);
    List<ClassSession> classesOn(DateTime date) => switch (held(date)) {
          null => const [],
          final d => sessionsOn(routine, d)
        };
    final sessions = classesOn(date);
    final off = held(date) == null;
    final online = days?.online(date) ?? false;

    final classes = RowGroup(
      children: [
        if (note != null)
          ListRow(
            leading: DateTile(note),
            title: note.title,
            subtitle: off && sessionsOn(routine, day).isNotEmpty
                ? 'No classes'
                : null,
          )
        else if (off)
          ListRow(
            icon: AppIcons.freeDay,
            title: days!.over(date)
                ? 'No more classes this trimester'
                : 'Classes start on ${weekdayName(days.begin!)}, '
                    '${days.begin!.day} ${monthShort(days.begin!)}',
          ),
        if (sessions.isEmpty && !off)
          const ListRow(icon: AppIcons.freeDay, title: 'No classes this day'),
        for (final s in sessions)
          RowFrame(
            leading: CourseTile(s.courseCode),
            onTap: () => context.push(CoursePage(code: s.courseCode)),
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (clockMinutes(s.start) case final start?)
                  Text(clockLabel(start),
                      style: context.text.titleSmall
                          ?.copyWith(fontFeatures: tabularFigures)),
                if (day == weekIndex(today) &&
                    ref.watch(minuteProvider
                        .select((now) => isOngoing(s, now, days: days))))
                  const StatusBadge('Now', tone: StatusTone.accent)
                else if (clockMinutes(s.end) case final end?)
                  Text('to ${clockLabel(end)}', style: context.text.bodySmall),
              ],
            ),
            child: CourseName(
                code: s.courseCode,
                title: s.title,
                extra: sessionPlace(s, online: online)),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var d = 0; d < 7; d++) ...[
              if (d > 0) const SizedBox(width: groupGap),
              Expanded(
                child: _Day(
                  date:
                      DateTime(saturday.year, saturday.month, saturday.day + d),
                  today: d == weekIndex(today),
                  selected: d == day,
                  busy: classesOn(DateTime(
                          saturday.year, saturday.month, saturday.day + d))
                      .isNotEmpty,
                  corners: groupCorners(col: d, cols: 7),
                  onTap: () => setState(() => _picked = d),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Spacing.sm),
        if (reduceMotion(context))
          classes
        else
          AnimatedSize(
            duration: Motion.spatialFastTime,
            curve: Motion.settle,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: Motion.effectsTime,
              layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [if (current != null) current]),
              child: KeyedSubtree(key: ValueKey(day), child: classes),
            ),
          ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  final DateTime date;
  final bool today;
  final bool selected;
  final bool busy;
  final BorderRadius corners;
  final VoidCallback onTap;
  const _Day({
    required this.date,
    required this.today,
    required this.selected,
    required this.busy,
    required this.corners,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${weekdayName(date)} ${date.day}'
          '${today ? ', today' : ''}${busy ? '' : ', no classes'}',
      excludeSemantics: true,
      onTap: onTap,
      child: GroupItem(
        corners: corners,
        selected: selected,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
          child: Column(
            children: [
              FittedBox(
                child: Text(shortDay(weekdayName(date)),
                    style: context.text.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ),
              FittedBox(
                child: Text('${date.day}',
                    style: context.text.titleMedium?.copyWith(
                        color: today
                            ? context.palette.tone(StatusTone.accent).ink
                            : null,
                        fontFeatures: tabularFigures)),
              ),
              const SizedBox(height: 2),
              StatusDot(busy ? scheme.outline : Colors.transparent, size: 5),
            ],
          ),
        ),
      ),
    );
  }
}
