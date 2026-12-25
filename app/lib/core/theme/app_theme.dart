import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

class AppTheme {
  static const fontFamily = 'Google Sans Flex';

  /// Glyphs missing from [fontFamily]: ৳ → ●.
  static const fontFamilyFallback = ['Open Campus Symbols'];

  static ThemeData light({Color seed = AppColors.seed}) =>
      _build(Brightness.light, seed: seed);
  static ThemeData dark({Color seed = AppColors.seed, bool black = false}) =>
      _build(Brightness.dark, seed: seed, black: black);

  static const _inkDark = Color(0xFF15161A);

  static Map<Hue, Color> _containers(Brightness b) => b == Brightness.light
      ? const {
          Hue.lavender: Color(0xFFCDBDFF),
          Hue.peach: Color(0xFFFFC688),
          Hue.sky: Color(0xFFAAD5FF),
          Hue.mint: Color(0xFFBDEBC5),
          Hue.pink: Color(0xFFF7BCEC),
          Hue.lemon: Color(0xFFFFE08A),
          Hue.aqua: Color(0xFFA5E4F1),
          Hue.rose: Color(0xFFFFC1BB),
        }
      : const {
          Hue.lavender: Color(0xFFB4A2F2),
          Hue.peach: Color(0xFFF2AE66),
          Hue.sky: Color(0xFF8EC0F2),
          Hue.mint: Color(0xFF9CD6A9),
          Hue.pink: Color(0xFFE39FD8),
          Hue.lemon: Color(0xFFEDCB66),
          Hue.aqua: Color(0xFF82CFE0),
          Hue.rose: Color(0xFFF0A49C),
        };

  static ColorScheme _neutralScheme(Brightness b, {bool black = false}) {
    if (b == Brightness.light) {
      return const ColorScheme.light().copyWith(
        surface: Colors.white,
        onSurface: _inkDark,
        onSurfaceVariant: const Color(0xFF5F6168),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xFFF8F8FA),
        surfaceContainer: const Color(0xFFF1F1F5),
        surfaceContainerHigh: const Color(0xFFEBEBF0),
        surfaceContainerHighest: const Color(0xFFE3E3EA),
        outline: const Color(0xFFC9CAD2),
        outlineVariant: const Color(0xFFE8E8EE),
        inverseSurface: _inkDark,
        onInverseSurface: const Color(0xFFF4F4F7),
        surfaceTint: Colors.transparent,
        scrim: Colors.black,
      );
    }
    var s = const ColorScheme.dark().copyWith(
      surface: const Color(0xFF1A1B20),
      onSurface: const Color(0xFFF0F0F4),
      onSurfaceVariant: const Color(0xFFA4A6B0),
      surfaceContainerLowest: const Color(0xFF0F1013),
      surfaceContainerLow: const Color(0xFF1F2026),
      surfaceContainer: const Color(0xFF24252C),
      surfaceContainerHigh: const Color(0xFF2B2C34),
      surfaceContainerHighest: const Color(0xFF34363F),
      outline: const Color(0xFF4A4C57),
      outlineVariant: const Color(0xFF2E3038),
      inverseSurface: const Color(0xFFF0F0F4),
      onInverseSurface: _inkDark,
      surfaceTint: Colors.transparent,
      scrim: Colors.black,
    );
    if (black) {
      s = s.copyWith(
        surface: const Color(0xFF111111),
        surfaceContainerLowest: const Color(0xFF000000),
        surfaceContainerLow: const Color(0xFF161616),
        surfaceContainer: const Color(0xFF1C1C1C),
        surfaceContainerHigh: const Color(0xFF242424),
        surfaceContainerHighest: const Color(0xFF2E2E2E),
        outline: const Color(0xFF3A3A3A),
        outlineVariant: const Color(0xFF262626),
      );
    }
    return s;
  }

  static Color _canvas(Brightness b, bool black) => b == Brightness.light
      ? const Color(0xFFF4F4F7)
      : (black ? const Color(0xFF000000) : const Color(0xFF111216));

  /// Accent fill and the peach/sky container pair for a seed. The brand seed
  /// keeps the logo's orange + blue; other seeds derive a fill and a soft
  /// container of their own hue (and a companion hue for "info").
  static (Color, Color, Color, Color) _accentsFor(Color seed, Brightness b) {
    final containers = _containers(b);
    if (seed.toARGB32() == AppColors.customSeed.toARGB32()) {
      return (
        AppColors.orange,
        AppColors.blue,
        containers[Hue.peach]!,
        containers[Hue.sky]!,
      );
    }
    final hsl = HSLColor.fromColor(seed);
    final fill = hsl.withLightness(hsl.lightness.clamp(0.45, 0.6)).toColor();
    final info = hsl.withHue((hsl.hue + 30) % 360).toColor();
    final light = b == Brightness.light;
    Color soft(HSLColor c) => c
        .withSaturation((c.saturation * 0.85).clamp(0.35, 0.9))
        .withLightness(light ? 0.80 : 0.68)
        .toColor();
    return (fill, info, soft(hsl), soft(HSLColor.fromColor(info)));
  }

  static ThemeData _build(Brightness brightness,
      {Color seed = AppColors.seed, bool black = false}) {
    final dark = brightness == Brightness.dark;
    var scheme = _neutralScheme(brightness, black: black);
    final canvas = _canvas(brightness, black);
    final (accent, info, accentContainer, infoContainer) =
        _accentsFor(seed, brightness);
    final containers = {
      ..._containers(brightness),
      Hue.peach: accentContainer,
      Hue.sky: infoContainer,
    };
    final surface = scheme.surface;

    final success = dark ? const Color(0xFF6FD08F) : const Color(0xFF17703A);
    final warning = dark ? const Color(0xFFF2C063) : const Color(0xFF8A5300);
    final danger = dark ? const Color(0xFFFF9C92) : const Color(0xFFC0392B);

    final ink = dark ? const Color(0xFFF0F0F4) : _inkDark;
    final p = AppPalette(
      accent: accent,
      onAccent: onColor(accent),
      accentInk: readableInk(accent, surface),
      infoInk: readableInk(info, surface),
      successInk: readableInk(success, surface),
      warningInk: readableInk(warning, surface),
      dangerInk: readableInk(danger, surface),
      ink: ink,
      onInk: onColor(ink),
      containers: containers,
      onContainer: _inkDark,
      canvas: canvas,
      series: [
        containers[Hue.peach]!,
        containers[Hue.sky]!,
        containers[Hue.lavender]!,
        containers[Hue.mint]!,
        containers[Hue.pink]!,
        containers[Hue.lemon]!,
        containers[Hue.aqua]!,
        containers[Hue.rose]!,
      ],
    );

    scheme = scheme.copyWith(
      primary: p.accent,
      onPrimary: p.onAccent,
      primaryContainer: p.container(Hue.peach),
      onPrimaryContainer: p.onContainer,
      secondary: info,
      onSecondary: onColor(info),
      secondaryContainer: p.container(Hue.sky),
      onSecondaryContainer: p.onContainer,
      tertiary: p.container(Hue.lavender),
      onTertiary: p.onContainer,
      tertiaryContainer: p.container(Hue.lavender),
      onTertiaryContainer: p.onContainer,
      error: p.dangerInk,
      onError: onColor(p.dangerInk),
      errorContainer: p.container(Hue.rose),
      onErrorContainer: p.onContainer,
      inversePrimary: p.container(Hue.peach),
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      splashFactory: InkSparkle.splashFactory,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      extensions: [p],
    );
    final text = _typography(scheme);

    const pill = StadiumBorder();
    const controlSize = Size(64, 48);
    final buttonText = text.labelLarge?.copyWith(fontWeight: FontWeight.w600);

    OutlineInputBorder inputBorder(Color c, [double w = 1.5]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide(color: c, width: w),
        );

    return base.copyWith(
      textTheme: text,
      primaryTextTheme: text,
      iconTheme: IconThemeData(color: scheme.onSurface, size: 22),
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
        backgroundColor: canvas,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        toolbarHeight: 64,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: scheme.onSurface, size: 22),
        actionsIconTheme: IconThemeData(color: scheme.onSurface, size: 22),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.ink,
        indicatorColor: p.onInk,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: p.ink,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(color: p.onInk, size: 22),
        unselectedIconTheme:
            IconThemeData(color: scheme.onSurfaceVariant, size: 22),
        selectedLabelTextStyle: text.labelLarge!
            .copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600),
        unselectedLabelTextStyle:
            text.labelLarge!.copyWith(color: scheme.onSurfaceVariant),
        useIndicator: true,
        minWidth: 88,
        minExtendedWidth: 232,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: controlSize,
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: controlSize,
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          shape: pill,
          side: BorderSide(color: scheme.outline, width: 1.2),
          foregroundColor: scheme.onSurface,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          shape: pill,
          foregroundColor: scheme.onSurface,
          textStyle: buttonText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: scheme.onSurface,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.ink,
        foregroundColor: p.onInk,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const StadiumBorder(),
        extendedTextStyle: buttonText,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg + 4, vertical: Spacing.lg),
        border: inputBorder(scheme.outlineVariant),
        enabledBorder: inputBorder(scheme.outlineVariant),
        disabledBorder: inputBorder(scheme.outlineVariant),
        focusedBorder: inputBorder(p.ink, 2),
        errorBorder: inputBorder(p.dangerInk),
        focusedErrorBorder: inputBorder(p.dangerInk, 2),
        labelStyle: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        floatingLabelStyle:
            text.labelLarge?.copyWith(color: scheme.onSurface),
        hintStyle: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        helperStyle: text.bodySmall,
        errorStyle: text.bodySmall?.copyWith(color: p.dangerInk),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: text.bodyLarge,
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.md))),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface,
        selectedColor: p.ink,
        disabledColor: scheme.surfaceContainer,
        side: BorderSide(color: scheme.outlineVariant, width: 1.2),
        shape: const StadiumBorder(),
        labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: text.labelLarge?.copyWith(color: p.onInk),
        checkmarkColor: p.onInk,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        showCheckmark: false,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.lg + 4),
        minVerticalPadding: 12,
        iconColor: scheme.onSurface,
        titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle: text.bodySmall,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? p.onInk : scheme.outline),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? p.ink
                : scheme.surfaceContainerHighest),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? p.ink : scheme.outline),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? p.ink : Colors.transparent),
        checkColor: WidgetStatePropertyAll(p.onInk),
        side: BorderSide(color: scheme.outline, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.ink,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: p.ink,
        overlayColor: p.ink.withValues(alpha: 0.10),
        valueIndicatorColor: p.ink,
        valueIndicatorTextStyle: text.labelMedium?.copyWith(color: p.onInk),
        trackHeight: 6,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
        linearTrackColor: scheme.surfaceContainerHigh,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 6,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: p.onInk),
        actionTextColor: p.container(Hue.peach),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md)),
        insetPadding: const EdgeInsets.all(Spacing.lg),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        titleTextStyle: text.titleLarge,
        contentTextStyle:
            text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        shape: const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(Radii.lg))),
        constraints: const BoxConstraints(maxWidth: 640),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.ink,
          borderRadius: BorderRadius.circular(Radii.xs),
        ),
        textStyle: text.labelMedium?.copyWith(color: p.onInk),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md)),
        textStyle: text.bodyMedium,
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: scheme.onSurface,
        collapsedIconColor: scheme.onSurfaceVariant,
        tilePadding: const EdgeInsets.symmetric(horizontal: Spacing.lg + 4),
      ),
    );
  }

  /// Type scale in Google Sans Flex (sharp). Strong weight contrast: ExtraBold
  /// display figures, Bold headlines, SemiBold titles, Regular body, Medium
  /// labels; large sizes are tightened.
  static TextTheme _typography(ColorScheme scheme) {
    TextStyle s(double size, FontWeight w, double height,
            {Color? color, double spacing = 0}) =>
        TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontSize: size,
          fontWeight: w,
          height: height,
          letterSpacing: spacing,
          color: color ?? scheme.onSurface,
        );
    return TextTheme(
      displayLarge: s(54, FontWeight.w800, 1.0, spacing: -1.6),
      displayMedium: s(44, FontWeight.w800, 1.05, spacing: -1.2),
      displaySmall: s(36, FontWeight.w800, 1.08, spacing: -0.9),
      headlineLarge: s(32, FontWeight.w700, 1.12, spacing: -0.7),
      headlineMedium: s(28, FontWeight.w700, 1.15, spacing: -0.5),
      headlineSmall: s(23, FontWeight.w700, 1.2, spacing: -0.3),
      titleLarge: s(20, FontWeight.w600, 1.25, spacing: -0.2),
      titleMedium: s(16.5, FontWeight.w600, 1.3, spacing: -0.1),
      titleSmall: s(14.5, FontWeight.w600, 1.3),
      bodyLarge: s(16, FontWeight.w400, 1.45),
      bodyMedium: s(14.5, FontWeight.w400, 1.45),
      bodySmall: s(12.5, FontWeight.w400, 1.4, color: scheme.onSurfaceVariant),
      labelLarge: s(14.5, FontWeight.w500, 1.3),
      labelMedium: s(12.5, FontWeight.w500, 1.3, spacing: 0.1),
      labelSmall: s(11.5, FontWeight.w600, 1.3, spacing: 0.3),
    );
  }
}
