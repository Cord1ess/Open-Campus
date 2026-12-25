import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/calendar_model.dart';
import '../academics/next_class.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../courses/course_page.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../faculty/faculty_model.dart';
import '../faculty/teacher_list.dart';
import '../faculty/teacher_page.dart';
import '../sections/section_catalog_model.dart';
import 'schedule_state.dart';
import 'teacher_picker.dart';
import 'week_math.dart';

/// The student's classes as calendar events.
List<WeekEvent> classEvents(
        BuildContext context, WidgetRef ref, List<ClassSession> routine) =>
    [
      for (final (i, s) in routine.indexed)
        if (s.weekTime case final time?)
          WeekEvent(
            id: ('class', i),
            day: time.day,
            start: time.start,
            end: time.end,
            title: splitCourseLabel(s.courseCode).$1,
            subtitle: sessionSection(s),
            colors: ref.courseColors(context, s.courseCode),
            onTap: () => context.push(CoursePage(code: s.courseCode)),
          ),
    ];

/// A teacher's hours as calendar events: a block where the student is free, a
/// strip beside the class where not.
List<WeekEvent> meetingEvents(BuildContext context, List<MeetingTime> times) {
  final colors = context.palette.tone(StatusTone.info);
  return [
    for (final m in times)
      WeekEvent(
        id: ('meet', m.teacher.id, m.time),
        day: m.time.day,
        start: m.time.start,
        end: m.time.end,
        title: m.teacher.short,
        subtitle: m.room == null ? 'Counselling' : 'Room ${m.room}',
        colors: colors,
        style: m.free ? WeekEventStyle.block : WeekEventStyle.strip,
        onTap: m.teacher.member == null
            ? null
            : () => context.push(TeacherPage(m.teacher.member!)),
      ),
  ];
}

/// Everything the week shows, worked out once for the calendar and its lists.
class WeekPlan {
  final List<ClassSession> routine;
  final List<ClassSession> shown;
  final List<ScheduleTeacher> teachers;
  final List<MeetingTime> meetings;
  const WeekPlan(this.routine, this.shown, this.teachers, this.meetings);

  static WeekPlan watch(WidgetRef ref) {
    final routine =
        ref.watch(homeProvider).dataOrNull?.routine ?? const <ClassSession>[];
    final hidden = ref.watch(hiddenCoursesProvider);
    final shown = [
      for (final s in routine)
        if (!hidden.contains(courseKey(s.courseCode))) s
    ];
    final classes = [for (final s in shown) s.weekTime].nonNulls.toList();
    final teachers = ref.watch(scheduleTeachersProvider);
    return WeekPlan(routine, shown, teachers, [
      for (final t in teachers)
        ...meetingTimes(
            t,
            ref.watch(teacherHoursProvider(t)).valueOrNull ?? const [],
            classes),
    ]);
  }

  /// The breaks between classes that no teacher's hours fall into.
  List<WeekTime> get freeTime => [
        for (final b
            in breaks([for (final s in shown) s.weekTime].nonNulls.toList()))
          if (!meetings.any((m) => m.time.overlaps(b))) b,
      ];
}

/// The week with the student's classes, their breaks and the counselling hours
/// of the teachers they picked.
class WeekView extends ConsumerStatefulWidget {
  const WeekView({super.key});

  @override
  ConsumerState<WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends ConsumerState<WeekView> {
  int? _day;

  /// What the whole day is about, from the academic calendar.
  Map<int, String> _notes(DateTime today) {
    final events =
        ref.watch(academicCalendarProvider).dataOrNull?.defaultCalendar?.events;
    if (events == null) return const {};
    final saturday =
        DateTime(today.year, today.month, today.day - weekIndex(today));
    final notes = <int, String>{};
    for (final e in events) {
      if (e.type == CalendarEventType.payment) continue;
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
  Widget build(BuildContext context) {
    final plan = WeekPlan.watch(ref);
    final now = ref.watch(minuteProvider);
    final wide = Breakpoints.isExpanded(context);
    final day = _day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeekCalendar(
          now: now,
          focusDay: day,
          dayNotes: _notes(now),
          onDayTap: (d) => setState(() => _day = d == _day ? null : d),
          // On a desktop the whole day fits on the screen.
          hourHeight: wide
              ? ((MediaQuery.sizeOf(context).height - 200) / 11).clamp(48, 76)
              : day == null
                  ? 58
                  : 68,
          events: [
            for (final b in plan.freeTime)
              WeekEvent(
                id: ('free', b),
                day: b.day,
                start: b.start,
                end: b.end,
                title: '${durationLabel(b.end - b.start)} free',
                style: WeekEventStyle.gap,
              ),
            ...classEvents(context, ref, plan.shown),
            ...meetingEvents(context, plan.meetings),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: Spacing.lg,
                runSpacing: Spacing.xs,
                children: [
                  if (plan.teachers.isNotEmpty) ...[
                    _Key(
                        colors: context.palette.tone(StatusTone.info),
                        label: 'Counselling you can go to'),
                    _Key(
                        colors: context.palette.tone(StatusTone.info),
                        strip: true,
                        label: 'You have a class'),
                  ],
                ],
              ),
            ),
            if (!wide || day != null)
              TextButton(
                onPressed: () =>
                    setState(() => _day = day == null ? weekIndex(now) : null),
                child: Text(day == null ? 'Day view' : 'Week view'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  final ToneColors colors;
  final String label;
  final bool strip;
  const _Key({required this.colors, required this.label, this.strip = false});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: strip ? 5 : 14,
            height: 14,
            decoration: BoxDecoration(
              color: strip ? colors.ink : colors.container,
              borderRadius: BorderRadius.circular(strip ? 3 : Radii.xs),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: context.text.labelMedium)),
        ],
      );
}

/// Chooses what is on the calendar, and lists the times that work out.
class WeekPane extends ConsumerStatefulWidget {
  const WeekPane({super.key});

  @override
  ConsumerState<WeekPane> createState() => _WeekPaneState();
}

class _WeekPaneState extends ConsumerState<WeekPane> {
  bool _finding = false;

  @override
  Widget build(BuildContext context) {
    final plan = WeekPlan.watch(ref);
    return Stacked(
      children: [
        if (plan.teachers.isNotEmpty) _Meetings(plan),
        _teachers(plan),
        if (plan.routine.isNotEmpty) _classes(plan),
      ],
    );
  }

  Widget _teachers(WeekPlan plan) {
    final advisor = _advisor();
    final onCalendar = {for (final t in plan.teachers) t.id};
    final teachers = ref.read(scheduleTeachersProvider.notifier);
    return RowGroup(
      title: 'Counselling hours',
      children: [
        for (final t in plan.teachers)
          ListRow(
            leading: TeacherTile(t.short, size: 40),
            title: t.name,
            subtitle: ref.watch(teacherHoursProvider(t)).when(
                  data: (h) => h.isEmpty ? 'No hours listed' : null,
                  loading: () => 'Loading…',
                  error: (_, __) => 'Couldn’t load the hours',
                ),
            trailing: IconButton(
              icon: const Icon(AppIcons.clear, size: 20),
              tooltip: 'Take ${t.name} off the calendar',
              onPressed: () => teachers.remove(t.id),
            ),
            chevron: false,
          ),
        ListRow(
          icon: AppIcons.search,
          title: 'Find a teacher',
          subtitle: plan.teachers.isEmpty
              ? 'See when their hours fit your classes'
              : null,
          onTap: () => pickTeachers(context),
        ),
        if (advisor != null &&
            !onCalendar.contains(ScheduleTeacher.member(advisor).id))
          ListRow(
            icon: AppIcons.advising,
            title: 'Add my advisor',
            subtitle: advisor.name,
            chevron: false,
            onTap: () => teachers.add([ScheduleTeacher.member(advisor)]),
          ),
        if (plan.routine.isNotEmpty)
          ListRow(
            icon: AppIcons.faculty,
            title: 'Add this term’s teachers',
            chevron: false,
            trailing: _finding ? const ExpressiveLoader(size: 24) : null,
            onTap: _finding ? null : _addMyTeachers,
          ),
      ],
    );
  }

  FacultyMember? _advisor() {
    final advisor = ref.watch(homeProvider).dataOrNull?.advisor;
    final initials = advisor?.initial?.trim().toLowerCase();
    if (initials == null || initials.isEmpty) return null;
    for (final t
        in ref.watch(facultyProvider).dataOrNull?.teachers ?? const []) {
      if (t.initials?.trim().toLowerCase() == initials) return t;
    }
    return null;
  }

  Future<void> _addMyTeachers() async {
    setState(() => _finding = true);
    final found = <ScheduleTeacher>[];
    try {
      final overview = await ref.read(marksOverviewProvider.future);
      if (overview.selected case final trimester?) {
        final details = await Future.wait([
          for (final c in overview.courses)
            ref
                .read(courseDetailsProvider(
                    (trimester: trimester, course: c.value)).future)
                .then<ScheduleTeacher?>(
                    (d) => d.teacher == null
                        ? null
                        : ScheduleTeacher.ofCourse(d.teacher!),
                    onError: (_) => null),
        ]);
        found.addAll(details.nonNulls);
      }
    } catch (_) {/* reported below */}
    if (!mounted) return;
    setState(() => _finding = false);
    if (found.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('UCAM doesn’t list your teachers right now.')));
      return;
    }
    ref.read(scheduleTeachersProvider.notifier).add(found);
  }

  Widget _classes(WeekPlan plan) {
    final hidden = ref.watch(hiddenCoursesProvider);
    final courses = <String, ClassSession>{};
    for (final s in plan.routine) {
      courses.putIfAbsent(courseKey(s.courseCode), () => s);
    }
    void toggle(String key) => ref.read(hiddenCoursesProvider.notifier).state =
        hidden.contains(key) ? {...hidden}.difference({key}) : {...hidden, key};
    return RowGroup(
      title: 'Your classes',
      trailing: hidden.isEmpty
          ? null
          : TextButton(
              onPressed: () =>
                  ref.read(hiddenCoursesProvider.notifier).state = const {},
              child: const Text('Show all'),
            ),
      children: [
        for (final MapEntry(:key, value: s) in courses.entries)
          MergeSemantics(
            child: Semantics(
              checked: !hidden.contains(key),
              child: RowFrame(
                onTap: () => toggle(key),
                trailing: _Check(
                  on: !hidden.contains(key),
                  colors: ref.courseColors(context, s.courseCode),
                ),
                child: CourseName(
                    code: s.courseCode, extra: sessionSection(s), maxLines: 1),
              ),
            ),
          ),
      ],
    );
  }
}

/// A round check mark in a course's colour.
class _Check extends StatelessWidget {
  final bool on;
  final ToneColors colors;
  const _Check({required this.on, required this.colors});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.effectsTime,
        curve: Motion.effects,
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? colors.ink : colors.ink.withValues(alpha: 0),
          border: Border.all(
              color: on ? colors.ink : context.scheme.outline, width: 2),
        ),
        child: AnimatedScale(
          scale: on ? 1 : 0,
          duration: Motion.spatialFastTime,
          curve: Motion.spatialFast,
          child: Icon(AppIcons.check, size: 16, color: onColor(colors.ink)),
        ),
      );
}

/// When the student is free and the teacher has counselling.
class _Meetings extends StatelessWidget {
  final WeekPlan plan;
  const _Meetings(this.plan);

  @override
  Widget build(BuildContext context) {
    final free = [
      for (final m in plan.meetings)
        if (m.free) m
    ]..sort((a, b) => a.time.day != b.time.day
        ? a.time.day.compareTo(b.time.day)
        : a.time.start.compareTo(b.time.start));
    if (free.isEmpty) {
      return Section(
        title: 'Times you can meet',
        child: InfoNote(
          icon: AppIcons.time,
          text: plan.meetings.isEmpty
              ? 'No counselling hours to compare yet.'
              : 'Their hours all fall into your classes. Email them for '
                  'another time.',
        ),
      );
    }
    return RowGroup(
      title: 'Times you can meet',
      trailing: Text('${free.length}'),
      children: [
        for (final m in free)
          ListRow(
            leading: TeacherTile(m.teacher.short, size: 40),
            title: '${shortDay(kWeekDays[m.time.day])} '
                '${clockRange(m.time.start, m.time.end)}',
            subtitle: [
              m.teacher.name,
              if (m.room != null) 'Room ${m.room}',
            ].join(' · '),
            onTap: m.teacher.member == null
                ? null
                : () => context.push(TeacherPage(m.teacher.member!)),
          ),
      ],
    );
  }
}
