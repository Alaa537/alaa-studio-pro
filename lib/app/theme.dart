import 'package:material_ui/material_ui.dart';

import '../core/catalog.dart';

/// Luxurious dark design system: deep navy base, glassy cards and a
/// per-studio accent gradient. One language everywhere so the app feels
/// premium yet stays dead simple to use.
class AppColors {
  /// Set by the app root before building the tree (dark is the default
  /// identity; light is a fully polished alternative).
  static bool light = false;

  static Color get bg =>
      light ? const Color(0xFFF1F3FA) : const Color(0xFF0B0E1A);
  static Color get bg2 =>
      light ? const Color(0xFFE6EAF6) : const Color(0xFF12172B);
  static Color get surface =>
      light ? const Color(0xFFFFFFFF) : const Color(0xFF171D33);
  static Color get card =>
      light ? const Color(0xFFFFFFFF) : const Color(0xFF1B2240);
  static Color get stroke =>
      light ? const Color(0xFFD5DBEE) : const Color(0xFF2A3358);
  static Color get text =>
      light ? const Color(0xFF141A33) : const Color(0xFFF4F6FF);
  static Color get muted =>
      light ? const Color(0xFF5B6785) : const Color(0xFF9AA6CC);
  static Color get gold =>
      light ? const Color(0xFFB97F16) : const Color(0xFFF5C86B);
}

/// Accent themes the user can pick in Settings.
class AccentTheme {
  const AccentTheme(this.name, this.colors);
  final String name;
  final List<Color> colors;
}

const List<AccentTheme> kAccentThemes = [
  AccentTheme('بنفسجي ملكي', [Color(0xFF7C4DFF), Color(0xFF00D4FF)]),
  AccentTheme('ذهبي فخم', [Color(0xFFF5A623), Color(0xFFF5C86B)]),
  AccentTheme('زمردي', [Color(0xFF00B894), Color(0xFF00D4FF)]),
  AccentTheme('وردي ليلي', [Color(0xFFFF4D8D), Color(0xFF7C4DFF)]),
];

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

ThemeData buildAppTheme(
  int accentIndex, {
  Brightness brightness = Brightness.dark,
}) {
  final accent = kAccentThemes[accentIndex.clamp(0, kAccentThemes.length - 1)];
  final scheme = brightness == Brightness.dark
      ? ColorScheme.dark(
          primary: accent.colors.first,
          secondary: accent.colors.last,
          surface: AppColors.surface,
          onSurface: AppColors.text,
          error: const Color(0xFFFF6B6B),
        )
      : ColorScheme.light(
          primary: accent.colors.first,
          secondary: accent.colors.last,
          surface: AppColors.surface,
          onSurface: AppColors.text,
          error: const Color(0xFFD32F2F),
        );
  const font = 'Tajawal';
  TextStyle ts(double size, FontWeight w, [Color? c]) => TextStyle(
    fontFamily: font,
    fontFamilyFallback: const [
      'Noto Color Emoji',
      'Noto Sans Math',
      'sans-serif',
    ],
    fontSize: size,
    fontWeight: w,
    color: c ?? AppColors.text,
    height: 1.35,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: font,
    textTheme: TextTheme(
      displaySmall: ts(34, FontWeight.w800),
      headlineMedium: ts(26, FontWeight.w800),
      headlineSmall: ts(22, FontWeight.w800),
      titleLarge: ts(20, FontWeight.w700),
      titleMedium: ts(17, FontWeight.w700),
      titleSmall: ts(15, FontWeight.w700),
      bodyLarge: ts(16, FontWeight.w500),
      bodyMedium: ts(14.5, FontWeight.w500),
      bodySmall: ts(13, FontWeight.w500, AppColors.muted),
      labelLarge: ts(15, FontWeight.w700),
      labelMedium: ts(13, FontWeight.w700),
      labelSmall: ts(11.5, FontWeight.w700, AppColors.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontFamilyFallback: const [
          'Noto Color Emoji',
          'Noto Sans Math',
          'sans-serif',
        ],
        fontSize: 21,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
      iconTheme: IconThemeData(color: AppColors.text),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.stroke),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: ts(14.5, FontWeight.w500, AppColors.muted),
      labelStyle: ts(14.5, FontWeight.w600, AppColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.stroke),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: accent.colors.first, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent.colors.first,
      thumbColor: accent.colors.last,
      inactiveTrackColor: AppColors.stroke,
      overlayColor: accent.colors.first.withValues(alpha: 0.18),
      trackHeight: 5,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: accent.colors.first.withValues(alpha: 0.28),
      side: BorderSide(color: AppColors.stroke),
      labelStyle: ts(13.5, FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.card,
      contentTextStyle: ts(14.5, FontWeight.w600),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.bg2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.bg2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: ts(19, FontWeight.w800),
      contentTextStyle: ts(15, FontWeight.w500),
    ),
    dividerTheme: DividerThemeData(color: AppColors.stroke, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent.colors.last,
    ),
  );
}
