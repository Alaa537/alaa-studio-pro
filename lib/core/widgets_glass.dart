part of 'widgets.dart';

/// Real glass card: backdrop blur, translucent gradient fill, gradient
/// hairline border and a top sheen.
///
/// Set [blur] to false inside long scrolling lists (the fill becomes
/// nearly opaque instead) to keep scrolling smooth on weaker devices.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.onLongPress,
    this.blur = true,
    this.blurSigma = AppGlass.blurSigma,
    this.radius = AppRadius.card,
    this.accent,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Real backdrop blur; disable for long lists.
  final bool blur;

  /// Blur strength, clamped to the 14–20 token range.
  final double blurSigma;
  final double radius;

  /// Optional accent pair tinting the gradient border.
  final List<Color>? accent;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final borderRadius = BorderRadius.circular(radius);
    final fillAlpha = blur
        ? AppGlass.fillAlpha(palette)
        : AppGlass.opaqueFillAlpha;
    final inner = Stack(
      children: [
        Container(
          padding: padding,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                palette.card.withValues(alpha: fillAlpha + 0.14),
                palette.surface.withValues(alpha: fillAlpha),
              ],
            ),
            borderRadius: borderRadius,
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [
                    palette.glassHighlight.withValues(
                      alpha: palette.isDark ? 0.09 : 0.35,
                    ),
                    palette.glassHighlight.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    final bordered = CustomPaint(
      foregroundPainter: _GradientBorderPainter(
        radius: radius,
        textDirection: Directionality.of(context),
        colors: [
          palette.glassHighlight.withValues(alpha: palette.isDark ? 0.38 : 0.7),
          palette.stroke.withValues(alpha: 0.55),
          (accent?.first ?? palette.stroke).withValues(alpha: 0.45),
        ],
      ),
      child: inner,
    );
    final sigma = blurSigma.clamp(AppGlass.blurSigmaMin, AppGlass.blurSigmaMax);
    final clipped = ClipRRect(
      borderRadius: borderRadius,
      child: blur
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: bordered,
            )
          : bordered,
    );
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: AppShadows.card(palette),
      ),
      child: clipped,
    );
    if (onTap == null && onLongPress == null) return card;
    return Semantics(
      button: true,
      child: PressScale(onTap: onTap, onLongPress: onLongPress, child: card),
    );
  }
}

/// Rounded-rectangle stroke painted with a diagonal gradient.
class _GradientBorderPainter extends CustomPainter {
  const _GradientBorderPainter({
    required this.radius,
    required this.colors,
    required this.textDirection,
  });

  final double radius;
  final List<Color> colors;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: colors,
      ).createShader(rect, textDirection: textDirection);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.55), Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_GradientBorderPainter old) =>
      old.radius != radius ||
      old.colors != colors ||
      old.textDirection != textDirection;
}

/// Subtle press-scale micro-animation (disabled under reduce-motion).
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.965,
    this.haptic = true,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    final interactive = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: interactive ? (_) => setState(() => _down = true) : null,
      onTapUp: interactive ? (_) => setState(() => _down = false) : null,
      onTapCancel: interactive ? () => setState(() => _down = false) : null,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) AppState.instance.tap();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down && !motion.reduce ? widget.scale : 1,
        duration: motion.scale(const Duration(milliseconds: 180)),
        curve: motion.spring,
        child: widget.child,
      ),
    );
  }
}

/// Staggered fade + slide entrance for grids and lists.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    if (motion.reduce) return child;
    final delayMs = motion.stagger(index).inMilliseconds;
    final totalMs = AppDurations.entrance.inMilliseconds + delayMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Curves.linear,
      builder: (context, t, child) {
        final raw =
            ((t * totalMs - delayMs) / AppDurations.entrance.inMilliseconds)
                .clamp(0.0, 1.0);
        final v = Curves.easeOutCubic.transform(raw);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, motion.slideDistance * (1 - v)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class GradientIcon extends StatelessWidget {
  const GradientIcon({
    super.key,
    required this.icon,
    required this.colors,
    this.size = 52,
    this.iconSize = 27,
  });
  final IconData icon;
  final List<Color> colors;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.32);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppGradients.diagonal(colors),
        borderRadius: radius,
        boxShadow: AppShadows.glow(colors.first, alpha: 0.42),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [
                    Colors.white.withValues(alpha: 0.26),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
              ),
            ),
          ),
          Icon(icon, color: Colors.white, size: iconSize),
        ],
      ),
    );
  }
}
