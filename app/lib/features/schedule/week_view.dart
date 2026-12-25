import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/calendar_model.dart';
import '../academics/next_class.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../courses/course_page.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../faculty/teacher_list.dart';
import '../sections/section_catalog_model.dart';
import 'schedule_state.dart';
import 'teacher_picker.dart';
import 'week_math.dart';

/// The student's classes as calendar events: the course, its section, its room.
List<WeekEvent> classEvents(
    BuildContext context, WidgetRef ref, List<ClassSession> routine) {
  final titles = ref.watch(courseTitlesProvider);
  return [
    for (final (i, s) in routine.indexed)
      if (s.weekTime case final time?)
        WeekEvent(
          id: ('class', i),
          day: time.day,
          start: time.start,
          end: time.end,
          title: s.title ??
              titles[normalizeCourseCode(splitCourseLabel(s.courseCode).$1)] ??
              courseTitle(s.courseCode),
          details: [
            if (sessionSection(s) case final section?) section,
            if (s.room != null) 'Room ${s.room}',
          ],
          colors: ref.courseColors(context, s.courseCode),
          onTap: () => context.push(CoursePage(code: s.courseCode)),
        ),
  ];
}

/// The hours of a teacher at which the student can come. The others only count
/// in lists: on the calendar the student's class is there.
List<WeekEvent> meetingEvents(BuildContext context, List<MeetingTime> times) =>
    [
      for (final m in times)
        if (m.free)
          WeekEvent(
            id: ('meet', m.time),
            day: m.time.day,
            start: m.time.start,
            end: m.time.end,
            title: 'Counselling',
            details: [if (m.room != null) 'Room ${m.room}'],
            colors: context.palette.tone(StatusTone.info),
          ),
    ];

/// The classes the student keeps on the calendar.
List<ClassSession> _shownClasses(WidgetRef ref) {
  final hidden = ref.watch(hiddenCoursesProvider);
  return [
    for (final s in ref.watch(routineProvider))
      if (!hidden.contains(courseKey(s.courseCode))) s
  ];
}

/// When the picked teacher has counselling; null until that is known.
List<MeetingTime>? _meetings(WidgetRef ref, List<ClassSession> classes) {
  final teacher = ref.watch(scheduleTeacherProvider);
  if (teacher == null) return null;
  final hours = ref.watch(teacherHoursProvider(teacher)).valueOrNull;
  return hours == null
      ? null
      : meetingTimes(
          hours, [for (final s in classes) s.weekTime].nonNulls.toList());
}

/// The week with the student's classes and, if they picked a teacher, the hours
/// at which the two can meet.
class WeekView extends ConsumerWidget {
  const WeekView({super.key});

  /// What a whole day is about, from the academic calendar.
  static Map<int, String> _notes(WidgetRef ref, DateTime today) {
    final events =
        ref.watch(academicCalendarProvider).dataOrNull?.defaultCalendar?.events;
    if (events == null) return const {};
    final saturday =
        DateTime(today.year, today.month, today.day - weekIndex(today));
    final notes = <int, String>{};
    for (final e in events) {
      if (e.type != CalendarEventType.holiday &&
          e.type != CalendarEventType.exam) {
        continue;
      }
      for (var d = 0; d < 7; d++) {
        final date = DateTime(saturday.year, saturday.month, saturday.day + d);
        if (daysBetween(e.date, date) >= 0 &&
            daysBetween(date, e.endDate ?? e.date) >= 0) {
          notes.putIfAbsent(d, () => e.title);
        }
      }
    }
    return notes;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classes = _shownClasses(ref);
    final now = ref.watch(minuteProvider);
    return WeekCalendar(
      now: now,
      dayNotes: _notes(ref, now),
      // On a desktop most of the day fits on the screen.
      hourHeight: Breakpoints.isExpanded(context)
          ? ((MediaQuery.sizeOf(context).height - 200) / 11).clamp(72, 80)
          : 72,
      events: [
        ...classEvents(context, ref, classes),
        ...meetingEvents(context, _meetings(ref, classes) ?? const []),
      ],
    );
  }
}

/// Compares the week with one teacher's counselling hours: who, and when.
class MeetTeacher extends ConsumerWidget {
  const MeetTeacher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teacher = ref.watch(scheduleTeacherProvider);
    if (teacher == null) {
      return RowGroup(children: [
        ListRow(
          icon: AppIcons.faculty,
          title: 'Meet a teacher',
          subtitle: 'See when their counselling fits your week',
          onTap: () => pickTeacher(context),
        ),
      ]);
    }
    final hours = ref.watch(teacherHoursProvider(teacher));
    final meetings = _meetings(ref, _shownClasses(ref)) ?? const [];
    return RowGroup(
      children: [
        ListRow(
          leading: TeacherTile(teacher.short, size: 40),
          title: teacher.name,
          subtitle: 'Tap to choose someone else',
          chevron: false,
          onTap: () => pickTeacher(context),
          trailing: IconButton(
            icon: const Icon(AppIcons.clear, size: 20),
            tooltip: 'Take ${teacher.name} off the calendar',
            onPressed: () =>
                ref.read(scheduleTeacherProvider.notifier).state = null,
          ),
        ),
        ...hours.when(
          loading: () => const [
            RowFrame(child: LoadingState(verticalPadding: Spacing.sm)),
          ],
          error: (_, __) => [
            const ListRow(
                icon: AppIcons.offline, title: 'Couldn’t load their hours'),
          ],
          data: (_) => [
            if (meetings.isEmpty)
              const ListRow(
                icon: AppIcons.time,
                title: 'No counselling hours listed',
                subtitle: 'Email them for a time.',
              ),
            for (final m in meetings) MeetingRow(m),
          ],
        ),
      ],
    );
  }
}

/// One counselling hour, and whether the student can come.
class MeetingRow extends StatelessWidget {
  final MeetingTime meeting;
  const MeetingRow(this.meeting, {super.key});

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    return ListRow(
      title: kWeekDays[m.time.day],
      subtitle: [
        clockRange(m.time.start, m.time.end),
        if (m.room != null) 'Room ${m.room}',
      ].join(' · '),
      trailing: m.free
          ? const StatusBadge('You’re free', tone: StatusTone.info)
          : const StatusBadge('In class'),
    );
  }
}

/// Which of the student's courses are on the calendar.
class ShownCourses extends ConsumerWidget {
  const ShownCourses({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hiddenCoursesProvider);
    final courses = <String, ClassSession>{};
    for (final s in ref.watch(routineProvider)) {
      courses.putIfAbsent(courseKey(s.courseCode), () => s);
    }
    if (courses.isEmpty) return const SizedBox();
    void show(Set<String> without) =>
        ref.read(hiddenCoursesProvider.notifier).state = without;
    return RowGroup(
      title: 'On the calendar',
      trailing: hidden.isEmpty
          ? null
          : TextButton(
              onPressed: () => show(const {}), child: const Text('Show all')),
      children: [
        for (final MapEntry(:key, value: s) in courses.entries)
          MergeSemantics(
            child: Semantics(
              checked: !hidden.contains(key),
              child: RowFrame(
                onTap: () => show(hidden.contains(key)
                    ? {...hidden}.difference({key})
                    : {...hidden, key}),
                trailing: CheckMark(
                  on: !hidden.contains(key),
                  colors: ref.courseColors(context, s.courseCode),
                ),
                child: CourseName(
                    code: s.courseCode,
                    title: s.title,
                    extra: sessionSection(s)),
              ),
            ),
          ),
      ],
    );
  }
}
