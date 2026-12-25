import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../academics/marks_model.dart';
import '../dashboard/dashboard_controller.dart';
import '../faculty/faculty_model.dart';
import 'week_math.dart';

enum ScheduleView { week, dates, exams }

/// What the Schedule tab shows; other pages set it before they send you there.
final scheduleViewProvider = StateProvider((ref) {
  ref.watch(sessionEpochProvider);
  return ScheduleView.week;
});

/// Someone whose counselling hours are on the calendar.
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

  /// What fits in a calendar block.
  String get short => initials ?? name.split(' ').last;
}

/// The teachers on the calendar. Only for this session: who you want to meet is
/// not written down on the device.
final scheduleTeachersProvider =
    StateNotifierProvider<ScheduleTeachers, List<ScheduleTeacher>>((ref) {
  ref.watch(sessionEpochProvider);
  return ScheduleTeachers();
});

class ScheduleTeachers extends StateNotifier<List<ScheduleTeacher>> {
  ScheduleTeachers() : super(const []);

  void add(Iterable<ScheduleTeacher> teachers) {
    final known = {for (final t in state) t.id};
    state = [
      ...state,
      for (final t in teachers)
        if (known.add(t.id)) t,
    ];
  }

  void remove(String id) => state = [
        for (final t in state)
          if (t.id != id) t
      ];

  void toggle(ScheduleTeacher t) =>
      state.any((other) => other.id == t.id) ? remove(t.id) : add([t]);
}

/// Courses the student took off the calendar, by [courseKey].
final hiddenCoursesProvider = StateProvider<Set<String>>((ref) {
  ref.watch(sessionEpochProvider);
  return const {};
});

/// A time at which a teacher has counselling, and whether the student can come.
class MeetingTime {
  final ScheduleTeacher teacher;
  final WeekTime time;
  final String? room;

  /// False while the student has a class.
  final bool free;
  const MeetingTime(this.teacher, this.time, {this.room, required this.free});
}

/// A teacher's counselling hours, cut where [classes] get in the way. A few
/// minutes between a class and the end of the hours are no time to meet.
List<MeetingTime> meetingTimes(
    ScheduleTeacher teacher, List<WeeklySlot> hours, List<WeekTime> classes) {
  final seen = <WeekTime>{};
  return [
    for (final slot in hours)
      for (final time in slot.weekTimes)
        if (seen.add(time))
          if (split(time, classes) case (:final free, :final taken)) ...[
            for (final t in free)
              if (t.end - t.start >= 15)
                MeetingTime(teacher, t, room: slot.room, free: true),
            for (final t in taken)
              MeetingTime(teacher, t, room: slot.room, free: false),
          ],
  ];
}

/// The hours of a teacher on the calendar.
final teacherHoursProvider =
    Provider.family<AsyncValue<List<WeeklySlot>>, ScheduleTeacher>((ref, t) {
  final hours = t.hours;
  if (hours != null) return AsyncData(hours);
  return ref
      .watch(facultyWeekProvider(t.member!.id))
      .whenData((week) => week.counselling);
});
