part of 'widgets.dart';

/// Animated empty state: gently floating gradient icon with a soft
/// pulsing halo (static under reduce-motion).
class EmptyState extends StatefulWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.colors,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final List<Color>? colors;

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void initState() {
    super.initState();
    AppState.instance.reduceMotion.addListener(_syncFloat);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFloat();
  }

  void _syncFloat() {
    if (!mounted) return;
    final shouldFloat = !Motion.reduced(context);
    if (shouldFloat && !_float.isAnimating) {
      _float.repeat(reverse: true);
    } else if (!shouldFloat && _float.isAnimating) {
      _float.stop();
    }
  }

  @override
  void dispose() {
    AppState.instance.reduceMotion.removeListener(_syncFloat);
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors ?? studioGradient(StudioTab.home);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
      accent: colors,
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _float,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_float.value);
              return Transform.translate(
                offset: Offset(0, -6 * t),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            colors.first.withValues(alpha: 0.16 + 0.12 * t),
                            Colors.transparent,
                          ],
                          stops: const [0, 0.75],
                        ),
                      ),
                    ),
                    child!,
                  ],
                ),
              );
            },
            child: GradientIcon(
              icon: widget.icon,
              colors: colors,
              size: 72,
              iconSize: 36,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            widget.title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            widget.subtitle,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (widget.actionLabel != null && widget.onAction != null) ...[
            const SizedBox(height: 20),
            PrimaryButton(
              label: widget.actionLabel!,
              icon: Icons.folder_open_rounded,
              colors: colors,
              onPressed: widget.onAction,
            ),
          ],
        ],
      ),
    );
  }
}

/// Drawn logo mark: a gradient rounded square with a stylized "A" spark.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 96, this.colors});
  final double size;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    return _withAccent(colors, (c) {
      final radius = BorderRadius.circular(size * 0.3);
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: AppGradients.diagonal(c),
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: c.first.withValues(alpha: 0.55),
              blurRadius: size * 0.35,
              offset: Offset(0, size * 0.12),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [
                      Colors.white.withValues(alpha: 0.22),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
            Positioned.fill(child: CustomPaint(painter: _LogoPainter())),
          ],
        ),
      );
    });
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Stylized A
    final path = Path()
      ..moveTo(w * 0.28, h * 0.74)
      ..lineTo(w * 0.5, h * 0.26)
      ..lineTo(w * 0.72, h * 0.74)
      ..moveTo(w * 0.38, h * 0.56)
      ..lineTo(w * 0.62, h * 0.56);
    canvas.drawPath(path, paint);
    // Spark
    final spark = Paint()..color = AppColors.goldBright;
    final cx = w * 0.76;
    final cy = h * 0.24;
    final r = w * 0.075;
    final star = Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx, cy, cx + r, cy)
      ..quadraticBezierTo(cx, cy, cx, cy + r)
      ..quadraticBezierTo(cx, cy, cx - r, cy)
      ..quadraticBezierTo(cx, cy, cx, cy - r);
    canvas.drawPath(star, spark);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Animated gradient progress bar used while long operations run.
/// [value] 0..1, or null for an indeterminate shimmer sweep.
/// (Thin wrapper over [LuxuryProgressBar], kept for existing callers.)
class LuxuryProgress extends StatelessWidget {
  const LuxuryProgress({super.key, this.value, this.colors});
  final double? value;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    return LuxuryProgressBar(value: value, colors: colors);
  }
}

/// Smooth fade + slide transition between tool panels.
class PanelSwitcher extends StatelessWidget {
  const PanelSwitcher({super.key, required this.panelKey, required this.child});
  final String panelKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    return AnimatedSwitcher(
      duration: motion.scale(const Duration(milliseconds: 340)),
      switchInCurve: motion.standard,
      switchOutCurve: motion.exit,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: Offset(0, motion.reduce ? 0 : 0.045),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(panelKey), child: child),
    );
  }
}

/// Fade-through page transition (Material 3 style) for pushed screens.
/// Instant when motion is reduced.
Route<T> fadeThroughRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: AppDurations.page,
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (Motion.reduced(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppCurves.standard,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
