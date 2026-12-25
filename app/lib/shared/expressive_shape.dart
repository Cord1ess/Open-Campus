import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';

/// Material 3 Expressive shape library (a subset), drawn as smooth polar
/// outlines so they scale crisply at any size: the scalloped "cookie", the
/// four-leaf "clover" and a softer eight-lobe "flower". Used as containers for icons and avatars, the way Expressive
/// mixes round and scalloped forms for emphasis.
enum ExpressiveShapeKind { cookie, clover, flower }

class ExpressiveShapeBorder extends ShapeBorder {
  final ExpressiveShapeKind kind;
  final double rotation;
  const ExpressiveShapeBorder(this.kind, {this.rotation = 0});

  (int lobes, double depth) get _spec => switch (kind) {
        ExpressiveShapeKind.cookie => (9, 0.055),
        ExpressiveShapeKind.clover => (4, 0.16),
        ExpressiveShapeKind.flower => (8, 0.085),
      };

  Path _path(Rect rect) {
    final (lobes, depth) = _spec;
    final c = rect.center;
    final r = math.min(rect.width, rect.height) / 2 / (1 + depth);
    final path = Path();
    const steps = 240;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps * 2 * math.pi;
      // Smooth lobes: a raised cosine keeps the valleys round, not pointed.
      final wave = math.cos(lobes * (t + rotation));
      final rr = r * (1 + depth * wave);
      final p = Offset(c.dx + rr * math.cos(t), c.dy + rr * math.sin(t));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

/// A decorative Expressive shape that slowly turns (see [IdleSpin]).
class SpinningShape extends StatelessWidget {
  final double size;
  final Color color;
  final ExpressiveShapeKind kind;
  final double rotation;
  final Duration period;
  final bool reverse;
  final double bob;
  const SpinningShape({
    super.key,
    required this.size,
    required this.color,
    this.kind = ExpressiveShapeKind.cookie,
    this.rotation = 0,
    this.period = const Duration(seconds: 30),
    this.reverse = false,
    this.bob = 0,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IdleSpin(
        period: period,
        reverse: reverse,
        bob: bob,
        child: Container(
          width: size,
          height: size,
          decoration: ShapeDecoration(
            color: color,
            shape: ExpressiveShapeBorder(kind, rotation: rotation),
          ),
        ),
      ),
    );
  }
}

/// An icon centred in an Expressive shape filled with a pastel container.
class ShapeIcon extends StatelessWidget {
  final IconData icon;
  final Hue hue;
  final ExpressiveShapeKind shape;
  final double size;
  final Color? color;
  const ShapeIcon(
    this.icon, {
    super.key,
    this.hue = Hue.peach,
    this.shape = ExpressiveShapeKind.cookie,
    this.size = 48,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: color ?? p.container(hue),
        shape: ExpressiveShapeBorder(shape),
      ),
      child: Icon(icon, size: size * 0.46, color: p.onContainer),
    );
  }
}
