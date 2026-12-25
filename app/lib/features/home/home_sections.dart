import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/date_tile.dart';
import '../courses/course_page.dart';
import '../courses/courses_page.dart';
import '../courses/term_courses.dart';
import '../dashboard/dashboard_controller.dart';
import '../schedule/schedule_state.dart';
import '../shell/shell_state.dart';
import 'notices_page.dart';

/// What needs doing: a payment that is due and courses where an absence costs
/// marks. Nothing at all on most days.
class AttentionSection extends ConsumerWidget {
  const AttentionSection({super.key});

  static List<Widget> rows(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider).dataOrNull;
    final next = ref
        .watch(academicCalendarProvider)
        .dataOrNull
        ?.defaultCalendar
        ?.activeInstallment;
    final today = ref.watch(todayProvider);
    final days = next == null ? null : daysBetween(today, next.deadline);
    final atLimit = [
      for (final c in ref.watch(termCoursesProvider))
        if (c.budget?.freeRemaining == 0) c
    ];
    String name(TermCourse c) => c.title ?? c.code;
    Color ink(StatusTone tone) => context.palette.tone(tone).ink;

    return [
      if (home != null && home.hasDue)
        ListRow(
          leading: Icon(AppIcons.pay,
              color: ink(days != null && days <= 7
                  ? StatusTone.danger
                  : StatusTone.warning)),
          title: '${bdt(home.dueAmount)} to pay',
          subtitle: next == null
              ? null
              : '${next.ordinalLabel} installment · '
                  '${days == 0 ? 'last day today' : 'by ${next.deadline.day} '
                      '${monthShort(next.deadline)}'}',
          onTap: () => ref.read(shellProvider.notifier).open(ShellTab.finance),
        ),
      if (atLimit.isNotEmpty)
        ListRow(
          leading: Icon(AppIcons.warning, color: ink(StatusTone.warning)),
          title: atLimit.length == 1
              ? 'No free absences left in ${name(atLimit.first)}'
              : 'No free absences left in ${atLimit.length} courses',
          subtitle: atLimit.length == 1
              ? 'Each one more costs marks'
              : atLimit.map(name).join(', '),
          onTap: () {
            if (atLimit.length == 1) {
              final c = atLimit.first;
              context.push(CoursePage(code: c.code, title: c.title));
            } else {
              ref.read(coursesTabProvider.notifier).state = CoursesTab.now;
              ref.read(shellProvider.notifier).open(ShellTab.courses);
            }
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      RowGroup(title: 'Needs attention', children: rows(context, ref));
}

/// CGPA (hidden until revealed), attendance and credits.
class FiguresSection extends ConsumerWidget {
  const FiguresSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider).dataOrNull;
    final results = ref.watch(resultsProvider).dataOrNull;
    final present = ref.watch(attendanceProvider).dataOrNull?.percent;
    final cgpa = home?.cgpa ?? results?.latestCgpa;
    final credits = home?.completedCredits;

    void open(CoursesTab tab) {
      ref.read(coursesTabProvider.notifier).state = tab;
      ref.read(shellProvider.notifier).open(ShellTab.courses);
    }

    return StatStrip(items: [
      StatBlock(
        label: 'CGPA',
        value: cgpa?.toStringAsFixed(2) ?? '—',
        secretId: cgpa == null ? null : Secrets.cgpa,
        onTap: () => open(CoursesTab.all),
      ),
      StatBlock(
        label: 'Attendance',
        value: present == null ? '—' : '${present.round()}%',
        numeric: present,
        format: (v) => '${v.round()}%',
        onTap: () => open(CoursesTab.now),
      ),
      StatBlock(
        label: 'Credits',
        value: credits?.toStringAsFixed(0) ?? '—',
        numeric: credits,
        format: (v) => v.toStringAsFixed(0),
        onTap: () => open(CoursesTab.all),
      ),
    ]);
  }
}

/// The next few dates of the academic calendar.
class UpcomingSection extends ConsumerWidget {
  const UpcomingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(academicCalendarProvider);
    final events = state.dataOrNull?.defaultCalendar?.nextEvents(3) ?? const [];
    final today = ref.watch(todayProvider);
    void open() {
      ref.read(scheduleViewProvider.notifier).state = ScheduleView.dates;
      ref.read(shellProvider.notifier).open(ShellTab.schedule);
    }

    return RowGroup(
      title: 'Coming up',
      trailing: TextButton(onPressed: open, child: const Text('All dates')),
      children: [
        if (state is ResLoading)
          const RowFrame(child: LoadingState(verticalPadding: Spacing.sm))
        else if (events.isEmpty)
          ListRow(
            icon: state is ResError ? AppIcons.offline : AppIcons.calendar,
            title: state is ResError
                ? 'Couldn’t load the academic calendar'
                : 'Nothing coming up',
          ),
        for (final e in events)
          ListRow(
            leading: DateTile(e),
            title: e.title,
            subtitle: daysBetween(today, e.date) < 0
                ? 'Now'
                : relativeDay(daysBetween(today, e.date)),
            chevron: false,
            onTap: open,
          ),
      ],
    );
  }
}

/// The latest UCAM notices for the student.
class NoticesSection extends ConsumerWidget {
  const NoticesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(noticesProvider).dataOrNull?.notices ?? const [];
    return RowGroup(
      title: 'Notices',
      trailing: TextButton(
          onPressed: () => context.push(const NoticesPage()),
          child: const Text('See all')),
      children: [
        for (final n in notices.take(3))
          ListRow(
            title: n.title ?? 'Notice',
            subtitle: [n.postedBy ?? '', n.when]
                .where((s) => s.isNotEmpty)
                .join(' · '),
          ),
        if (notices.isEmpty)
          ListRow(
            icon: AppIcons.notices,
            title: 'UIU notices',
            onTap: () => context.push(const NoticesPage()),
          ),
      ],
    );
  }
}
