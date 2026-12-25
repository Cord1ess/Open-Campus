import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../courses/courses_page.dart';
import '../dashboard/dashboard_controller.dart';
import '../finance/finance_page.dart';
import '../home/home_page.dart';
import '../plan/plan_page.dart';
import '../schedule/schedule_page.dart';
import 'navigation.dart';
import 'shell_state.dart';

/// The frame of the signed-in app: the navigation, a bar on phones and a rail
/// beside the page elsewhere, and the open part. The parts stay alive in the
/// background; each is built when it is first opened.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin {
  final _visited = <ShellTab>{};

  /// Parts whose top page can be left with the back button.
  final _deep = <ShellTab>{};
  bool _railCollapsed = false;

  late final AppLifecycleListener _lifecycle;
  late final _switch = AnimationController(
      vsync: this, duration: Motion.spatialFastTime, value: 1);
  late final _fade = CurvedAnimation(parent: _switch, curve: Motion.effects);

  static Widget _page(ShellTab tab) => switch (tab) {
        ShellTab.home => const HomePage(),
        ShellTab.schedule => const SchedulePage(),
        ShellTab.courses => const CoursesPage(),
        ShellTab.finance => const FinancePage(),
        ShellTab.plan => const PlanPage(),
      };

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _load);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _fade.dispose();
    _switch.dispose();
    super.dispose();
  }

  /// On opening the app and on coming back to it: wakes the server for whatever is
  /// tapped next, and refreshes what has grown old.
  void _load() {
    ref.read(apiClientProvider).warmUp();
    // In the order in which the server reads them after a login.
    for (final resource in [
      homeProvider,
      resultsProvider,
      attendanceProvider,
      noticesProvider,
      // For the next payment on Home.
      billProvider,
    ]) {
      ref.read(resource.notifier).ensureLoaded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(shellProvider);
    final shell = ref.watch(shellProvider.notifier);
    ref.listen(shellProvider, (_, __) {
      if (!reduceMotion(context)) _switch.forward(from: 0);
    });
    _visited.add(tab);

    // A route hides what was painted before it from screen readers, up to the
    // nearest container: without this one, the rail.
    final pages = Semantics(
      container: true,
      child: FadeTransition(
        opacity: _fade,
        child: IndexedStack(
          index: tab.index,
          sizing: StackFit.expand,
          children: [
            for (final t in ShellTab.values)
              TickerMode(
                enabled: t == tab,
                child: _visited.contains(t)
                    ? NotificationListener<NavigationNotification>(
                        onNotification: (n) {
                          final changed =
                              n.canHandlePop ? _deep.add(t) : _deep.remove(t);
                          if (changed) setState(() {});
                          return true;
                        },
                        child: Navigator(
                          key: shell.navigators[t],
                          onGenerateRoute: (_) => appRoute<void>(_page(t)),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );

    final media = MediaQuery.of(context);
    final width = media.size.width;
    final compact = width < Breakpoints.medium;
    final canExpand = width >= Breakpoints.large;
    final rail = compact ? 0.0 : railWidth(canExpand && !_railCollapsed);

    return PopScope(
      canPop: tab == ShellTab.home && !_deep.contains(tab),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.back();
      },
      child: Scaffold(
        backgroundColor: context.palette.canvas,
        body: Row(
          children: [
            if (!compact)
              NavRail(
                tab: tab,
                onSelect: shell.select,
                expanded: canExpand && !_railCollapsed,
                onToggle: canExpand
                    ? () => setState(() => _railCollapsed = !_railCollapsed)
                    : null,
              ),
            Expanded(
              // Pages lay themselves out by the room beside the rail.
              child: MediaQuery(
                data: media
                    .removePadding(removeBottom: compact, removeLeft: !compact)
                    .copyWith(size: Size(width - rail, media.size.height)),
                child: pages,
              ),
            ),
          ],
        ),
        bottomNavigationBar:
            compact ? NavBar(tab: tab, onSelect: shell.select) : null,
      ),
    );
  }
}
