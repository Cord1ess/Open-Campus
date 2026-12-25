import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/marks_model.dart';
import '../dashboard/dashboard_controller.dart';
import '../schedule/schedule_state.dart';
import '../schedule/week_math.dart';
import '../schedule/week_view.dart';
import '../sections/section_catalog_model.dart';
import 'faculty_model.dart';
import 'teacher_list.dart';

/// One teacher's week, as a page.
class TeacherPage extends ConsumerWidget {
  final FacultyMember teacher;
  const TeacherPage(this.teacher, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: 'Teacher',
        onRefresh: () => ref.refresh(facultyWeekProvider(teacher.id).future),
        body: TeacherWeek(teacher),
      );
}

enum _Layer { counselling, classes, office, mine }

/// A teacher's counselling hours, classes and office hours on a calendar, with
/// the student's own classes on request.
class TeacherWeek extends ConsumerStatefulWidget {
  final FacultyMember teacher;
  const TeacherWeek(this.teacher, {super.key});

  @override
  ConsumerState<TeacherWeek> createState() => _TeacherWeekState();
}

class _TeacherWeekState extends ConsumerState<TeacherWeek> {
  final _shown = {_Layer.counselling, _Layer.classes, _Layer.office};
  int? _day;

  @override
  Widget build(BuildContext context) {
    final t = widget.teacher;
    final provider = facultyWeekProvider(t.id);
    final entry = ScheduleTeacher.member(t);
    final placed = ref
        .watch(scheduleTeachersProvider)
        .any((other) => other.id == entry.id);

    return Stacked(
      gap: Spacing.lg,
      children: [
        Wrap(
          spacing: Spacing.lg,
          runSpacing: Spacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TeacherTile(t.initials ?? t.name[0], size: 52),
                const SizedBox(width: Spacing.lg),
                Flexible(child: Text(t.name, style: context.text.titleLarge)),
              ],
            ),
            FilledButton.tonalIcon(
              onPressed: () =>
                  ref.read(scheduleTeachersProvider.notifier).toggle(entry),
              icon: Icon(placed ? AppIcons.check : AppIcons.add, size: 18),
              label: Text(placed ? 'In my schedule' : 'Add to my schedule'),
            ),
          ],
        ),
        ref.watch(provider).when(
              loading: () => const LoadingState(label: 'Loading their week…'),
              error: (e, _) => ErrorState(
                title: 'Couldn’t load this schedule',
                message: '$e',
                onRetry: () => ref.invalidate(provider),
              ),
              data: (week) => week.isEmpty
                  ? const EmptyState(
                      icon: AppIcons.faculty,
                      tone: StatusTone.neutral,
                      title: 'Nothing scheduled',
                      message: 'UCAM lists no classes or counselling hours '
                          'for this teacher.',
                    )
                  : _week(entry, week),
            ),
      ],
    );
  }

  Widget _week(ScheduleTeacher entry, FacultyWeek week) {
    final palette = context.palette;
    final routine = ref.watch(homeProvider).dataOrNull?.routine ?? const [];
    final mine = [for (final s in routine) s.weekTime].nonNulls.toList();
    final hours = meetingTimes(entry, week.counselling, mine);
    final overlay = _shown.contains(_Layer.mine);

    List<WeekEvent> slots(_Layer layer, List<WeeklySlot> slots, String name,
            ToneColors colors) =>
        [
          if (_shown.contains(layer))
            for (final (i, s) in slots.indexed)
              for (final time in s.weekTimes)
                WeekEvent(
                  id: (layer, i, time),
                  day: time.day,
                  start: time.start,
                  end: time.end,
                  title: s.note ?? name,
                  subtitle: s.room == null ? null : 'Room ${s.room}',
                  colors: colors,
                ),
        ];

    return Stacked(
      gap: Spacing.lg,
      children: [
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            _chip(_Layer.counselling, 'Counselling'),
            if (week.classes.isNotEmpty) _chip(_Layer.classes, 'Classes'),
            if (week.office.isNotEmpty) _chip(_Layer.office, 'Office hours'),
            if (mine.isNotEmpty) _chip(_Layer.mine, 'My classes'),
          ],
        ),
        WeekCalendar(
          now: ref.watch(minuteProvider),
          focusDay: _day,
          onDayTap: (d) => setState(() => _day = d == _day ? null : d),
          events: [
            if (overlay) ...classEvents(context, ref, routine),
            if (_shown.contains(_Layer.counselling))
              if (overlay)
                ...meetingEvents(context, hours)
              else
                ...slots(_Layer.counselling, week.counselling, 'Counselling',
                    palette.tone(StatusTone.info)),
            ...slots(_Layer.classes, week.classes, 'Class',
                palette.tone(StatusTone.neutral)),
            ...slots(_Layer.office, week.office, 'Office',
                palette.tone(StatusTone.neutral)),
          ],
        ),
        if (hours.isEmpty)
          const InfoNote(
              icon: AppIcons.time, text: 'No counselling hours listed.')
        else
          RowGroup(
            title: 'Counselling hours',
            children: [
              for (final m in hours)
                ListRow(
                  title: '${kWeekDays[m.time.day]}, '
                      '${clockRange(m.time.start, m.time.end)}',
                  subtitle: m.room == null ? null : 'Room ${m.room}',
                  trailing: mine.isEmpty
                      ? null
                      : m.free
                          ? const StatusBadge('You’re free',
                              tone: StatusTone.info)
                          : const StatusBadge('You have a class'),
                ),
            ],
          ),
      ],
    );
  }

  Widget _chip(_Layer layer, String label) => FilterChip(
        label: Text(label),
        selected: _shown.contains(layer),
        onSelected: (on) =>
            setState(() => on ? _shown.add(layer) : _shown.remove(layer)),
      );
}
