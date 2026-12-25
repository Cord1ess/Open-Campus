import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/avatar.dart';
import '../../shared/widgets.dart';
import '../profile/profile_page.dart';
import 'dashboard_controller.dart';
import 'feed_sections.dart';
import 'home_model.dart';
import 'next_class_hero.dart';
import 'resource_view.dart';
import 'summary_sections.dart';
import 'week_classes.dart';

/// Home: greeting, the next class as the focal block, this week's classes,
/// headline figures, payment, upcoming dates, notices and the advisor. Each
/// section watches only the data it shows.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await ref.refreshAll([
        homeProvider,
        noticesProvider,
        resultsProvider,
        attendanceProvider,
        academicCalendarProvider,
      ]);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final advisor =
        ref.watch(homeProvider.select((s) => s.dataOrNull?.advisor));
    final wide = Breakpoints.isExpanded(context);

    final error = ref.watch(homeProvider
        .select((s) => s is ResError<HomeSummary> ? s.message : null));

    final left = [
      if (error != null)
        ErrorState(
          title: 'Couldn’t load your classes',
          message: error,
          onRetry: _refresh,
        )
      else ...const [
        Reveal(child: NextClassHero()),
        WeekClasses(revealIndex: 1),
      ],
    ];
    final after = wide ? 1 : 3;
    final right = [
      for (final (i, section) in [
        const FiguresSection(),
        const PaymentSection(),
        const UpcomingSection(),
        const NoticesSection(),
        if (advisor?.name != null) AdvisorSection(advisor!),
      ].indexed)
        Reveal(index: i + after, child: section),
    ];

    return PageScaffold(
      title: 'Home',
      showBack: false,
      titleWidget: const _Header(),
      actions: [
        CircleButton(
          icon: AppIcons.refresh,
          tooltip: 'Reload data',
          onPressed: _refreshing ? null : _refresh,
          child: _refreshing ? const ExpressiveLoader(size: 20) : null,
        ),
      ],
      onRefresh: _refresh,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SavedCopyLine(onRetry: _refresh),
          if (wide)
            TwoColumn(
              ratio: 0.58,
              spacing: Spacing.xl,
              left: Stacked(children: left),
              right: Stacked(children: right),
            )
          else
            Stacked(children: [...left, ...right]),
        ],
      ),
    );
  }
}

/// Says so when the page shows an on-device copy.
class _SavedCopyLine extends ConsumerWidget {
  final VoidCallback onRetry;
  const _SavedCopyLine({required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(homeProvider)) {
        ResData(:final loaded, :final staleReason)
            when loaded.freshness == Freshness.cached =>
          FreshnessLine(
            at: loaded.syncedAt,
            error: staleReason,
            onRetry: staleReason != null ? onRetry : null,
          ),
        _ => const SizedBox.shrink(),
      };
}

/// Greeting, today's date, and the photo that opens Profile.
class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = ref.watch(avatarProvider).value;
    final name = ref.watch(homeProvider.select((s) => s.dataOrNull?.name));
    final first = name?.trim().split(' ').first ?? '';
    final today = ref.watch(todayProvider);
    return Row(
      children: [
        Semantics(
          button: true,
          label: 'Profile and settings',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => context.push(const ProfilePage()),
            child: Avatar(bytes: avatar, radius: 22),
          ),
        ),
        const SizedBox(width: Spacing.md),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(first.isEmpty ? 'Hello' : 'Hello, $first',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleLarge),
              Text('Today, ${today.day} ${monthShort(today)}',
                  style: context.text.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
