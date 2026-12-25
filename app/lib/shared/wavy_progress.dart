import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';

/// Material 3 Expressive's wavy progress bar: a wave for what is done, a line
/// for the rest and a dot at the goal. It fills once and then keeps still.
class WavyProgress extends StatelessWidget {
  /// 0 to 1.
  final double value;
  final Color? color;
  final Color? trackColor;

  /// What the bar measures, for screen readers.
  final String label;
  const WavyProgress(
      {super.key,
      required this.value,
      required this.label,
      this.color,
      this.trackColor});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final target = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(target * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion(context) ? target : 0, end: target),
        duration: Motion.spatialTime * 1.6,
        curve: Motion.settle,
        builder: (context, v, _) => CustomPaint(
          size: const Size(double.infinity, 12),
          painter: _WavePainter(v, color ?? scheme.primary,
              trackColor ?? scheme.surfaceContainerHighest),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  final double value;
  final Color color;
  final Color track;
  const _WavePainter(this.value, this.color, this.track);

  static const _stroke = 4.0;
  static const _wavelength = 32.0;
  static const _amplitude = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    const cap = _stroke / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    final end = cap + (size.width - _stroke) * value;

    final trackStart = value == 0 ? cap : end + _stroke * 2;
    if (trackStart < size.width - cap) {
      canvas.drawLine(Offset(trackStart, y), Offset(size.width - cap, y),
          line..color = track);
      canvas.drawCircle(
          Offset(size.width - cap, y), cap, Paint()..color = color);
    }
    if (value == 0) return;
    // Flat at both ends of the bar, as Google draws it.
    final height = _amplitude *
        (math.min(value, 1 - value) / 0.08).clamp(value == 1 ? 0.0 : 0.25, 1.0);
    final wave = Path()..moveTo(cap, y);
    for (var x = cap; x < end; x += 2) {
      wave.lineTo(x, y - height * math.sin((x - cap) * 2 * math.pi / _wavelength));
    }
    canvas.drawPath(
        wave,
        line
          ..color = color
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.value != value || old.color != color || old.track != track;
}
