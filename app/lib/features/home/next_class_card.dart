import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/clock.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/next_class.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../schedule/schedule_state.dart';
import '../schedule/week_math.dart';
import '../shell/shell_state.dart';

/// What Home leads with: the class that is on, with how much of it is over, or
/// the next one. Moves on by itself.
class NextClassCard extends ConsumerWidget {
  const NextClassCard({super.key});

  static String _when(DateTime now, DateTime start) =>
      switch (daysBetween(now, start)) {
        0 => 'Next class',
        1 => 'Tomorrow',
        < 7 => weekdayName(start),
        _ => '${weekdayName(start)}, ${start.day} ${monthShort(start)}',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette.tone(StatusTone.accent);
    final ink = colors.onCard;
    final text = context.text;
    final home = ref.watch(homeProvider).dataOrNull;
    final now = ref.watch(minuteProvider);
    final days = ref.watch(classDaysProvider);
    final lead = home == null
        ? null
        : ClassNow.of(ref.watch(routineProvider), now, days: days);
    final term = home?.currentTerm;

    final Widget content;
    if (lead == null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(home == null ? 'Getting your day ready' : 'No classes scheduled',
              style: text.headlineSmall?.copyWith(color: ink)),
          if (term != null)
            Text(term.name ?? term.code ?? '',
                style: text.bodyMedium?.copyWith(color: ink)),
        ],
      );
    } else {
      final session = lead.session;
      final minutes =
          (lead.target.difference(now).inSeconds / 60).ceil().clamp(0, 99999);
      final near = lead.live || minutes < 12 * 60;
      final start = clockMinutes(session.start);
      final end = clockMinutes(session.end);
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Spacing.md,
            children: [
              Text(lead.live ? 'In class now' : _when(now, lead.target),
                  style: text.labelLarge?.copyWith(color: ink)),
              if (near)
                Text(
                    '${lead.live ? 'Ends' : 'Starts'} in '
                    '${durationLabel(minutes)}',
                    style: text.labelLarge
                        ?.copyWith(color: ink, fontFeatures: tabularFigures)),
            ],
          ),
          const SizedBox(height: Spacing.md),
          CourseName(
            code: session.courseCode,
            title: session.title,
            color: ink,
            titleStyle: text.headlineSmall,
            codeStyle: text.bodyMedium,
            extra: sessionPlace(session,
                online: days?.online(lead.target) ?? false),
          ),
          const SizedBox(height: Spacing.md),
          Text(
              start != null && end != null
                  ? clockRange(start, end)
                  : session.start ?? '',
              style: text.titleMedium
                  ?.copyWith(color: ink, fontFeatures: tabularFigures)),
          if (lead.live && start != null && end != null && end > start) ...[
            const SizedBox(height: Spacing.md),
            WavyProgress(
              label: 'Class completed',
              value: (now.hour * 60 + now.minute - start) / (end - start),
              trackColor: ink.withValues(alpha: 0.16),
            ),
          ],
        ],
      );
    }

    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      onTap: () {
        ref.read(scheduleViewProvider.notifier).state = ScheduleView.week;
        ref.read(shellProvider.notifier).open(ShellTab.schedule);
      },
      child: SizedBox(width: double.infinity, child: content),
    );
  }
}
