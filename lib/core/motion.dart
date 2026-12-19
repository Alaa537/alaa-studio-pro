import 'package:material_ui/material_ui.dart';

import '../app/tokens.dart';
import 'app_state.dart';

/// Motion policy for the whole app.
///
/// `Motion.of(context)` returns durations/curves that already account for
/// both the system setting ([MediaQueryData.disableAnimations]) and the
/// in-app toggle ([AppState.reduceMotion]). When motion is reduced every
/// duration collapses to zero and decorative loops must not run at all —
/// check [reduce] before starting a repeating controller.
class Motion {
  const Motion({required this.reduce});

  /// True when animations should be skipped or made instant.
  final bool reduce;

  factory Motion.of(BuildContext context) => Motion(reduce: reduced(context));

  static bool reduced(BuildContext context) {
    final system = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return system || AppState.instance.reduceMotion.value;
  }

  Duration get instant => scale(AppDurations.instant);
  Duration get fast => scale(AppDurations.fast);
  Duration get medium => scale(AppDurations.medium);
  Duration get slow => scale(AppDurations.slow);
  Duration get page => scale(AppDurations.page);
  Duration get entrance => scale(AppDurations.entrance);

  Curve get standard => reduce ? Curves.linear : AppCurves.standard;
  Curve get emphasized => reduce ? Curves.linear : AppCurves.emphasized;
  Curve get decelerate => reduce ? Curves.linear : AppCurves.decelerate;
  Curve get spring => reduce ? Curves.linear : AppCurves.spring;
  Curve get exit => reduce ? Curves.linear : AppCurves.exit;

  /// Press feedback scale (1 = no scaling when motion is reduced).
  double get pressScale => reduce ? 1 : 0.965;

  /// Entrance slide distance in logical pixels.
  double get slideDistance => reduce ? 0 : 18;

  /// Collapses [duration] to zero when motion is reduced.
  Duration scale(Duration duration) => reduce ? Duration.zero : duration;

  /// Staggered entrance delay for the [index]-th item (capped so long
  /// lists do not keep the user waiting).
  Duration stagger(int index) {
    if (reduce) return Duration.zero;
    final capped = index.clamp(0, 12);
    return AppDurations.staggerStep * capped;
  }
}

/// Convenience accessor: `context.motion`.
extension MotionContextX on BuildContext {
  Motion get motion => Motion.of(this);
}
