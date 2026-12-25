import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/marks_model.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../schedule/schedule_state.dart';
import '../schedule/week_math.dart';
import '../schedule/week_view.dart';
import 'faculty_model.dart';
import 'teacher_list.dart';

/// One teacher's week, as a page.
class TeacherPage extends ConsumerWidget {
  final FacultyMember teacher;
  const TeacherPage(this.teacher, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: 'Teacher',
        onRefresh: () async {
          ref.invalidate(facultyWeekProvider(teacher.id));
          try {
            await ref.read(facultyWeekProvider(teacher.id).future);
          } catch (_) {/* the page shows it */}
        },
        body: TeacherWeek(teacher),
      );
}

/// A teacher's counselling hours, classes and office hours on a calendar, and
/// which of the counselling hours the student can come to.
class TeacherWeek extends ConsumerWidget {
  final FacultyMember teacher;
  const TeacherWeek(this.teacher, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = teacher;
    final provider = facultyWeekProvider(t.id);
    final week = ref.watch(provider);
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
            if (week.valueOrNull?.counselling.isNotEmpty ?? false)
              FilledButton.tonalIcon(
                onPressed: () => ref.meetTeacher(ScheduleTeacher.member(t)),
                icon: const Icon(AppIcons.calendar, size: 18),
                label: const Text('Show on my week'),
              ),
          ],
        ),
        if (week.hasError && week.hasValue)
          const InfoNote(
              icon: AppIcons.offline,
              text: 'Couldn’t refresh, so this may be out of date.'),
        week.when(
          skipError: true,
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
              : _Week(week),
        ),
      ],
    );
  }
}

class _Week extends ConsumerWidget {
  final FacultyWeek week;
  const _Week(this.week);

  static List<WeekEvent> _events(
          String kind, List<WeeklySlot> slots, String name, ToneColors colors,
          [Map<String, String> titles = const {}]) =>
      [
        for (final (i, s) in slots.indexed)
          for (final time in s.weekTimes)
            // A class comes as "CSE 4165 (A)".
            if (_class.firstMatch(s.note ?? '') case final course)
              WeekEvent(
                id: (kind, i, time),
                day: time.day,
                start: time.start,
                end: time.end,
                title: course == null
                    ? s.note ?? name
                    : titles[normalizeCourseCode(course[1]!)] ?? course[1]!,
                details: [
                  if (course != null) 'Section ${course[2]}',
                  if (s.room != null) 'Room ${s.room}',
                ],
                colors: colors,
              ),
      ];

  static final _class = RegExp(r'^(.+?)\s*\(([^()]+)\)$');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final hours = meetingTimes(
        week.counselling,
        [for (final s in ref.watch(routineProvider)) s.weekTime]
            .nonNulls
            .toList());
    return Stacked(
      gap: Spacing.lg,
      children: [
        if (hours.isEmpty)
          const InfoNote(
              icon: AppIcons.time, text: 'No counselling hours listed.')
        else
          RowGroup(
            title: 'Counselling hours',
            children: [for (final m in hours) MeetingRow(m)],
          ),
        Section(
          title: 'Their week',
          child: WeekCalendar(
            now: ref.watch(minuteProvider),
            events: [
              ..._events('counselling', week.counselling, 'Counselling',
                  palette.tone(StatusTone.info)),
              ..._events(
                  'class',
                  week.classes,
                  'Class',
                  palette.tone(StatusTone.neutral),
                  ref.watch(courseTitlesProvider)),
              ..._events('office', week.office, 'Office hours',
                  palette.tone(StatusTone.neutral)),
            ],
          ),
        ),
      ],
    );
  }
}
