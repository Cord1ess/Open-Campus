import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_icons.dart';

/// A round check mark in a course's colour.
class CheckMark extends StatelessWidget {
  final bool on;
  final ToneColors colors;
  const CheckMark({super.key, required this.on, required this.colors});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.effectsTime,
        curve: Motion.effects,
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? colors.ink : colors.ink.withValues(alpha: 0),
          border: Border.all(
              color: on ? colors.ink : context.scheme.outline, width: 2),
        ),
        child: AnimatedScale(
          scale: on ? 1 : 0,
          duration: Motion.spatialFastTime,
          curve: Motion.spatialFast,
          child: Icon(AppIcons.check, size: 16, color: onColor(colors.ink)),
        ),
      );
}
