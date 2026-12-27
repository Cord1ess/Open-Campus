import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'auth_controller.dart';

final idleClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// While somebody listens to it, signs out once nobody has used the app for
/// [IdleTimer.limit].
final idleSignOutProvider = Provider.autoDispose<void>((ref) {
  if (!ref.watch(sharedDeviceProvider)) return;
  final timer = IdleTimer(ref.read(authControllerProvider.notifier).leftAlone,
      now: ref.read(idleClockProvider));
  ref.onDispose(timer.dispose);
});

/// Calls [onIdle] once, after [limit] without a touch, a mouse move or a key.
class IdleTimer {
  IdleTimer(this.onIdle, {DateTime Function() now = DateTime.now})
      : _now = now,
        _lastUse = now() {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    _lifecycle = AppLifecycleListener(onShow: _check, onResume: _check);
    _timer = Timer(limit, _check);
  }

  /// `boot.js` has the same limit for a tab that the browser unloaded.
  static const limit = Duration(minutes: 15);

  final VoidCallback onIdle;
  final DateTime Function() _now;
  DateTime _lastUse;
  late Timer _timer;
  late final AppLifecycleListener _lifecycle;
  bool _done = false;

  void _onPointer(PointerEvent _) => _used();

  bool _onKey(KeyEvent _) {
    _used();
    return false;
  }

  /// The timer doesn't run while the computer sleeps or the tab is frozen, so the use
  /// that follows may come first. It is too late then.
  void _used() {
    if (_check()) _lastUse = _now();
  }

  /// Whether there is still time left.
  bool _check() {
    if (_done) return false;
    final left = limit - _now().difference(_lastUse);
    if (left > Duration.zero) {
      if (!_timer.isActive) _timer = Timer(left, _check);
      return true;
    }
    dispose();
    onIdle();
    return false;
  }

  void dispose() {
    if (_done) return;
    _done = true;
    _timer.cancel();
    _lifecycle.dispose();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
  }
}
