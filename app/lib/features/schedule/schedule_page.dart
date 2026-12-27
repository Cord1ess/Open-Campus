import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/calendar_model.dart';
import '../academics/ics_export.dart';
import '../academics/routine_schedule.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../dashboard/resource_view.dart';
import '../faculty/faculty_page.dart';
import '../profile/profile_button.dart';
import 'exams_view.dart';
import 'schedule_state.dart';
import 'term_dates.dart';
import 'week_view.dart';

/// Everything that has a time: classes and counselling hours in the week, UIU's
/// dates in the month, and exams.
class SchedulePage extends ConsumerStatefulWidget {
  const SchedulePage({super.key});

  @override
  ConsumerState<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends ConsumerState<SchedulePage> {
  @override
  void initState() {
    super.initState();
    // The teachers are for telling which of them are the student's own.
    ref.ensureLoaded([homeProvider, facultyProvider]);
  }

  Future<void> _refreshWeek() async {
    ref.invalidate(classTimesProvider);
    ref.invalidate(facultyWeekProvider);
    await ref.refreshAll([homeProvider]);
  }

  Future<void> _export(Future<bool> Function() save) async {
    final ok = await save();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Saved. Open the file to add it to your calendar app.'
          : 'Couldn’t save the file on this device.'),
    ));
  }

  void _exportClasses(List<ClassSession> routine) {
    final days = ref.read(classDaysProvider);
    if (nextClass(routine, DateTime.now(), days: days) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('There are no more classes this trimester.')));
      return;
    }
    _export(() => exportRawIcs(
        routineIcs(routine,
            calendarName: 'UIU classes',
            days: days,
            until: ref.read(classCalendarProvider)?.end),
        calendarName: 'class-routine'));
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(scheduleViewProvider);
    final wide = Breakpoints.isExpanded(context);
    final routine = ref.watch(routineProvider);
    final dates = view == ScheduleView.dates ? shownCalendar(ref) : null;

    return PageScaffold(
      title: 'Schedule',
      tabs: SegmentedControl<ScheduleView>(
        value: view,
        onChanged: (v) => ref.read(scheduleViewProvider.notifier).state = v,
        options: const [
          SegmentOption(ScheduleView.week, 'Week'),
          SegmentOption(ScheduleView.dates, 'Dates'),
          SegmentOption(ScheduleView.exams, 'Exams'),
        ],
      ),
      actions: [
        if (view == ScheduleView.week)
          IconButton(
            icon: const Icon(AppIcons.faculty),
            tooltip: 'Faculty',
            onPressed: () => context.push(const FacultyPage()),
          ),
        if (view == ScheduleView.week && routine.isNotEmpty)
          IconButton(
            icon: const Icon(AppIcons.download),
            tooltip: 'Save classes for a calendar app',
            onPressed: () => _exportClasses(routine),
          ),
        if (dates != null)
          IconButton(
            icon: const Icon(AppIcons.download),
            tooltip: 'Save dates for a calendar app',
            onPressed: () => _export(() => exportIcs(dates.events,
                calendarName: '${dates.term} · ${dates.program}')),
          ),
        const ProfileButton(),
      ],
      onRefresh: () {
        if (view == ScheduleView.week) return _refreshWeek();
        if (view == ScheduleView.exams) ref.invalidate(examRoutineProvider);
        return ref.refreshAll([academicCalendarProvider]);
      },
      side: !wide
          ? null
          : switch (view) {
              ScheduleView.week =>
                const Stacked(children: [MeetTeacher(), ShownCourses()]),
              ScheduleView.dates => const TermDateList(),
              ScheduleView.exams => null,
            },
      body: AnimatedSwitcher(
        duration: Motion.effectsTime,
        layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, if (current != null) current]),
        child: KeyedSubtree(
          key: ValueKey(view),
          child: switch (view) {
            ScheduleView.week => _week(wide),
            ScheduleView.dates => _dates(wide),
            ScheduleView.exams => const ExamsView(),
          },
        ),
      ),
    );
  }

  Widget _week(bool wide) => ResourceView(
        provider: homeProvider,
        loadingLabel: 'Loading your classes…',
        errorTitle: 'Couldn’t load your classes',
        builder: (home) => Stacked(
          gap: Spacing.lg,
          children: [
            if (home.routine.isEmpty)
              const InfoNote(
                icon: AppIcons.routine,
                text: 'UCAM lists no classes for you yet. You can still see '
                    'when teachers have counselling.',
              ),
            if (!wide) const MeetTeacher(),
            const WeekView(),
            if (!wide) const ShownCourses(),
          ],
        ),
      );

  Widget _dates(bool wide) => ResourceView<AcademicCalendarData>(
        provider: academicCalendarProvider,
        loadingLabel: 'Loading the academic calendar…',
        errorTitle: 'Couldn’t load the calendar',
        builder: (_) => Stacked(
          children: [
            const TermMonth(),
            if (!wide) const TermDateList(),
          ],
        ),
      );
}
