import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../academics/calendar_model.dart';
import '../academics/class_days.dart';
import '../academics/marks_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../courses/term_courses.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../faculty/faculty_model.dart';
import '../shell/shell_state.dart';
import 'week_math.dart';

enum ScheduleView { week, dates, exams }

/// What the Schedule tab shows; other pages set it before they send you there.
final scheduleViewProvider = StateProvider((ref) {
  ref.watch(sessionEpochProvider);
  return ScheduleView.week;
});

/// The student's classes of a week. Their rooms come from another page of UCAM
/// and are filled in when they arrive.
final routineProvider = Provider.autoDispose<List<ClassSession>>((ref) {
  final routine =
      ref.watch(homeProvider).dataOrNull?.routine ?? const <ClassSession>[];
  if (routine.isEmpty) return routine;
  final times = ref.watch(classTimesProvider).valueOrNull;
  return times == null ? routine : withRooms(routine, times);
});

/// What the student studies, once their course history is there.
final _programmeProvider = Provider.autoDispose<String?>((ref) =>
    ref.watch(courseHistoryProvider.select((h) => h.dataOrNull?.program)));

/// UIU's calendar for the student's programme and the current trimester.
final currentCalendarProvider = Provider.autoDispose<AcademicCalendar?>((ref) =>
    ref.watch(academicCalendarProvider).dataOrNull?.calendarNow(
        current: ref.watch(currentTermProvider),
        programme: ref.watch(_programmeProvider)));

/// The same for any trimester ([termCode]); null when there is none.
final termCalendarProvider = Provider.autoDispose
    .family<AcademicCalendar?, int>((ref, term) => ref
        .watch(academicCalendarProvider)
        .dataOrNull
        ?.calendarOf(term, programme: ref.watch(_programmeProvider)));

/// The calendar that the student's classes follow: of the trimester they are in,
/// as another one's dates would hide them. Null when UIU has none for it.
final classCalendarProvider = Provider.autoDispose<AcademicCalendar?>((ref) {
  final term = ref.watch(currentTermProvider);
  return ref
      .watch(term > 0 ? termCalendarProvider(term) : currentCalendarProvider);
});

/// When classes are held, by [classCalendarProvider].
final classDaysProvider = Provider.autoDispose<ClassDays?>((ref) {
  final calendar = ref.watch(classCalendarProvider);
  return calendar == null ? null : ClassDays(calendar);
});

/// What a day is as a whole ([AcademicCalendar.noteOn]), also after the
/// trimester's own calendar has ended.
final dayNoteProvider = Provider.autoDispose.family<CalendarEvent?, DateTime>(
    (ref, day) =>
        ref.watch(classCalendarProvider)?.noteOn(day) ??
        ref.watch(currentCalendarProvider)?.noteOn(day));

/// Each class in the room listed for its hour, or in the only room of its course.
List<ClassSession> withRooms(
    List<ClassSession> routine, List<CourseTimes> times) {
  final slots = {for (final t in times) courseKey(t.course): t.schedule};
  return [
    for (final s in routine)
      if (slots[courseKey(s.courseCode)] case final own?)
        s.inRoom(own
                .where((slot) =>
                    slot.weekTimes.any((t) => s.weekTime?.overlaps(t) ?? false))
                .map((slot) => slot.room)
                .nonNulls
                .firstOrNull ??
            switch ({for (final slot in own) slot.room}.nonNulls.toList()) {
              [final only] => only,
              _ => null,
            })
      else
        s,
  ];
}

/// Someone whose counselling hours can be compared with the student's week.
class ScheduleTeacher {
  final String name;
  final String? initials;

  /// Known when they were found in the directory; it opens their page.
  final FacultyMember? member;

  /// Known when they came with a course.
  final List<WeeklySlot>? hours;
  const ScheduleTeacher(
      {required this.name, this.initials, this.member, this.hours});

  ScheduleTeacher.member(FacultyMember m)
      : this(name: m.name, initials: m.initials, member: m);

  ScheduleTeacher.ofCourse(CourseTeacher t)
      : this(name: t.name, initials: t.initials, hours: t.counselling);

  /// The same for one person, whichever way they were found.
  String get id => (initials ?? name).trim().toLowerCase();

  /// What fits in a small circle.
  String get short => initials ?? name.split(' ').last;
}

/// The one teacher whose hours are on the student's week. Only for this session:
/// who you want to meet is not written down on the device.
final scheduleTeacherProvider = StateProvider<ScheduleTeacher?>((ref) {
  ref.watch(sessionEpochProvider);
  return null;
});

/// The teachers a student usually needs: their advisor and those of their
/// courses, each with why they are here.
final ownTeachersProvider =
    Provider.autoDispose<List<({FacultyMember teacher, String role})>>((ref) {
  final byInitials = {
    for (final t in ref.watch(facultyProvider).dataOrNull?.teachers ??
        const <FacultyMember>[])
      if (t.initials case final initials?) initials.trim().toLowerCase(): t,
  };
  final advisor = ref.watch(homeProvider).dataOrNull?.advisor?.initial;
  final roles = <FacultyMember, List<String>>{};
  void add(String? initials, String role) {
    final teacher = byInitials[initials?.trim().toLowerCase()];
    if (teacher != null) (roles[teacher] ??= []).add(role);
  }

  add(advisor, 'Your advisor');
  for (final t
      in ref.watch(classTimesProvider).valueOrNull ?? const <CourseTimes>[]) {
    add(t.initials, courseTitle(t.course));
  }
  return [
    for (final MapEntry(key: teacher, value: r) in roles.entries)
      (teacher: teacher, role: r.toSet().join(', ')),
  ];
});

/// Courses the student took off the calendar, by [courseKey].
final hiddenCoursesProvider = StateProvider<Set<String>>((ref) {
  ref.watch(sessionEpochProvider);
  return const {};
});

/// A time at which a teacher has counselling, and whether the student can come.
class MeetingTime {
  final WeekTime time;
  final String? room;

  /// False while the student has a class.
  final bool free;
  const MeetingTime(this.time, {this.room, required this.free});
}

/// A teacher's counselling hours in the order of the week, cut where [classes]
/// get in the way. A few minutes between a class and the end of the hours are no
/// time to meet.
List<MeetingTime> meetingTimes(List<WeeklySlot> hours, List<WeekTime> classes) {
  final seen = <WeekTime>{};
  return [
    for (final slot in hours)
      for (final time in slot.weekTimes)
        if (seen.add(time))
          if (split(time, classes) case (:final free, :final taken)) ...[
            for (final t in free)
              if (t.end - t.start >= 15)
                MeetingTime(t, room: slot.room, free: true),
            for (final t in taken) MeetingTime(t, room: slot.room, free: false),
          ],
  ]..sort((a, b) => a.time.day != b.time.day
      ? a.time.day.compareTo(b.time.day)
      : a.time.start.compareTo(b.time.start));
}

/// The counselling hours of a teacher.
final teacherHoursProvider = Provider.autoDispose
    .family<AsyncValue<List<WeeklySlot>>, ScheduleTeacher>((ref, t) {
  final hours = t.hours;
  if (hours != null) return AsyncData(hours);
  return ref
      .watch(facultyWeekProvider(t.member!.id))
      .whenData((week) => week.counselling);
});

extension MeetATeacher on WidgetRef {
  /// Opens the week with [teacher]'s counselling hours on it.
  void meetTeacher(ScheduleTeacher teacher) {
    read(scheduleTeacherProvider.notifier).state = teacher;
    read(scheduleViewProvider.notifier).state = ScheduleView.week;
    read(shellProvider.notifier).open(ShellTab.schedule);
  }
}
