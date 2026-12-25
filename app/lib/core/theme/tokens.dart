import 'package:flutter/material.dart';

/// Open Campus design tokens — a Material 3 Expressive interpretation.
///
/// The look: a soft off-white canvas, white rounded cards, and bold pastel
/// COLOUR CONTAINERS (lavender, peach, sky, mint, pink, lemon) that carry the
/// main takeaway of each screen, with near-black "ink" for text, the selected
/// navigation item and primary chips. The brand orange and blue from the logo
/// drive the accent fill and the peach/sky containers.
class AppColors {
  /// Brand orange (from the logo). The default accent fill.
  static const orange = Color(0xFFFF8007);

  /// Brand blue (from the logo).
  static const blue = Color(0xFF05BADD);

  /// Sentinel seed meaning "the brand orange + blue scheme".
  static const customSeed = Color(0xFFFF8007);

  /// Default seed.
  static const seed = customSeed;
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

/// Expressive shape scale. Small controls use [sm]; tiles and inner blocks use
/// [md]; cards use [lg]; hero containers use [xl]. Buttons, chips and the
/// navigation bar are fully rounded ([full]).
class Radii {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 20.0;
  static const lg = 28.0;
  static const xl = 32.0;
  static const full = 999.0;
}

/// Motion durations (functional: selection, expand/collapse, theme change).
class Motion {
  static const emphasized = Curves.easeOutCubic;
  static const emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 300);
  static const slow = Duration(milliseconds: 450);
}

/// Tabular figures for numbers that should align in columns.
const tabularFigures = [FontFeature.tabularFigures()];
