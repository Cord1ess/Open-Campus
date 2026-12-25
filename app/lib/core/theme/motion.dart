import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';

/// Navigation helper: a standard route using the app's PageTransitionsTheme.
/// Every push goes through this so transitions are identical everywhere.
Route<T> appRoute<T>(Widget page) =>
    MaterialPageRoute<T>(builder: (_) => page);

extension PushPage on BuildContext {
  /// Opens [page] on top of the current one.
  void push(Widget page) => Navigator.of(this).push(appRoute<void>(page));
}

/// True when the user asked the OS to reduce motion. Every animation below
/// collapses to its end state in that case.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Expressive spring for position and scale: quick, with a little overshoot.
final _spatialSpring =
    SpringDescription.withDampingRatio(mass: 1, stiffness: 520, ratio: 0.72);

/// Fades and rises its child into place once, after [index] × [stagger]. Use
/// on sections and list items so pages assemble rather than pop in.
class Reveal extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration stagger;
  final double offset;
  const Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.stagger = const Duration(milliseconds: 55),
    this.offset = 18,
  });

  /// The [index] for item [i] of a long list that starts [after] other
  /// sections: staggered on the first screen, at once for what scrolls in later.
  static int firstScreen(int i, {int after = 0}) => i < 8 ? i + after : 0;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 520));
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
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
    _delay = Timer(widget.stagger * widget.index.clamp(0, 12), _c.forward);
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  // The tree has the same shape before, during and after the animation:
  // dropping the wrappers at the end would rebuild the child from scratch and
  // lose its state (focus, count-ups, loads started in initState).
  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _t,
        child: AnimatedBuilder(
          animation: _t,
          builder: (_, child) => Transform.translate(
            offset: Offset(0, (1 - _t.value) * widget.offset),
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
    this.pressed = 0.965,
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
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return Text(format(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(format(v), maxLines: 1, style: style),
    );
  }
}

/// A repeating decorative animation that runs only while its widget is on
/// screen, so an idle page scrolled past its shapes draws no frames.
mixin _LoopWhileVisible<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  Duration get loopPeriod;

  late final AnimationController loop =
      AnimationController(vsync: this, duration: loopPeriod);
  ScrollPosition? _scroll;
  bool _checkQueued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_queueCheck);
      _scroll = scroll?..addListener(_queueCheck);
    }
    _queueCheck();
  }

  // After the frame, when the new scroll offset has been laid out.
  void _queueCheck() {
    if (_checkQueued) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (!mounted) return;
      final run = !reduceMotion(context) && _onScreen();
      if (run && !loop.isAnimating) loop.repeat();
      if (!run && loop.isAnimating) loop.stop();
    });
  }

  bool _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return true;
    return MatrixUtils.transformRect(
            box.getTransformTo(viewport), Offset.zero & box.size)
        .overlaps(viewport.paintBounds);
  }

  @override
  void dispose() {
    _scroll?.removeListener(_queueCheck);
    loop.dispose();
    super.dispose();
  }
}

/// Slowly rotates (and gently bobs) its child forever: idle motion for
/// decorative shapes. One full turn per [period].
class IdleSpin extends StatefulWidget {
  final Widget child;
  final Duration period;
  final bool reverse;
  final double bob;
  const IdleSpin({
    super.key,
    required this.child,
    this.period = const Duration(seconds: 24),
    this.reverse = false,
    this.bob = 0,
  });

  @override
  State<IdleSpin> createState() => _IdleSpinState();
}

class _IdleSpinState extends State<IdleSpin>
    with SingleTickerProviderStateMixin, _LoopWhileVisible {
  @override
  Duration get loopPeriod => widget.period;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return _Spin(
      turn: loop,
      direction: widget.reverse ? -1 : 1,
      bob: widget.bob,
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// Turns and bobs its child while painting. Rebuilding it every frame instead
/// would, below a LayoutBuilder, lay out and repaint the whole page each time.
class _Spin extends SingleChildRenderObjectWidget {
  final Animation<double> turn;
  final int direction;
  final double bob;
  const _Spin({
    required this.turn,
    required this.direction,
    required this.bob,
    required super.child,
  });

  @override
  _RenderSpin createRenderObject(BuildContext context) =>
      _RenderSpin(turn, direction, bob);

  @override
  void updateRenderObject(BuildContext context, _RenderSpin renderObject) =>
      renderObject
        ..direction = direction
        ..bob = bob
        ..markNeedsPaint();
}

class _RenderSpin extends RenderProxyBox {
  _RenderSpin(this.turn, this.direction, this.bob);

  /// Belongs to the state, so it is the same for as long as this exists.
  final Animation<double> turn;
  int direction;
  double bob;
  final _layer = LayerHandle<TransformLayer>();

  @override
  bool get isRepaintBoundary => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    turn.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    turn.removeListener(markNeedsPaint);
    super.detach();
  }

  Matrix4 get _transform {
    final c = size.center(Offset.zero);
    final dy = math.sin(turn.value * 4 * math.pi) * bob;
    return Matrix4.translationValues(c.dx, c.dy + dy, 0)
      ..rotateZ(turn.value * 2 * math.pi * direction)
      ..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  void paint(PaintingContext context, Offset offset) => _layer.layer =
      context.pushTransform(needsCompositing, offset, _transform, super.paint,
          oldLayer: _layer.layer);

  @override
  void dispose() {
    _layer.layer = null;
    super.dispose();
  }
}

/// A dot with an expanding halo, for "live / now" states.
class LiveDot extends StatefulWidget {
  final Color color;
  final double size;
  const LiveDot({super.key, required this.color, this.size = 8});

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot>
    with SingleTickerProviderStateMixin, _LoopWhileVisible {
  @override
  Duration get loopPeriod => const Duration(milliseconds: 1500);

  @override
  Widget build(BuildContext context) {
    final motionless = reduceMotion(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size * (motionless ? 1 : 2.4)),
        painter: _LiveDotPainter(
            motionless ? null : loop, widget.color, widget.size),
      ),
    );
  }
}

class _LiveDotPainter extends CustomPainter {
  /// Null draws the dot alone.
  final Animation<double>? halo;
  final Color color;
  final double size;
  _LiveDotPainter(this.halo, this.color, this.size) : super(repaint: halo);

  @override
  void paint(Canvas canvas, Size bounds) {
    final centre = bounds.center(Offset.zero);
    if (halo case final halo?) {
      final t = halo.value;
      canvas.drawCircle(centre, (size + size * 1.4 * t) / 2,
          Paint()..color = color.withValues(alpha: 0.35 * (1 - t)));
    }
    canvas.drawCircle(centre, size / 2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LiveDotPainter old) =>
      old.halo != halo || old.color != color || old.size != size;
}
