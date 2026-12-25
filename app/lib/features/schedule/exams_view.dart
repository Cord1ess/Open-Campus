import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/calendar_model.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'schedule_state.dart';
import 'term_dates.dart';

/// When exams are, and the routines UIU publishes for each programme.
class ExamsView extends ConsumerWidget {
  const ExamsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final exams = [
      for (final e in ref.watch(currentCalendarProvider)?.events ??
          const <CalendarEvent>[])
        if (e.type == CalendarEventType.exam &&
            daysBetween(today, e.endDate ?? e.date) >= 0)
          e,
    ];
    return ResponsiveGrid(
      minWidth: 360,
      maxColumns: 2,
      spacing: Spacing.xl,
      children: [
        Section(
          title: 'Exam dates',
          trailing: exams.isEmpty
              ? null
              : Text(relativeDay(daysBetween(today, exams.first.date))),
          child: ResourceView(
            provider: academicCalendarProvider,
            errorTitle: 'Couldn’t load the academic calendar',
            builder: (_) => exams.isEmpty
                ? const InfoNote(
                    icon: AppIcons.exams,
                    text: 'The academic calendar has no more exams this '
                        'trimester.')
                : RowGroup(children: [for (final e in exams) TermDateRow(e)]),
          ),
        ),
        Section(
          title: 'Exam routines',
          child: ref.watch(examRoutineProvider).when(
                loading: () => const LoadingState(),
                error: (e, _) => ErrorState(
                  title: 'Couldn’t load the exam routines',
                  message: '$e',
                  compact: true,
                  onRetry: () => ref.invalidate(examRoutineProvider),
                ),
                data: (d) => d.routines.isEmpty
                    ? const InfoNote(
                        icon: AppIcons.pending,
                        text: 'Not published yet. UIU posts one for each '
                            'programme before the exams.')
                    : RowGroup(children: [
                        for (final r in d.routines)
                          ListRow(
                            icon: AppIcons.exams,
                            title: r.label,
                            subtitle: 'Room and time for every section',
                            external: true,
                            onTap: () => openExternal(context, r.url,
                                failure: 'Couldn’t open the routine.'),
                          ),
                      ]),
              ),
        ),
      ],
    );
  }
}
