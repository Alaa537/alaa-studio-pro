part of 'tokens.dart';

/// Spacing/radius/motion/glass/shadow/gradient/type scale tokens
/// (split from tokens.dart in v5 to keep files under 400 lines).
class AppSpacing {
  AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
  static const double huge = 48;

  /// Default horizontal page padding.
  static const double page = 20;

  /// Default gap between cards in a list/grid.
  static const double gap = 12;
}

/// Corner radii: 16 controls, 20 cards, 28 sheets.
class AppRadius {
  AppRadius._();

  static const double small = 12;
  static const double control = 16;
  static const double card = 20;
  static const double sheet = 28;
  static const double pill = 999;

  static const BorderRadius smallAll = BorderRadius.all(Radius.circular(small));
  static const BorderRadius controlAll = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

/// Animation durations. Read through `Motion.of(context)` so the
/// reduce-motion setting is honored; these are the raw values.
class AppDurations {
  AppDurations._();

  static const Duration instant = Duration(milliseconds: 120);
  static const Duration fast = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 480);
  static const Duration page = Duration(milliseconds: 380);
  static const Duration entrance = Duration(milliseconds: 420);

  /// Delay added per item in staggered entrances.
  static const Duration staggerStep = Duration(milliseconds: 45);
}

/// Animation curves.
class AppCurves {
  AppCurves._();

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve decelerate = Curves.easeOutQuart;
  static const Curve spring = Curves.easeOutBack;
  static const Curve exit = Curves.easeInCubic;
}

/// Glass surface tokens.
class AppGlass {
  AppGlass._();

  /// Backdrop blur sigma for real glass cards (kept inside 14–20).
  static const double blurSigma = 16;
  static const double blurSigmaMin = 14;
  static const double blurSigmaMax = 20;

  /// Fill opacity of a blurred glass card over the aurora background.
  /// AMOLED uses a thinner fill so the true black shows through.
  static double fillAlpha(AppPalette palette) => palette.isAmoled
      ? 0.34
      : palette.isDark
      ? 0.48
      : 0.55;

  /// Fill opacity when blur is disabled (long lists, weak devices).
  static const double opaqueFillAlpha = 0.92;
}

/// Shadow recipes.
class AppShadows {
  AppShadows._();

  static List<BoxShadow> card(AppPalette palette) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: palette.isLight ? 0.08 : 0.38),
      blurRadius: 20,
      offset: const Offset(0, 10),
    ),
  ];

  static List<BoxShadow> soft(AppPalette palette) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: palette.isLight ? 0.06 : 0.28),
      blurRadius: 14,
      offset: const Offset(0, 6),
    ),
  ];

  /// Colored glow under gradient buttons and icons.
  static List<BoxShadow> glow(Color color, {double alpha = 0.45}) => [
    BoxShadow(
      color: color.withValues(alpha: alpha),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];
}

/// Shared gradients.
class AppGradients {
  AppGradients._();

  static const List<Color> gold = [Color(0xFFF5A623), Color(0xFFF5C86B)];

  /// Directional (RTL-aware) linear gradient from a color pair.
  static LinearGradient directional(List<Color> colors) => LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: colors,
  );

  /// Diagonal gradient used by icons and the logo mark.
  static LinearGradient diagonal(List<Color> colors) => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: colors,
  );
}

/// Type scale (sizes only; the Tajawal family is set by the theme).
class AppType {
  AppType._();

  static const double display = 34;
  static const double headline = 26;
  static const double titleLarge = 20;
  static const double titleMedium = 17;
  static const double titleSmall = 15;
  static const double bodyLarge = 16;
  static const double bodyMedium = 14.5;
  static const double bodySmall = 13;
  static const double labelLarge = 15;
  static const double labelMedium = 13;
  static const double labelSmall = 11.5;
}

/// Palette + accent carried by the [Theme], so widgets follow the ambient
/// brightness instead of the global [AppColors.light] flag.
class StudioTheme extends ThemeExtension<StudioTheme> {
  const StudioTheme({
    required this.palette,
    required this.accentColors,
    this.mode = AppThemeMode.dark,
  });

  final AppPalette palette;
  final List<Color> accentColors;

  /// The mode this theme was built for (lets widgets special-case AMOLED,
  /// e.g. skip the aurora orbs over true black).
  final AppThemeMode mode;

  bool get isAmoled => mode.isAmoled || palette.isAmoled;

  @override
  StudioTheme copyWith({
    AppPalette? palette,
    List<Color>? accentColors,
    AppThemeMode? mode,
  }) {
    return StudioTheme(
      palette: palette ?? this.palette,
      accentColors: accentColors ?? this.accentColors,
      mode: mode ?? this.mode,
    );
  }

  @override
  StudioTheme lerp(ThemeExtension<StudioTheme>? other, double t) {
    if (other is! StudioTheme) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    final a = accentColors;
    final b = other.accentColors;
    return StudioTheme(
      palette: AppPalette.lerp(palette, other.palette, t),
      accentColors: [c(a.first, b.first), c(a.last, b.last)],
      mode: t < 0.5 ? mode : other.mode,
    );
  }
}

/// Convenience accessors: `context.palette`, `context.accentColors`.
extension StudioContextX on BuildContext {
  StudioTheme? get studioTheme => Theme.of(this).extension<StudioTheme>();

  /// Ambient palette; falls back to the theme brightness when the
  /// [StudioTheme] extension is absent (e.g. bare test harnesses).
  AppPalette get palette =>
      studioTheme?.palette ??
      AppPalette.ofBrightness(Theme.of(this).brightness);

  List<Color> get accentColors =>
      studioTheme?.accentColors ?? kAccentThemes.first.colors;

  /// Appearance mode of the ambient theme (dark when unknown).
  AppThemeMode get themeMode =>
      studioTheme?.mode ??
      (palette.isAmoled
          ? AppThemeMode.amoled
          : palette.isLight
          ? AppThemeMode.light
          : AppThemeMode.dark);

  bool get isAmoled => palette.isAmoled;
}
