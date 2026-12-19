import 'package:material_ui/material_ui.dart';

part 'tokens_scale.dart';

/// Design tokens for Alaa Studio Pro v5.
///
/// Single source of truth for colors, spacing, radii, shadows, durations
/// and curves. Everything visual in the app should read from here (directly
/// or through [AppColors] / `context.palette`) instead of hard-coding
/// values, so the dark OLED identity and the light alternative stay in sync.

/// User-selectable appearance mode (v5: AMOLED is the fourth option).
///
/// The declaration order is the persisted contract: `themeModeIndex` in
/// shared_preferences already stores 0 = dark, 1 = light, 2 = system, so
/// [amoled] MUST stay last (index 3) or saved choices would change meaning.
enum AppThemeMode { dark, light, system, amoled }

extension AppThemeModeX on AppThemeMode {
  /// Arabic label for Settings chips.
  String get label => switch (this) {
    AppThemeMode.dark => 'داكن',
    AppThemeMode.light => 'فاتح',
    AppThemeMode.system => 'حسب النظام',
    AppThemeMode.amoled => 'أسود AMOLED',
  };

  /// Tolerant decode of the stored index: anything unknown (older build,
  /// corrupted prefs, a future mode read by this build) falls back to the
  /// dark identity instead of crashing.
  static AppThemeMode fromIndex(int? index) =>
      (index != null && index >= 0 && index < AppThemeMode.values.length)
      ? AppThemeMode.values[index]
      : AppThemeMode.dark;

  bool get isAmoled => this == AppThemeMode.amoled;

  /// Effective brightness: AMOLED is always dark, [system] follows the OS.
  Brightness brightnessFor(Brightness platform) => switch (this) {
    AppThemeMode.light => Brightness.light,
    AppThemeMode.system => platform,
    AppThemeMode.dark || AppThemeMode.amoled => Brightness.dark,
  };

  /// Effective palette for this mode on a device with [platform] brightness.
  AppPalette paletteFor(Brightness platform) => switch (this) {
    AppThemeMode.amoled => AppPalette.amoled,
    AppThemeMode.light => AppPalette.light,
    AppThemeMode.dark => AppPalette.dark,
    AppThemeMode.system => AppPalette.ofBrightness(platform),
  };
}

/// One complete color palette (dark OLED or light).
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.bg,
    required this.bg2,
    required this.surface,
    required this.card,
    required this.stroke,
    required this.text,
    required this.muted,
    required this.gold,
    required this.glassHighlight,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    this.isAmoled = false,
  });

  final Brightness brightness;

  /// True only for the true-black AMOLED palette (bg is pure #000000 so
  /// OLED pixels switch fully off). Glass/shadow recipes read this.
  final bool isAmoled;

  /// Deepest background (near-black on OLED dark).
  final Color bg;

  /// Raised background: sheets, bars, gradient partner of [bg].
  final Color bg2;

  /// Input fields and quiet containers.
  final Color surface;

  /// Card fill (before glass translucency is applied).
  final Color card;

  /// Hairline borders and dividers.
  final Color stroke;

  /// Primary text.
  final Color text;

  /// Secondary text and quiet icons.
  final Color muted;

  /// Brand gold, contrast-adjusted per brightness.
  /// The raw brand value is [AppColors.goldBright] (`#F5C86B`).
  final Color gold;

  /// Top-edge sheen color used by glass surfaces.
  final Color glassHighlight;

  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  bool get isDark => brightness == Brightness.dark;
  bool get isLight => brightness == Brightness.light;

  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF05070F),
    bg2: Color(0xFF0B0F1F),
    surface: Color(0xFF121830),
    card: Color(0xFF161E3D),
    stroke: Color(0xFF2A3358),
    text: Color(0xFFF4F6FF),
    muted: Color(0xFF9AA6CC),
    gold: Color(0xFFF5C86B),
    glassHighlight: Color(0xFFFFFFFF),
    success: Color(0xFF2ED573),
    warning: Color(0xFFFFB020),
    error: Color(0xFFFF6B6B),
    info: Color(0xFF00D4FF),
  );

  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF1F3FA),
    bg2: Color(0xFFE6EAF6),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    stroke: Color(0xFFD5DBEE),
    text: Color(0xFF141A33),
    muted: Color(0xFF5B6785),
    gold: Color(0xFFB97F16),
    glassHighlight: Color(0xFFFFFFFF),
    success: Color(0xFF12805C),
    warning: Color(0xFFB26A00),
    error: Color(0xFFD32F2F),
    info: Color(0xFF0277BD),
  );

  /// True-black AMOLED palette: backgrounds are pure #000000, surfaces are
  /// only a hair above black so cards still read as layers, and borders do
  /// the separating work that shadows do on the navy dark palette.
  static const AppPalette amoled = AppPalette(
    brightness: Brightness.dark,
    isAmoled: true,
    bg: Color(0xFF000000),
    bg2: Color(0xFF000000),
    surface: Color(0xFF0A0A0C),
    card: Color(0xFF101013),
    stroke: Color(0xFF2B2B31),
    text: Color(0xFFF7F7FA),
    muted: Color(0xFFA9A9B6),
    gold: Color(0xFFF5C86B),
    glassHighlight: Color(0xFFFFFFFF),
    success: Color(0xFF2ED573),
    warning: Color(0xFFFFB020),
    error: Color(0xFFFF6B6B),
    info: Color(0xFF00D4FF),
  );

  static AppPalette ofBrightness(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;

  /// Palette for an [AppThemeMode]; [platform] only matters for system.
  static AppPalette ofMode(AppThemeMode mode, Brightness platform) =>
      mode.paletteFor(platform);

  static AppPalette lerp(AppPalette a, AppPalette b, double t) {
    Color c(Color x, Color y) => Color.lerp(x, y, t) ?? x;
    return AppPalette(
      brightness: t < 0.5 ? a.brightness : b.brightness,
      bg: c(a.bg, b.bg),
      bg2: c(a.bg2, b.bg2),
      surface: c(a.surface, b.surface),
      card: c(a.card, b.card),
      stroke: c(a.stroke, b.stroke),
      text: c(a.text, b.text),
      muted: c(a.muted, b.muted),
      gold: c(a.gold, b.gold),
      glassHighlight: c(a.glassHighlight, b.glassHighlight),
      success: c(a.success, b.success),
      warning: c(a.warning, b.warning),
      error: c(a.error, b.error),
      info: c(a.info, b.info),
      isAmoled: t < 0.5 ? a.isAmoled : b.isAmoled,
    );
  }
}

/// Legacy static color access used across the existing screens.
///
/// [light] is set by the app root before building the tree (dark is the
/// default identity; light is a fully polished alternative). New code
/// should prefer `context.palette`, which follows the ambient [Theme] and
/// therefore also works inside previews of the opposite brightness.
class AppColors {
  AppColors._();

  static bool light = false;

  /// True-black AMOLED override (v5). Wins over [light] when set; the app
  /// root should set both through [applyMode] before building the tree.
  static bool amoled = false;

  /// Raw brand gold `#F5C86B`, identical in both brightnesses.
  static const Color goldBright = Color(0xFFF5C86B);

  /// Syncs the legacy static flags from the chosen [mode]. Call this in
  /// `app.dart` where `AppColors.light = ...` used to be assigned, so every
  /// existing `AppColors.*` reader follows AMOLED with no other edits.
  static void applyMode(AppThemeMode mode, Brightness platform) {
    amoled = mode.isAmoled;
    light = mode.brightnessFor(platform) == Brightness.light;
  }

  static AppPalette get palette => amoled
      ? AppPalette.amoled
      : light
      ? AppPalette.light
      : AppPalette.dark;

  static Color get bg => palette.bg;
  static Color get bg2 => palette.bg2;
  static Color get surface => palette.surface;
  static Color get card => palette.card;
  static Color get stroke => palette.stroke;
  static Color get text => palette.text;
  static Color get muted => palette.muted;
  static Color get gold => palette.gold;
  static Color get success => palette.success;
  static Color get warning => palette.warning;
  static Color get error => palette.error;
  static Color get info => palette.info;
}

/// Accent themes the user can pick in Settings.
class AccentTheme {
  const AccentTheme(this.name, this.colors);
  final String name;
  final List<Color> colors;
}

/// Six accent themes (v5 added the last two).
///
/// BACKWARD COMPATIBILITY: the first four entries keep their exact order
/// and colors, because `accentIndex` is persisted as a bare int — a user
/// who picked «زمردي» (2) in v4 must still get «زمردي» in v5. New accents
/// are only ever APPENDED. Always read through [accentAt] (clamped) rather
/// than indexing directly, so a stored index from a newer build can never
/// crash an older one.
const List<AccentTheme> kAccentThemes = [
  AccentTheme('بنفسجي ملكي', [Color(0xFF7C4DFF), Color(0xFF00D4FF)]),
  AccentTheme('ذهبي فخم', [Color(0xFFF5A623), Color(0xFFF5C86B)]),
  AccentTheme('زمردي', [Color(0xFF00B894), Color(0xFF00D4FF)]),
  AccentTheme('وردي ليلي', [Color(0xFFFF4D8D), Color(0xFF7C4DFF)]),
  AccentTheme('أزرق محيطي', [Color(0xFF1565FF), Color(0xFF00D4FF)]),
  AccentTheme('أحمر ناري', [Color(0xFFFF1744), Color(0xFFFF9100)]),
];

/// Clamps any stored accent index into the valid range.
int normalizeAccentIndex(int index) => index.clamp(0, kAccentThemes.length - 1);

/// The accent for a stored [index], never throws.
AccentTheme accentAt(int index) => kAccentThemes[normalizeAccentIndex(index)];

/// 8-point spacing scale.
