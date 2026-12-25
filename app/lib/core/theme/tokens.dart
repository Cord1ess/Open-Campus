import 'package:flutter/material.dart';

/// Brand colours, from the logo.
class AppColors {
  static const orange = Color(0xFFFF8007);
  static const blue = Color(0xFF05BADD);

  /// The default seed: orange leads and blue stands for other people.
  static const seed = orange;
}

/// 4-pt spacing scale.
class Spacing {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// Material 3 corner scale. Where two pieces of one group meet they use [xs];
/// the outside of a group and single cards use [lg]; the one focal block of a
/// screen uses [xl]. A larger radius never sits inside a smaller one.
class Radii {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 20.0;
  static const xl = 28.0;
  static const full = 999.0;
}

/// Gap between the pieces of one group (list items, buttons, figures).
const groupGap = 2.0;

/// The motion scheme of Material 3 Expressive, as Google publishes it for
/// platforms without springs. *Spatial* curves move, resize and reshape, and
/// overshoot a little; *effects* curves change colour and opacity and don't.
class Motion {
  static const spatialFast = Cubic(0.42, 1.67, 0.21, 0.90);
  static const spatialFastTime = Duration(milliseconds: 350);
  static const spatial = Cubic(0.38, 1.21, 0.22, 1.00);
  static const spatialTime = Duration(milliseconds: 500);

  static const effects = Cubic(0.34, 0.80, 0.34, 1.00);
  static const effectsFastTime = Duration(milliseconds: 150);
  static const effectsTime = Duration(milliseconds: 200);

  /// For sizes that push other content around, where a bounce would shake it.
  static const settle = Cubic(0.05, 0.7, 0.1, 1.0);
}

/// Tabular figures for numbers that should align in columns.
const tabularFigures = [FontFeature.tabularFigures()];
