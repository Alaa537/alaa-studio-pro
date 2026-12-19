import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'app_state.dart';
import 'motion.dart';

part 'progress_bar.dart';
part 'progress_eta.dart';
part 'progress_shimmer.dart';
part 'progress_success.dart';

/// Progress, ETA and success components for long-running jobs.
///
/// All of them honor reduce-motion (system setting + in-app toggle) and
/// follow the ambient palette, so they work in dark OLED and light alike.

List<Color> _resolveColors(BuildContext context, List<Color>? colors) =>
    colors ?? kAccentThemes[AppState.instance.accentIndex.value].colors;

/// Circular progress with a sweep gradient, a glowing head dot, an
/// animated percentage and an optional icon. A null [value] shows a
/// rotating indeterminate arc.
class LuxuryProgressRing extends StatefulWidget {
  const LuxuryProgressRing({
    super.key,
    this.value,
    this.size = 132,
    this.strokeWidth = 11,
    this.colors,
    this.icon,
    this.label,
    this.showPercent = true,
  });

  /// 0..1, or null for indeterminate.
  final double? value;
  final double size;
  final double strokeWidth;
  final List<Color>? colors;
  final IconData? icon;

  /// Small caption under the percentage (e.g. the current step).
  final String? label;
  final bool showPercent;

  @override
  State<LuxuryProgressRing> createState() => _LuxuryProgressRingState();
}

class _LuxuryProgressRingState extends State<LuxuryProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    AppState.instance.reduceMotion.addListener(_syncSpin);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpin();
  }

  @override
  void didUpdateWidget(LuxuryProgressRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSpin();
  }

  void _syncSpin() {
    if (!mounted) return;
    final shouldSpin = widget.value == null && !Motion.reduced(context);
    if (shouldSpin && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!shouldSpin && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    AppState.instance.reduceMotion.removeListener(_syncSpin);
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = _resolveColors(context, widget.colors);
    final motion = context.motion;
    final value = widget.value?.clamp(0.0, 1.0);
    return Semantics(
      label: 'تقدم العملية',
      value: value == null ? 'جارٍ العمل' : '${(value * 100).round()}٪',
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value ?? 0),
          duration: motion.medium,
          curve: motion.standard,
          builder: (context, shown, _) {
            return AnimatedBuilder(
              animation: _spin,
              builder: (context, _) {
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size.square(widget.size),
                      painter: _RingPainter(
                        value: value == null ? null : shown,
                        rotation: _spin.value * math.pi * 2,
                        colors: colors,
                        trackColor: palette.stroke.withValues(alpha: 0.5),
                        strokeWidth: widget.strokeWidth,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null)
                          Icon(
                            widget.icon,
                            size: widget.size * 0.2,
                            color: colors.last,
                          ),
                        if (widget.showPercent && value != null)
                          Text(
                            '${(shown * 100).round()}٪',
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: widget.size * 0.21,
                              fontWeight: FontWeight.w800,
                              color: palette.text,
                              height: 1.15,
                            ),
                          ),
                        if (widget.label != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              widget.label!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.rotation,
    required this.colors,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double? value;
  final double rotation;
  final List<Color> colors;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [...colors, colors.first],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);

    final v = value;
    if (v == null) {
      canvas.drawArc(
        rect,
        rotation - math.pi / 2,
        math.pi * 0.65,
        false,
        arcPaint,
      );
      return;
    }
    if (v <= 0) return;
    final sweep = math.pi * 2 * v;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
    // Glowing head dot at the tip of the arc.
    final angle = -math.pi / 2 + sweep;
    final tip = center + Offset(math.cos(angle), math.sin(angle)) * radius;
    final glow = Paint()
      ..color = colors.last.withValues(alpha: 0.55)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, strokeWidth * 0.7);
    canvas.drawCircle(tip, strokeWidth * 0.85, glow);
    canvas.drawCircle(tip, strokeWidth * 0.4, Paint()..color = Colors.white);
    canvas.drawCircle(tip, strokeWidth * 0.22, Paint()..color = colors.last);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value ||
      old.rotation != rotation ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth ||
      !listEquals(old.colors, colors);
}
