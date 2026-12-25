import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The wall clock. Tests override it.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// The current time, renewed at every minute boundary and when the app comes
/// back to the foreground. Class times are whole minutes, so watching this is
/// enough to know which class is on.
final minuteProvider = StateNotifierProvider.autoDispose<MinuteClock, DateTime>(
    (ref) => MinuteClock(ref.watch(clockProvider)));

/// Today at midnight.
final todayProvider = Provider.autoDispose<DateTime>((ref) {
  final now = ref.watch(minuteProvider);
  return DateTime(now.year, now.month, now.day);
});

class MinuteClock extends StateNotifier<DateTime> {
  MinuteClock(this._clock) : super(_clock()) {
    _schedule();
    _lifecycle = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: _tick,
    );
  }

  final DateTime Function() _clock;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  void _schedule() {
    _timer?.cancel();
    final intoMinute =
        Duration(microseconds: state.microsecondsSinceEpoch % 60000000);
    _timer = Timer(const Duration(minutes: 1) - intoMinute, _tick);
  }

  void _tick() {
    state = _clock();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }
}
