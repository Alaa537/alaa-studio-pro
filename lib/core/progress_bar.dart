part of 'progress_widgets.dart';

/// Gradient progress bar with smoothing that never runs backwards, a
/// shine sweep every two seconds, and a shimmer when indeterminate.
///
/// [value] 0..1, or null for indeterminate. The bar fills from the
/// reading-start edge, so it grows right-to-left in Arabic.
class LuxuryProgressBar extends StatefulWidget {
  const LuxuryProgressBar({
    super.key,
    this.value,
    this.colors,
    this.height = 10,
    this.showShine = true,
  });

  final double? value;
  final List<Color>? colors;
  final double height;
  final bool showShine;

  @override
  State<LuxuryProgressBar> createState() => _LuxuryProgressBarState();
}

class _LuxuryProgressBarState extends State<LuxuryProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cycle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  /// Highest target seen for the current job; the bar never retreats
  /// below it. A drop of more than half means a new job started.
  double _target = 0;

  @override
  void initState() {
    super.initState();
    _accept(widget.value);
    AppState.instance.reduceMotion.addListener(_syncCycle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncCycle();
  }

  @override
  void didUpdateWidget(LuxuryProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _accept(widget.value);
    _syncCycle();
  }

  void _accept(double? value) {
    if (value == null) return;
    final v = value.clamp(0.0, 1.0);
    if (v == 0 || v < _target - 0.5) {
      _target = v; // explicit restart / new job: allow the reset
    } else if (v > _target) {
      _target = v;
    }
  }

  void _syncCycle() {
    if (!mounted) return;
    final v = widget.value;
    final shouldRun =
        !Motion.reduced(context) && (v == null || (widget.showShine && v < 1));
    if (shouldRun && !_cycle.isAnimating) {
      _cycle.repeat();
    } else if (!shouldRun && _cycle.isAnimating) {
      _cycle.stop();
    }
  }

  @override
  void dispose() {
    AppState.instance.reduceMotion.removeListener(_syncCycle);
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = _resolveColors(context, widget.colors);
    final motion = context.motion;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final indeterminate = widget.value == null;
    return Semantics(
      label: 'تقدم العملية',
      value: indeterminate ? 'جارٍ العمل' : '${(_target * 100).round()}٪',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return TweenAnimationBuilder<double>(
            tween: Tween(end: indeterminate ? 0 : _target),
            duration: motion.scale(const Duration(milliseconds: 400)),
            curve: motion.standard,
            builder: (context, shown, _) {
              return AnimatedBuilder(
                animation: _cycle,
                builder: (context, _) {
                  final t = _cycle.value;
                  final double segmentWidth;
                  final double segmentStart; // from the reading-start edge
                  if (indeterminate) {
                    segmentWidth = width * 0.38;
                    segmentStart = motion.reduce
                        ? width * 0.31
                        : (width + segmentWidth) * t - segmentWidth;
                  } else {
                    segmentWidth = math.max(
                      width * shown,
                      shown > 0 ? widget.height : 0,
                    );
                    segmentStart = 0;
                  }
                  // Physical left edge of the filled segment.
                  final segmentLeft = rtl
                      ? width - segmentStart - segmentWidth
                      : segmentStart;
                  return SizedBox(
                    height: widget.height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.stroke.withValues(alpha: 0.5),
                              borderRadius: AppRadius.pillAll,
                            ),
                          ),
                        ),
                        if (segmentWidth > 0)
                          Positioned(
                            left: segmentLeft,
                            top: 0,
                            bottom: 0,
                            width: segmentWidth,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: AppGradients.directional(colors),
                                borderRadius: AppRadius.pillAll,
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.first.withValues(alpha: 0.45),
                                    blurRadius: 12,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: AppRadius.pillAll,
                                child: _shine(
                                  segmentWidth: segmentWidth,
                                  phase: t,
                                  rtl: rtl,
                                  enabled:
                                      !indeterminate &&
                                      widget.showShine &&
                                      !motion.reduce,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  /// A soft white band that crosses the filled part during the first
  /// third of each two-second cycle, then rests.
  Widget _shine({
    required double segmentWidth,
    required double phase,
    required bool rtl,
    required bool enabled,
  }) {
    if (!enabled || phase > 0.35 || segmentWidth <= 0) {
      return const SizedBox.expand();
    }
    final bandWidth = math.min(64.0, segmentWidth);
    final travel = (segmentWidth + bandWidth) * (phase / 0.35) - bandWidth;
    final left = rtl ? segmentWidth - travel - bandWidth : travel;
    return Stack(
      children: [
        Positioned(
          left: left,
          top: 0,
          bottom: 0,
          width: bandWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: 0),
                  Colors.white.withValues(alpha: 0.38),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
