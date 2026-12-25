import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../../core/theme/motion.dart';

enum ShellTab { home, schedule, courses, finance, plan }

/// Which part of the app is open. Each part has its own stack of pages, so
/// leaving one and coming back finds it as it was.
final shellProvider = StateNotifierProvider<ShellController, ShellTab>((ref) {
  ref.watch(sessionEpochProvider);
  return ShellController();
});

class ShellController extends StateNotifier<ShellTab> {
  ShellController() : super(ShellTab.home);

  final navigators = {
    for (final t in ShellTab.values)
      t: GlobalKey<NavigatorState>(debugLabel: t.name),
  };

  NavigatorState? get _current => navigators[state]!.currentState;

  /// From the navigation: a second tap on the open part returns to its start.
  void select(ShellTab tab) {
    if (tab == state) {
      _current?.popUntil((route) => route.isFirst);
    } else {
      state = tab;
    }
  }

  /// From a link on another page: always the start of [tab].
  void open(ShellTab tab) {
    navigators[tab]!.currentState?.popUntil((route) => route.isFirst);
    state = tab;
  }

  /// Opens [page] in the open part.
  void push(Widget page) => _current?.push(appRoute<void>(page));

  /// Back: to the previous page, else Home.
  void back() {
    final navigator = _current;
    if (navigator != null && navigator.canPop()) {
      navigator.maybePop();
    } else {
      state = ShellTab.home;
    }
  }
}
