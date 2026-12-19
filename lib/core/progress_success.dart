part of 'progress_widgets.dart';

/// Gradient circle whose check mark draws itself in.
class AnimatedCheck extends StatefulWidget {
  const AnimatedCheck({
    super.key,
    this.size = 76,
    this.colors,
    this.animate = true,
  });

  final double size;
  final List<Color>? colors;
  final bool animate;

  @override
  State<AnimatedCheck> createState() => _AnimatedCheckState();
}

class _AnimatedCheckState extends State<AnimatedCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate && !AppState.instance.reduceMotion.value) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = _resolveColors(context, widget.colors);
    final reduce = context.motion.reduce;
    return Semantics(
      label: 'تم بنجاح',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = reduce ? 1.0 : _controller.value;
          final scale =
              0.6 + 0.4 * Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
          return Transform.scale(
            scale: scale,
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _CheckPainter(progress: t, colors: colors),
            ),
          );
        },
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter({required this.progress, required this.colors});

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide / 2;
    final glow = Paint()
      ..color = colors.first.withValues(alpha: 0.45)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.35);
    canvas.drawCircle(center, radius * 0.92, glow);
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: colors,
      ).createShader(rect);
    canvas.drawCircle(center, radius, fill);
    // Sheen on the upper half.
    final sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.center,
        colors: [
          Colors.white.withValues(alpha: 0.28),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(rect);
    canvas.drawCircle(center, radius, sheen);

    // Check mark, drawn progressively after the circle settles.
    final drawT = ((progress - 0.25) / 0.75).clamp(0.0, 1.0);
    if (drawT <= 0) return;
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.30, h * 0.53)
      ..lineTo(w * 0.45, h * 0.67)
      ..lineTo(w * 0.72, h * 0.36);
    final metric = path.computeMetrics().first;
    final partial = metric.extractPath(0, metric.length * drawT);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    canvas.drawPath(partial, stroke);
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || !listEquals(old.colors, colors);
}

/// One-shot celebration: an [AnimatedCheck] with particles bursting out.
/// Replays when rebuilt with a new [key].
class SuccessBurst extends StatefulWidget {
  const SuccessBurst({
    super.key,
    this.size = 168,
    this.colors,
    this.particleCount = 20,
  });

  final double size;
  final List<Color>? colors;
  final int particleCount;

  @override
  State<SuccessBurst> createState() => _SuccessBurstState();
}

class _SuccessBurstState extends State<SuccessBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );

  @override
  void initState() {
    super.initState();
    if (!AppState.instance.reduceMotion.value) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = _resolveColors(context, widget.colors);
    final reduce = context.motion.reduce;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!reduce)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => CustomPaint(
                size: Size.square(widget.size),
                painter: _BurstPainter(
                  progress: _controller.value,
                  colors: [...colors, AppColors.goldBright],
                  count: widget.particleCount,
                ),
              ),
            ),
          AnimatedCheck(size: widget.size * 0.52, colors: colors),
        ],
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  const _BurstPainter({
    required this.progress,
    required this.colors,
    required this.count,
  });

  final double progress;
  final List<Color> colors;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final eased = Curves.easeOutCubic.transform(progress);
    final fade = 1 - progress;
    for (var i = 0; i < count; i++) {
      // Deterministic pseudo-random spread, stable across frames.
      final seed = math.sin(i * 12.9898) * 43758.5453;
      final rand = seed - seed.floorToDouble();
      final angle = (i / count) * math.pi * 2 + rand * 0.35;
      final distance = size.shortestSide * 0.46 * eased * (0.65 + 0.35 * rand);
      final pos = center + Offset(math.cos(angle), math.sin(angle)) * distance;
      final color = colors[i % colors.length].withValues(alpha: fade);
      if (i % 4 == 0) {
        _sparkle(canvas, pos, 5 + 4 * rand, color);
      } else {
        canvas.drawCircle(
          pos,
          (2.2 + 2.4 * rand) * fade + 0.6,
          Paint()..color = color,
        );
      }
    }
  }

  void _sparkle(Canvas canvas, Offset center, double r, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BurstPainter old) =>
      old.progress != progress ||
      old.count != count ||
      !listEquals(old.colors, colors);
}
