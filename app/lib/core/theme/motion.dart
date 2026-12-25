import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'tokens.dart';

/// Navigation helper: a standard route using the app's PageTransitionsTheme.
/// Every push goes through this so transitions are identical everywhere.
Route<T> appRoute<T>(Widget page) => MaterialPageRoute<T>(builder: (_) => page);

extension PushPage on BuildContext {
  /// Opens [page] on top of the current one.
  void push(Widget page) => Navigator.of(this).push(appRoute<void>(page));
}

/// True when the user asked the OS to reduce motion. Every animation below
/// collapses to its end state in that case.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Material's fast spatial spring, for a press that can be let go halfway.
final _spatialSpring =
    SpringDescription.withDampingRatio(mass: 1, stiffness: 800, ratio: 0.6);

/// Rises its child into place once, after [index] × [stagger], so that a page
/// assembles from the top instead of popping in.
class Reveal extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration stagger;
  final double offset;
  const Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.stagger = const Duration(milliseconds: 30),
    this.offset = 16,
  });

  /// The [index] for item [i] of a long list that starts [after] other
  /// sections: staggered on the first screen, at once for what scrolls in later.
  static int firstScreen(int i, {int after = 0}) => i < 8 ? i + after : 0;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final _c =
      AnimationController(vsync: this, duration: Motion.spatialTime);
  late final _fade = CurvedAnimation(
      parent: _c, curve: const Interval(0, 0.4, curve: Motion.effects));
  late final _rise = CurvedAnimation(parent: _c, curve: Motion.spatial);
  bool _started = false;
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _c.value = 1;
      return;
    }
    _delay = Timer(widget.stagger * widget.index.clamp(0, 10), _c.forward);
  }

  @override
  void dispose() {
    _delay?.cancel();
    _fade.dispose();
    _rise.dispose();
    _c.dispose();
    super.dispose();
  }

  // The tree has the same shape before, during and after the animation:
  // dropping the wrappers at the end would rebuild the child from scratch and
  // lose its state (focus, count-ups, loads started in initState).
  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: AnimatedBuilder(
          animation: _rise,
          builder: (_, child) => Transform.translate(
            offset: Offset(0, (1 - _rise.value) * widget.offset),
            child: child,
          ),
          child: widget.child,
        ),
      );
}

/// Wraps tappable surfaces: squishes slightly on press and springs back.
class PressScale extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final double pressed;
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressed = 0.975,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController.unbounded(vsync: this, value: 1);

  void _to(double target) {
    if (reduceMotion(context)) {
      _c.value = 1;
      return;
    }
    _c.animateWith(SpringSimulation(_spatialSpring, _c.value, target, 0));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      onPointerDown: (_) => _to(widget.pressed),
      onPointerUp: (_) => _to(1),
      onPointerCancel: (_) => _to(1),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(scale: _c.value, child: child),
        child: widget.child,
      ),
    );
  }
}

/// Animates a number from its previous value (0 on first show) to [value].
class CountUp extends StatelessWidget {
  final double value;
  final String Function(double v) format;
  final TextStyle? style;
  final Duration duration;
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = Motion.spatialTime,
  });

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return Text(format(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: duration,
      curve: Motion.effects,
      builder: (_, v, __) => Text(format(v), maxLines: 1, style: style),
    );
  }
}
