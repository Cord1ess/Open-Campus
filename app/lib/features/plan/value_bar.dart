import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';

/// A row of a bar chart: what it is, a bar and its figure. The figure is always
/// there, so nothing has to be read off the bar.
class ValueBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String value;

  /// The length of the bar, from 0 to 1. With [bothWays] from -1 to 1, to either
  /// side of the middle.
  final double fraction;
  final bool bothWays;

  /// Where to mark a level on the bar, from 0 to 1.
  final double? mark;
  const ValueBar({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.fraction,
    this.bothWays = false,
    this.mark,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.titleSmall),
        if (subtitle != null)
          Text(subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall),
      ],
    );
    final figure = Text(value,
        textAlign: TextAlign.end,
        style: context.text.titleSmall?.copyWith(fontFeatures: tabularFigures));
    final bar = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraction),
      duration: reduceMotion(context) ? Duration.zero : Motion.spatialTime,
      curve: Motion.settle,
      builder: (context, v, _) => CustomPaint(
        size: const Size(double.infinity, 16),
        painter: _BarPainter(
          fraction: v,
          bothWays: bothWays,
          mark: mark,
          fill: v < 0 ? scheme.tertiary : scheme.primary,
          axis: scheme.outlineVariant,
          ink: scheme.onSurface,
        ),
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 560
              ? Row(children: [
                  Expanded(flex: 2, child: name),
                  const SizedBox(width: Spacing.lg),
                  Expanded(flex: 3, child: bar),
                  SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(64),
                      child: figure),
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: name),
                        const SizedBox(width: Spacing.md),
                        figure,
                      ],
                    ),
                    const SizedBox(height: Spacing.xxs),
                    bar,
                  ],
                ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final double fraction;
  final bool bothWays;
  final double? mark;
  final Color fill;
  final Color axis;
  final Color ink;
  const _BarPainter({
    required this.fraction,
    required this.bothWays,
    required this.mark,
    required this.fill,
    required this.axis,
    required this.ink,
  });

  static const _thick = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final start = bothWays ? size.width / 2 : 0.0;
    final room = size.width - start;
    // A bar that is there is always seen.
    final length = fraction == 0 ? 0.0 : math.max(2.0, fraction.abs() * room);
    const round = Radius.circular(Radii.xs), flat = Radius.zero;
    final back = fraction < 0;
    if (length > 0) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(back ? start - length : start, middle - _thick / 2,
              length, _thick),
          topLeft: back ? round : flat,
          bottomLeft: back ? round : flat,
          topRight: back ? flat : round,
          bottomRight: back ? flat : round,
        ),
        Paint()..color = fill,
      );
    }
    canvas.drawRect(
        Rect.fromLTWH(start - (bothWays ? 0.5 : 0), 0, 1, size.height),
        Paint()..color = axis);
    if (mark case final at?) {
      canvas.drawRect(Rect.fromLTWH(at * size.width - 1, 0, 2, size.height),
          Paint()..color = ink);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.fraction != fraction ||
      old.mark != mark ||
      old.fill != fill ||
      old.axis != axis ||
      old.ink != ink;
}
