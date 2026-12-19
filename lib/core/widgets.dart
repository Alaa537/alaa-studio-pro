import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'app_state.dart';
import 'catalog.dart';
import 'motion.dart';
import 'progress_widgets.dart';

part 'widgets_buttons.dart';
part 'widgets_glass.dart';
part 'widgets_states.dart';
part 'widgets_tiles.dart';

/// Shared building blocks for the whole app: aurora background, real
/// glass cards, gradient buttons, tool tiles and entrances. Colors come
/// from `context.palette` (ambient theme), motion from `context.motion`
/// (reduce-motion aware).

/// Resolves [colors] or follows the user's chosen accent theme live.
Widget _withAccent(
  List<Color>? colors,
  Widget Function(List<Color> colors) builder,
) {
  if (colors != null) return builder(colors);
  return ValueListenableBuilder<int>(
    valueListenable: AppState.instance.accentIndex,
    builder: (context, index, _) =>
        builder(kAccentThemes[index.clamp(0, kAccentThemes.length - 1)].colors),
  );
}

/// Full-screen aurora backdrop: a deep gradient with three soft orbs
/// (accent, accent partner, gold) drifting very slowly. Radial gradients
/// only — no expensive blur — and fully static under reduce-motion.
class LuxuryBackground extends StatefulWidget {
  const LuxuryBackground({super.key, required this.child, this.accent});
  final Widget child;
  final List<Color>? accent;

  @override
  State<LuxuryBackground> createState() => _LuxuryBackgroundState();
}

class _LuxuryBackgroundState extends State<LuxuryBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );

  @override
  void initState() {
    super.initState();
    AppState.instance.reduceMotion.addListener(_syncDrift);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncDrift();
  }

  void _syncDrift() {
    if (!mounted) return;
    final shouldDrift = !Motion.reduced(context);
    if (shouldDrift && !_drift.isAnimating) {
      _drift.repeat(reverse: true);
    } else if (!shouldDrift && _drift.isAnimating) {
      _drift.stop();
    }
  }

  @override
  void dispose() {
    AppState.instance.reduceMotion.removeListener(_syncDrift);
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.bg2, palette.bg],
        ),
      ),
      child: _withAccent(widget.accent, (colors) {
        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _drift,
                  builder: (context, _) {
                    final t = _drift.value * math.pi * 2;
                    final dark = palette.isDark;
                    return Stack(
                      children: [
                        _orb(
                          color: colors.first,
                          size: 360,
                          alpha: dark ? 0.30 : 0.20,
                          top: -130 + math.sin(t) * 26,
                          start: -90 + math.cos(t) * 34,
                        ),
                        _orb(
                          color: colors.last,
                          size: 400,
                          alpha: dark ? 0.26 : 0.18,
                          bottom: -160 + math.cos(t * 0.8) * 30,
                          end: -110 + math.sin(t * 0.8) * 38,
                        ),
                        _orb(
                          color: AppColors.goldBright,
                          size: 260,
                          alpha: dark ? 0.13 : 0.10,
                          top: 240 + math.sin(t * 0.6 + 1.7) * 44,
                          end: -120 + math.cos(t * 0.6 + 1.7) * 26,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            widget.child,
          ],
        );
      }),
    );
  }

  Widget _orb({
    required Color color,
    required double size,
    required double alpha,
    double? top,
    double? bottom,
    double? start,
    double? end,
  }) {
    return PositionedDirectional(
      top: top,
      bottom: bottom,
      start: start,
      end: end,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                color.withValues(alpha: alpha),
                Colors.transparent,
              ],
              stops: const [0, 0.72],
            ),
          ),
        ),
      ),
    );
  }
}
