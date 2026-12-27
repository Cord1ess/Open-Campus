import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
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

/// A class by the name of its course, as far as it is known.
String _titleOf(WidgetRef ref, ClassSession s) =>
    s.title ??
    ref.watch(courseTitlesProvider)[
        normalizeCourseCode(splitCourseLabel(s.courseCode).$1)] ??
    courseTitle(s.courseCode);

/// The student's classes as calendar events: the course, its section, its room.
/// [moved] has the weekdays that follow another one's timetable this week, and
/// whether those classes are online.
List<WeekEvent> classEvents(
    BuildContext context, WidgetRef ref, List<ClassSession> routine,
    {Map<int, ({int like, bool online})> moved = const {}}) {
  return [
    for (final (i, s) in routine.indexed)
      if (s.weekTime case final time?)
        for (var day = 0; day < 7; day++)
          if ((moved[day]?.like ?? day) == time.day)
            WeekEvent(
              id: ('class', i, day),
              day: day,
              start: time.start,
              end: time.end,
              title: _titleOf(ref, s),
              details: [
                if (sessionSection(s) case final section?) section,
                if (moved[day]?.online ?? false)
                  'Online'
                else if (s.room != null)
                  'Room ${s.room}',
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

/// When the picked teacher has counselling; null until that is known. Classes that
/// were taken off the calendar still take place.
List<MeetingTime>? _meetings(WidgetRef ref) {
  final teacher = ref.watch(scheduleTeacherProvider);
  if (teacher == null) return null;
  final hours = ref.watch(teacherHoursProvider(teacher)).valueOrNull;
  return hours == null
      ? null
      : meetingTimes(
          hours,
          [for (final s in ref.watch(routineProvider)) s.weekTime]
              .nonNulls
              .toList());
}

/// The week with the student's classes and, if they picked a teacher, the hours
/// at which the two can meet.
class WeekView extends ConsumerWidget {
  const WeekView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ClassWeek(
        _shownClasses(ref),
        // On a desktop most of the day fits on the screen.
        hourHeight: Breakpoints.isExpanded(context)
            ? ((MediaQuery.sizeOf(context).height - 200) / 11).clamp(72, 80)
            : 72,
        others: meetingEvents(context, _meetings(ref) ?? const []),
      );
}

/// This week with [classes] and the holidays and exams in it. A class without a
/// time that can be read has no place on it and is named below.
class ClassWeek extends ConsumerWidget {
  final List<ClassSession> classes;
  final List<WeekEvent> others;
  final double hourHeight;
  const ClassWeek(this.classes,
      {super.key, this.others = const [], this.hourHeight = 72});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(minuteProvider);
    final days = ref.watch(classDaysProvider);
    DateTime date(int d) =>
        DateTime(now.year, now.month, now.day - weekIndex(now) + d);
    final untimed = {
      for (final s in classes)
        if (s.weekTime == null) _titleOf(ref, s),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeekCalendar(
          now: now,
          dayNotes: {
            for (var d = 0; d < 7; d++)
              if (ref.watch(dayNoteProvider(date(d))) case final note?)
                d: note.title,
          },
          hourHeight: hourHeight,
          events: [
            ...classEvents(context, ref, classes, moved: {
              for (var d = 0; d < 7; d++)
                if (days?.movedTo(date(d)) case final like?)
                  d: (like: like, online: days!.online(date(d))),
            }),
            ...others,
          ],
        ),
        if (untimed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.sm),
            child: Text('Without a fixed time: ${untimed.join(', ')}.',
                style: context.text.bodySmall),
          ),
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
    final meetings = _meetings(ref) ?? const [];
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
          skipLoadingOnRefresh: !hours.hasError,
          loading: () => const [
            RowFrame(child: LoadingState(verticalPadding: Spacing.sm)),
          ],
          error: (_, __) => [
            ListRow(
              icon: AppIcons.offline,
              title: 'Couldn’t load their hours',
              subtitle: 'Tap to try again',
              chevron: false,
              onTap: () =>
                  ref.invalidate(facultyWeekProvider(teacher.member!.id)),
            ),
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
