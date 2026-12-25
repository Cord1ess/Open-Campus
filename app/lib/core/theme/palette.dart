import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Semantic tone of a badge / note / status / tile.
enum StatusTone { neutral, accent, info, success, warning, danger }

/// Decorative-but-meaningful colour containers, used to colour-code features
/// and to give each screen a focal block (Material 3 Expressive "mix
/// primary/secondary/tertiary containers to highlight the main takeaway").
enum Hue { lavender, peach, sky, mint, pink, lemon, aqua, rose }

/// The app's palette as a theme extension: every colour with meaning comes
/// from here.
class AppPalette extends ThemeExtension<AppPalette> {
  /// Accent fill (buttons, progress) and the readable text on it.
  final Color accent, onAccent;

  /// Contrast-safe text/icon colours on the page/card surface.
  final Color accentInk, infoInk, successInk, warningInk, dangerInk;

  /// Near-black ink for the navigation bar, selected chips and dark buttons,
  /// and the text drawn on it.
  final Color ink, onInk;

  /// The pastel container colours (by [Hue]) and the dark text drawn on them.
  final Map<Hue, Color> containers;
  final Color onContainer;

  /// Page canvas behind the white cards.
  final Color canvas;

  /// Chart / schedule series colours (pastel containers, dark text on top).
  final List<Color> series;

  const AppPalette({
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.infoInk,
    required this.successInk,
    required this.warningInk,
    required this.dangerInk,
    required this.ink,
    required this.onInk,
    required this.containers,
    required this.onContainer,
    required this.canvas,
    required this.series,
  });

  Color container(Hue h) => containers[h]!;

  /// The container hue that represents a semantic tone.
  static Hue hueFor(StatusTone tone) => switch (tone) {
        StatusTone.neutral => Hue.lavender,
        StatusTone.accent => Hue.peach,
        StatusTone.info => Hue.sky,
        StatusTone.success => Hue.mint,
        StatusTone.warning => Hue.lemon,
        StatusTone.danger => Hue.rose,
      };

  /// Readable text/icon colour for a [tone] on the card surface.
  Color inkFor(StatusTone tone, ColorScheme scheme) => switch (tone) {
        StatusTone.neutral => scheme.onSurfaceVariant,
        StatusTone.accent => accentInk,
        StatusTone.info => infoInk,
        StatusTone.success => successInk,
        StatusTone.warning => warningInk,
        StatusTone.danger => dangerInk,
      };

  /// Pastel background for a [tone].
  Color tintFor(StatusTone tone, ColorScheme scheme) =>
      tone == StatusTone.neutral
          ? scheme.surfaceContainerHigh
          : container(hueFor(tone));

  /// Solid fill for a [tone] (progress bars, dots).
  Color fillFor(StatusTone tone, ColorScheme scheme) => switch (tone) {
        StatusTone.neutral => scheme.onSurfaceVariant,
        StatusTone.accent => accent,
        _ => inkFor(tone, scheme),
      };

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentInk: l(accentInk, other.accentInk),
      infoInk: l(infoInk, other.infoInk),
      successInk: l(successInk, other.successInk),
      warningInk: l(warningInk, other.warningInk),
      dangerInk: l(dangerInk, other.dangerInk),
      ink: l(ink, other.ink),
      onInk: l(onInk, other.onInk),
      containers: {
        for (final h in Hue.values) h: l(containers[h]!, other.containers[h]!),
      },
      onContainer: l(onContainer, other.onContainer),
      canvas: l(canvas, other.canvas),
      series: [
        for (var i = 0; i < math.min(series.length, other.series.length); i++)
          l(series[i], other.series[i]),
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

/// Near-black or white — whichever reads better on [fill].
Color onColor(Color fill) {
  const dark = Color(0xFF15161A);
  return contrastRatio(dark, fill) >= contrastRatio(Colors.white, fill)
      ? dark
      : Colors.white;
}

/// Darken (on light surfaces) or lighten (on dark ones) [base] until it reaches
/// [min] contrast against [surface], keeping its hue.
Color readableInk(Color base, Color surface, {double min = 4.5}) {
  if (contrastRatio(base, surface) >= min) return base;
  final hsl = HSLColor.fromColor(base);
  final darken = surface.computeLuminance() > 0.5;
  var l = hsl.lightness;
  var c = base;
  for (var i = 0; i < 60 && contrastRatio(c, surface) < min; i++) {
    l = (darken ? l - 0.0125 : l + 0.0125).clamp(0.0, 1.0);
    c = hsl.withLightness(l).toColor();
  }
  return c;
}
