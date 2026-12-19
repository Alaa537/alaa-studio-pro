import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../core/catalog.dart';
import 'tokens.dart';

export 'tokens.dart';

/// Luxurious design system: deep OLED navy base, real glass cards and a
/// per-studio accent gradient. Tokens live in `tokens.dart` and are
/// re-exported here, so existing imports of this file keep working
/// ([AppColors], [kAccentThemes], [AccentTheme], …).

/// Per-studio gradient (PDF warm, Video violet, Image teal).
List<Color> studioGradient(StudioTab tab) => switch (tab) {
  StudioTab.pdf => const [Color(0xFFFF5E3A), Color(0xFFFF9F43)],
  StudioTab.video => const [Color(0xFF7C4DFF), Color(0xFFB388FF)],
  StudioTab.image => const [Color(0xFF00B894), Color(0xFF00D4FF)],
  StudioTab.home => const [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
  StudioTab.developer => const [Color(0xFFF5A623), Color(0xFFF5C86B)],
};

IconData studioIcon(StudioTab tab) => switch (tab) {
  StudioTab.home => Icons.home_rounded,
  StudioTab.pdf => Icons.picture_as_pdf_rounded,
  StudioTab.video => Icons.movie_rounded,
  StudioTab.image => Icons.photo_rounded,
  StudioTab.developer => Icons.code_rounded,
};

String studioTitle(StudioTab tab) => switch (tab) {
  StudioTab.home => 'Alaa Studio Pro',
  StudioTab.pdf => 'استوديو PDF',
  StudioTab.video => 'استوديو الفيديو',
  StudioTab.image => 'استوديو الصور',
  StudioTab.developer => 'المطور',
};

/// Builds the theme for a stored [accentIndex] (clamped via [accentAt], so
/// v4 values 0–3 keep their meaning and v5 values 4–5 are the new accents).
///
/// Pass [amoled] (with dark [brightness]) for the true-black palette, or
/// prefer [buildAppThemeForMode] which resolves mode + platform brightness.
ThemeData buildAppTheme(
  int accentIndex, {
  Brightness brightness = Brightness.dark,
  bool amoled = false,
}) {
  final accent = accentAt(accentIndex);
  // Palette follows the requested brightness (not the global AppColors
  // flag) so the inactive theme is also built with correct colors.
  final palette = amoled && brightness == Brightness.dark
      ? AppPalette.amoled
      : AppPalette.ofBrightness(brightness);
  final mode = palette.isAmoled
      ? AppThemeMode.amoled
      : brightness == Brightness.light
      ? AppThemeMode.light
      : AppThemeMode.dark;
  final scheme = brightness == Brightness.dark
      ? ColorScheme.dark(
          primary: accent.colors.first,
          secondary: accent.colors.last,
          surface: palette.surface,
          onSurface: palette.text,
          error: palette.error,
        )
      : ColorScheme.light(
          primary: accent.colors.first,
          secondary: accent.colors.last,
          surface: palette.surface,
          onSurface: palette.text,
          error: palette.error,
        );
  const font = 'Tajawal';
  const fallback = ['Noto Color Emoji', 'Noto Sans Math', 'sans-serif'];
  TextStyle ts(double size, FontWeight w, [Color? c]) => TextStyle(
    fontFamily: font,
    fontFamilyFallback: fallback,
    fontSize: size,
    fontWeight: w,
    color: c ?? palette.text,
    height: 1.35,
  );
  final controlShape = RoundedRectangleBorder(
    borderRadius: AppRadius.controlAll,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.bg,
    fontFamily: font,
    extensions: [
      StudioTheme(palette: palette, accentColors: accent.colors, mode: mode),
    ],
    // Material ripple everywhere, tinted with the accent (v5 polish).
    splashFactory: InkRipple.splashFactory,
    splashColor: accent.colors.first.withValues(alpha: 0.18),
    highlightColor: accent.colors.first.withValues(alpha: 0.08),
    textTheme: TextTheme(
      displaySmall: ts(AppType.display, FontWeight.w800),
      headlineMedium: ts(AppType.headline, FontWeight.w800),
      headlineSmall: ts(22, FontWeight.w800),
      titleLarge: ts(AppType.titleLarge, FontWeight.w700),
      titleMedium: ts(AppType.titleMedium, FontWeight.w700),
      titleSmall: ts(AppType.titleSmall, FontWeight.w700),
      bodyLarge: ts(AppType.bodyLarge, FontWeight.w500),
      bodyMedium: ts(AppType.bodyMedium, FontWeight.w500),
      bodySmall: ts(AppType.bodySmall, FontWeight.w500, palette.muted),
      labelLarge: ts(AppType.labelLarge, FontWeight.w700),
      labelMedium: ts(AppType.labelMedium, FontWeight.w700),
      labelSmall: ts(AppType.labelSmall, FontWeight.w700, palette.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontFamilyFallback: fallback,
        fontSize: 21,
        fontWeight: FontWeight.w800,
        color: palette.text,
      ),
      iconTheme: IconThemeData(color: palette.text),
    ),
    iconTheme: IconThemeData(color: palette.text),
    cardTheme: CardThemeData(
      color: palette.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.cardAll,
        side: BorderSide(color: palette.stroke),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surface,
      hintStyle: ts(14.5, FontWeight.w500, palette.muted),
      labelStyle: ts(14.5, FontWeight.w600, palette.muted),
      border: OutlineInputBorder(
        borderRadius: AppRadius.controlAll,
        borderSide: BorderSide(color: palette.stroke),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.controlAll,
        borderSide: BorderSide(color: palette.stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.controlAll,
        borderSide: BorderSide(color: accent.colors.first, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 14,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent.colors.first,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: controlShape,
        textStyle: ts(AppType.labelLarge, FontWeight.w800, Colors.white),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        minimumSize: const Size(0, 52),
        shape: controlShape,
        side: BorderSide(color: palette.stroke),
        textStyle: ts(AppType.labelLarge, FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent.colors.last,
        shape: controlShape,
        textStyle: ts(AppType.labelLarge, FontWeight.w700),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent.colors.first,
      thumbColor: accent.colors.last,
      inactiveTrackColor: palette.stroke,
      overlayColor: accent.colors.first.withValues(alpha: 0.18),
      trackHeight: 5,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? accent.colors.first
            : palette.stroke,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? accent.colors.first : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.surface,
      selectedColor: accent.colors.first.withValues(alpha: 0.28),
      side: BorderSide(color: palette.stroke),
      labelStyle: ts(13.5, FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: palette.muted,
      textColor: palette.text,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.card,
      contentTextStyle: ts(14.5, FontWeight.w600),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.bg2,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.bg2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: ts(19, FontWeight.w800),
      contentTextStyle: ts(15, FontWeight.w500),
    ),
    dividerTheme: DividerThemeData(color: palette.stroke, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent.colors.last,
      linearTrackColor: palette.stroke.withValues(alpha: 0.55),
      circularTrackColor: palette.stroke.withValues(alpha: 0.55),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent.colors.first,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.bg2,
      indicatorColor: accent.colors.first.withValues(alpha: 0.22),
      labelTextStyle: WidgetStatePropertyAll(
        ts(12, FontWeight.w700, palette.muted),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.stroke),
      ),
      textStyle: ts(12.5, FontWeight.w600),
    ),
  );
}

/// Theme for an [AppThemeMode] (dark / light / system / AMOLED).
///
/// Coordinator wiring in `app.dart`: resolve
/// `final mode = AppThemeModeX.fromIndex(modeIndex);`
/// `AppColors.applyMode(mode, platformBrightness);` then
/// `theme: buildAppThemeForMode(accent, mode, platformBrightness)` and the
/// same for `darkTheme`, with `themeMode: ThemeMode.dark` when
/// `mode.isAmoled` (AMOLED must not fall back to the light theme).
ThemeData buildAppThemeForMode(
  int accentIndex,
  AppThemeMode mode,
  Brightness platformBrightness,
) {
  return buildAppTheme(
    accentIndex,
    brightness: mode.brightnessFor(platformBrightness),
    amoled: mode.isAmoled,
  );
}

/// Edge-to-edge system bars (Android 15 enforces edge-to-edge for
/// targetSdk 35+; there is no opt-in flag, only an opt-out we deliberately
/// do NOT set). Bars are fully transparent so the aurora/AMOLED background
/// flows under them; icon brightness follows the palette. The shell must
/// still pad content with SafeArea / MediaQuery.viewPadding — see the
/// bigapp adaptive helpers. Use in `app.dart` builder and `main.dart`
/// instead of the hand-built overlay style.
SystemUiOverlayStyle systemUiOverlayStyleFor(AppPalette palette) {
  final icons = palette.isLight ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: palette.isLight ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarContrastEnforced: false,
  );
}
