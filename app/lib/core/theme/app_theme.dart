import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_color_utilities/hct/hct.dart';

import 'palette.dart';
import 'tokens.dart';

export 'palette.dart';
export 'tokens.dart';

/// A transparent system-bar overlay whose icon brightness follows the APP theme
/// ([isDark]), not the OS setting, so the status/navigation bars show the app's
/// own background behind them.
SystemUiOverlayStyle appBarOverlayStyle(bool isDark) => SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );

/// A colour by hue, chroma and tone (0 black to 100 white). Two tones 50 or more
/// apart are always readable on each other, whatever the hue.
Color _hct(double hue, double chroma, double tone) =>
    Color(Hct.from(hue % 360, chroma, tone).toInt());

class AppTheme {
  static const fontFamily = 'Google Sans Flex';

  /// Glyphs missing from [fontFamily]: ৳ → ●.
  static const fontFamilyFallback = ['Open Campus Symbols'];

  static ThemeData light({Color seed = AppColors.seed}) =>
      _build(seed, dark: false, black: false);
  static ThemeData dark({Color seed = AppColors.seed, bool black = false}) =>
      _build(seed, dark: true, black: black);

  /// Hues for telling courses apart, the most different ones first. They stay
  /// clear of the brand's orange and blue, which mean something else.
  static const _courseHues = [150, 300, 90, 0, 188, 272, 122, 330];

  static ThemeData _build(Color seed,
      {required bool dark, required bool black}) {
    final source = Hct.fromInt(seed.toARGB32());
    final hue = source.hue;
    final other = seed.toARGB32() == AppColors.seed.toARGB32()
        ? Hct.fromInt(AppColors.blue.toARGB32()).hue
        : hue + 60;

    // Surfaces are grey, so that colour is left to what has a meaning: with a
    // breath of the seed's hue in the light, and a cool one in the dark, where
    // a warm grey looks brown.
    Color neutral(double light, double onDark, [double? onBlack]) {
      final tone = dark ? (black ? onBlack ?? onDark : onDark) : light;
      return Color.lerp(
          _hct(hue, 0, tone), _hct(dark ? 265 : hue, 4, tone), 0.3)!;
    }

    ToneColors tone(double hue, double chroma,
        {double ink = 80, bool vivid = false}) {
      final soft = chroma * 0.65;
      if (dark) {
        return ToneColors(
          container:
              vivid ? _hct(hue, chroma, 74) : _hct(hue, chroma * 0.8, 81),
          onContainer: _hct(hue, soft, 12),
          card: neutral(0, 19, 15),
          onCard: _hct(hue, soft, 90),
          ink: _hct(hue, chroma, ink),
        );
      }
      final container = _hct(hue, soft, 90);
      final onContainer = _hct(hue, soft, 18);
      return ToneColors(
        container: container,
        onContainer: onContainer,
        card: container,
        onCard: onContainer,
        ink: _hct(hue, chroma, 40),
      );
    }

    final accent = tone(hue, math.max(source.chroma, 48), ink: 76, vivid: true);
    final people = tone(other, 44);
    final danger = tone(25, 76, ink: 70);
    final primary =
        dark ? _hct(hue, source.chroma, math.max(source.tone, 66)) : seed;

    final scheme = ColorScheme(
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: primary,
      onPrimary: onColor(primary),
      primaryContainer: accent.container,
      onPrimaryContainer: accent.onContainer,
      secondary: neutral(40, 80),
      onSecondary: neutral(100, 20),
      // Whatever is selected.
      secondaryContainer: dark ? neutral(0, 30, 26) : _hct(hue, 10, 89),
      onSecondaryContainer: neutral(11, 96),
      tertiary: people.ink,
      onTertiary: _hct(other, 44, dark ? 15 : 100),
      tertiaryContainer: people.container,
      onTertiaryContainer: people.onContainer,
      error: danger.ink,
      onError: _hct(25, 76, dark ? 15 : 100),
      errorContainer: danger.container,
      onErrorContainer: danger.onContainer,
      surface: neutral(100, 11, 8),
      onSurface: neutral(11, 92),
      onSurfaceVariant: neutral(41, 72),
      surfaceContainerLowest: neutral(100, 4, 0),
      surfaceContainerLow: neutral(97.5, 14, 11),
      surfaceContainer: neutral(94.5, 16, 13),
      surfaceContainerHigh: neutral(92, 20, 17),
      surfaceContainerHighest: neutral(89, 25, 22),
      outline: neutral(60, 50),
      outlineVariant: neutral(88, 26, 22),
      inverseSurface: neutral(16, 92),
      onInverseSurface: neutral(96, 12),
      inversePrimary: _hct(hue, source.chroma, dark ? 40 : 80),
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    final palette = AppPalette(
      canvas: neutral(95.5, 5, 0),
      tones: {
        StatusTone.neutral: ToneColors(
            container: neutral(90, 32, 28),
            onContainer: scheme.onSurface,
            card: scheme.surfaceContainerHigh,
            onCard: scheme.onSurface,
            ink: scheme.onSurfaceVariant),
        StatusTone.accent: accent,
        StatusTone.info: people,
        StatusTone.success: tone(150, 44),
        StatusTone.warning: tone(82, 56),
        StatusTone.danger: danger,
      },
      courses: [
        // Yellow needs more colour than the others not to look like sand.
        for (final h in _courseHues) tone(h.toDouble(), h == 90 ? 56 : 40),
      ],
    );
    return _components(scheme, palette, _typography(scheme));
  }

  /// Round at rest, squarer while pressed: the button's shape is its feedback.
  static final _buttonShape = WidgetStateProperty.resolveWith<OutlinedBorder>(
      (states) => states.contains(WidgetState.pressed)
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.md))
          : const StadiumBorder());

  static ThemeData _components(
      ColorScheme scheme, AppPalette p, TextTheme text) {
    final ink = p.tone(StatusTone.accent).ink;
    final buttonText = text.labelLarge;
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20);

    ButtonStyle morph(ButtonStyle style) => style.copyWith(shape: _buttonShape);
    RoundedRectangleBorder rounded(double r) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
    // Filled, so that the label stays inside.
    UnderlineInputBorder field(Color c, double w) => UnderlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.canvas,
      canvasColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      extensions: [p],
      textTheme: text,
      primaryTextTheme: text,
      iconTheme: IconThemeData(color: scheme.onSurface, size: 24),
      dividerTheme: DividerThemeData(
          color: scheme.outlineVariant, thickness: 1, space: 1),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: p.canvas,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: morph(FilledButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: buttonPadding,
          textStyle: buttonText,
        )),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: morph(OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: buttonPadding,
          side: BorderSide(color: scheme.outlineVariant),
          foregroundColor: scheme.onSurface,
          textStyle: buttonText,
        )),
      ),
      textButtonTheme: TextButtonThemeData(
        style: morph(TextButton.styleFrom(
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          foregroundColor: ink,
          textStyle: buttonText,
        )),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: morph(IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: scheme.onSurface,
        )),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: rounded(Radii.lg),
        extendedTextStyle: buttonText,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: Spacing.lg, vertical: 10),
        border: field(scheme.outline, 0),
        enabledBorder: field(scheme.outline, 0),
        disabledBorder: field(scheme.outline, 0),
        focusedBorder: field(ink, 2),
        errorBorder: field(scheme.error, 1),
        focusedErrorBorder: field(scheme.error, 2),
        labelStyle: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        floatingLabelStyle:
            text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        hintStyle: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        helperStyle: text.bodySmall,
        errorStyle: text.bodySmall?.copyWith(color: scheme.error),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: scheme.secondaryContainer,
        side: WidgetStateBorderSide.resolveWith((s) => BorderSide(
            color: s.contains(WidgetState.selected)
                ? Colors.transparent
                : scheme.outlineVariant)),
        shape: rounded(Radii.sm),
        labelStyle: text.labelLarge,
        secondaryLabelStyle:
            text.labelLarge?.copyWith(color: scheme.onSecondaryContainer),
        checkmarkColor: scheme.onSecondaryContainer,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.outline),
      ),
      // The thick track and bar handle of Material 3 Expressive.
      // ignore: deprecated_member_use
      sliderTheme: SliderThemeData(
        // ignore: deprecated_member_use
        year2023: false,
        inactiveTrackColor: scheme.secondaryContainer,
        valueIndicatorColor: scheme.inverseSurface,
        valueIndicatorTextStyle:
            text.labelLarge?.copyWith(color: scheme.onInverseSurface),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle:
            text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
        shape: rounded(Radii.md),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        elevation: 0,
        shape: rounded(Radii.xl),
        titleTextStyle: text.headlineSmall,
        contentTextStyle:
            text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        shape: const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(Radii.xl))),
        constraints: const BoxConstraints(maxWidth: 640),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(textStyle: text.bodyLarge),
    );
  }

  /// The Material type scale in Google Sans Flex, with the heavier *emphasized*
  /// weights for figures, headlines and titles.
  static TextTheme _typography(ColorScheme scheme) {
    TextStyle s(double size, FontWeight w, double lineHeight,
            {double spacing = 0, Color? color}) =>
        TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontSize: size,
          fontWeight: w,
          height: lineHeight / size,
          letterSpacing: spacing,
          color: color ?? scheme.onSurface,
        );
    return TextTheme(
      displayLarge: s(57, FontWeight.w700, 64, spacing: -1.4),
      displayMedium: s(45, FontWeight.w700, 52, spacing: -1),
      displaySmall: s(36, FontWeight.w700, 44, spacing: -0.7),
      headlineLarge: s(32, FontWeight.w600, 40, spacing: -0.5),
      headlineMedium: s(28, FontWeight.w600, 36, spacing: -0.4),
      headlineSmall: s(24, FontWeight.w600, 32, spacing: -0.3),
      titleLarge: s(20, FontWeight.w600, 26, spacing: -0.2),
      titleMedium: s(16, FontWeight.w600, 24),
      titleSmall: s(14, FontWeight.w600, 20),
      bodyLarge: s(16, FontWeight.w400, 24),
      bodyMedium: s(14, FontWeight.w400, 20),
      bodySmall: s(13, FontWeight.w400, 18, color: scheme.onSurfaceVariant),
      labelLarge: s(14, FontWeight.w600, 20),
      labelMedium: s(12.5, FontWeight.w500, 16),
      labelSmall: s(11, FontWeight.w500, 14),
    );
  }
}
