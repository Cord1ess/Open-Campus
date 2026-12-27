import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../dashboard/resource_view.dart';
import '../profile/profile_button.dart';
import '../schedule/schedule_state.dart';
import '../schedule/week_view.dart';
import '../shell/shell_state.dart';
import 'day_agenda.dart';
import 'home_sections.dart';
import 'next_class_card.dart';
import 'whats_new.dart';

/// Today at a glance: the next class, the day or, with more room, the week, what
/// needs attention, and what is coming up.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> refresh() {
      // The rooms; they hardly change and take UCAM long.
      if (ref.read(classTimesProvider).hasError) {
        ref.invalidate(classTimesProvider);
      }
      return ref.refreshAll([
        homeProvider,
        noticesProvider,
        resultsProvider,
        attendanceProvider,
        academicCalendarProvider,
      ]);
    }

    final state = ref.watch(homeProvider);
    final name = state.dataOrNull?.name?.trim().split(' ').first ?? '';
    final news = ref.watch(newsProvider).isNotEmpty;
    final attention = AttentionSection.rows(context, ref).isNotEmpty;

    List<Widget> revealed(List<Widget> sections, [int after = 0]) => [
          for (final (i, s) in sections.indexed)
            Reveal(index: i + after, child: s),
        ];

    final Widget body;
    if (state case ResError<HomeSummary>(:final message)) {
      body = Stacked(children: [
        ErrorState(
            title: 'Couldn’t load your classes',
            message: message,
            onRetry: refresh),
        const UpcomingSection(),
        const NoticesSection(),
      ]);
    } else if (Breakpoints.isExpanded(context)) {
      body = TwoColumn(
        main: Stacked(children: revealed(const [NextClassCard(), _ThisWeek()])),
        side: Stacked(
            children: revealed([
          const FiguresSection(),
          if (attention) const AttentionSection(),
          if (news) const NewsSection(),
          const UpcomingSection(),
          const NoticesSection(),
        ], 1)),
      );
    } else {
      body = Stacked(
        gap: Spacing.lg,
        children: revealed([
          const NextClassCard(),
          const DayAgenda(),
          if (attention) const AttentionSection(),
          if (news) const NewsSection(),
          const FiguresSection(),
          const UpcomingSection(),
          const NoticesSection(),
        ]),
      );
    }

    return PageScaffold(
      title: name.isEmpty ? 'Hello' : 'Hello, $name',
      actions: const [ProfileButton()],
      onRefresh: refresh,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state case ResData(:final loaded, :final staleReason)
              when loaded.freshness == Freshness.cached)
            FreshnessLine(
              at: loaded.syncedAt,
              error: staleReason,
              onRetry: staleReason == null ? null : refresh,
            ),
          body,
        ],
      ),
    );
  }
}

/// The week on Home, without the rest of the Schedule page.
class _ThisWeek extends ConsumerWidget {
  const _ThisWeek();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routine = ref.watch(routineProvider);
    if (routine.isEmpty) return const SizedBox();
    return Section(
      title: 'This week',
      trailing: TextButton(
        onPressed: () {
          ref.read(scheduleViewProvider.notifier).state = ScheduleView.week;
          ref.read(shellProvider.notifier).open(ShellTab.schedule);
        },
        child: const Text('Open schedule'),
      ),
      child: ClassWeek(routine),
    );
  }
}
