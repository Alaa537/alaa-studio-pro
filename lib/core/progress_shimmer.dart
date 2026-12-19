part of 'progress_widgets.dart';

/// Sweeping highlight over [child]; used for loading placeholders.
/// Static when motion is reduced or [enabled] is false.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    AppState.instance.reduceMotion.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    final shouldRun = widget.enabled && !Motion.reduced(context);
    if (shouldRun && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!shouldRun && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    AppState.instance.reduceMotion.removeListener(_sync);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (!widget.enabled || context.motion.reduce) return widget.child;
    final base = palette.surface;
    final highlight = Color.lerp(base, palette.glassHighlight, 0.16) ?? base;
    final textDirection = Directionality.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [base, highlight, base],
              stops: const [0.25, 0.5, 0.75],
              transform: _SlidingGradientTransform(_controller.value),
            ).createShader(bounds, textDirection: textDirection);
          },
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Slides a gradient across its bounds; [slide] goes -1 → 1 per cycle.
class _SlidingGradientTransform extends GradientTransform {
  const _SlidingGradientTransform(this.slide);

  final double slide;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    final direction = textDirection == TextDirection.rtl ? -1 : 1;
    return Matrix4.translationValues(
      bounds.width * (slide * 2 - 1) * direction,
      0,
      0,
    );
  }
}

/// Loading placeholder block with a shimmer sweep.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.radius = AppRadius.small,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Shimmer(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: palette.stroke.withValues(alpha: 0.6)),
        ),
      ),
    );
  }
}
