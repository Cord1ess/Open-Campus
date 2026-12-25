import 'dart:math' as math;

import 'package:flutter/material.dart';

/// What a badge, note or status says.
enum StatusTone { neutral, accent, info, success, warning, danger }

/// One colour in the ways it is used, each with the text drawn on it.
///
/// Dark orange is brown and dark yellow is mud, so the dark theme never dims a
/// colour to fill something with it: what is small is as bright as its text is
/// dark, and what is large is grey with the colour in its text.
class ToneColors {
  /// Fills something small: a badge, a tile, a class on a calendar.
  final Color container;
  final Color onContainer;

  /// Fills something large: the main card of a page, a note.
  final Color card;
  final Color onCard;

  /// Text, or a thin mark, on a card.
  final Color ink;
  const ToneColors({
    required this.container,
    required this.onContainer,
    required this.card,
    required this.onCard,
    required this.ink,
  });

  static ToneColors lerp(ToneColors a, ToneColors b, double t) => ToneColors(
        container: Color.lerp(a.container, b.container, t)!,
        onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
        card: Color.lerp(a.card, b.card, t)!,
        onCard: Color.lerp(a.onCard, b.onCard, t)!,
        ink: Color.lerp(a.ink, b.ink, t)!,
      );
}

/// What the colour scheme has no role for. In this app colour always means
/// something: primary is you, now, and the main action; tertiary is other people
/// (teachers); red needs attention; anything else tells courses apart.
class AppPalette extends ThemeExtension<AppPalette> {
  /// The page behind the cards.
  final Color canvas;
  final Map<StatusTone, ToneColors> tones;

  /// One per course; see `courseColor`.
  final List<ToneColors> courses;

  const AppPalette(
      {required this.canvas, required this.tones, required this.courses});

  ToneColors tone(StatusTone t) => tones[t]!;

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      tones: {
        for (final k in StatusTone.values)
          k: ToneColors.lerp(tone(k), other.tone(k), t),
      },
      courses: [
        for (var i = 0; i < math.min(courses.length, other.courses.length); i++)
          ToneColors.lerp(courses[i], other.courses[i], t),
      ],
    );
  }
}

/// Short access to the theme.
extension ThemeX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
  ColorScheme get scheme => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

/// WCAG contrast ratio between two colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Near-black or white, whichever reads better on [fill].
Color onColor(Color fill) {
  const dark = Color(0xFF1B1611);
  return contrastRatio(dark, fill) >= contrastRatio(Colors.white, fill)
      ? dark
      : Colors.white;
}
