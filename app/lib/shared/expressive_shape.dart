import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// The scalloped "cookie" of Material's shape library. It marks the one thing on
/// a screen that is special: today, or the picture of an empty page.
class CookieBorder extends ShapeBorder {
  const CookieBorder();

  static const _lobes = 9;
  static const _depth = 0.055;

  Path _path(Rect rect) {
    final r = rect.shortestSide / 2 / (1 + _depth);
    return Path()
      ..addPolygon([
        for (var i = 0; i < 180; i++)
          rect.center +
              Offset.fromDirection(i * math.pi / 90,
                  r * (1 + _depth * math.cos(_lobes * i * math.pi / 90))),
      ], true);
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

/// An icon on a cookie.
class ShapeIcon extends StatelessWidget {
  final IconData icon;
  final StatusTone tone;
  final double size;
  const ShapeIcon(this.icon,
      {super.key, this.tone = StatusTone.accent, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.tone(tone);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration:
          ShapeDecoration(color: colors.container, shape: const CookieBorder()),
      child: Icon(icon, size: size * 0.44, color: colors.onContainer),
    );
  }
}
