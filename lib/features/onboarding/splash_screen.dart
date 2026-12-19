import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';

/// Splash in 3 stages: (1) logo draws itself then fills, (2) the name
/// appears letter by letter, (3) tagline + developer credit.
/// First launch runs the full sequence (<2.4s); later launches are
/// shortened (<1.2s) via shared_preferences. Tap anywhere to skip.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _fullMs = 2300;
  static const _shortMs = 1100;
  static const _seenKey = 'splashSeenV4';

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _fullMs),
  );
  Timer? _timer;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    var totalMs = _fullMs;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_seenKey) ?? false) totalMs = _shortMs;
      await prefs.setBool(_seenKey, true);
    } catch (_) {
      // Fall back to the full sequence.
    }
    if (!mounted || _finished) return;
    if (AppState.instance.reduceMotion.value) totalMs = 350;
    _c.duration = Duration(milliseconds: totalMs);
    _c.forward();
    _timer = Timer(Duration(milliseconds: totalMs), _finish);
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  double _stage(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return GestureDetector(
      onTap: _finish,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final draw = Curves.easeInOut.transform(_stage(t, 0, 0.42));
            final fill = Curves.easeOut.transform(_stage(t, 0.3, 0.52));
            final tag = Curves.easeOut.transform(_stage(t, 0.72, 0.95));
            return Stack(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [AppColors.bg2, AppColors.bg],
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
                Positioned(
                  top: -90,
                  right: -70,
                  child: _glow(colors.first, 340, 0.3 * fill),
                ),
                Positioned(
                  bottom: -120,
                  left: -90,
                  child: _glow(colors.last, 380, 0.3 * fill),
                ),
                Positioned.fill(
                  child: SafeArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                      const Spacer(flex: 3),
                      Transform.scale(
                        scale: 0.92 + 0.08 * fill,
                        child: CustomPaint(
                          size: const Size(132, 132),
                          painter: _DrawnLogoPainter(
                            draw: draw,
                            fill: fill,
                            colors: colors,
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),
                      _letterName(t, colors),
                      const SizedBox(height: 10),
                      Opacity(
                        opacity: tag,
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1 - tag)),
                          child: Column(
                            children: [
                              Text(
                                'استوديوك في جيبك',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.text,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'PDF • فيديو • صور — بدون إنترنت',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(flex: 3),
                      Opacity(
                        opacity: tag,
                        child: Column(
                          children: [
                            SizedBox(
                              width: 130,
                              child: LinearProgressIndicator(
                                value: t,
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(4),
                                backgroundColor: AppColors.stroke,
                                color: colors.last,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Text(
                              '𝑨𝒍𝒂𝒂 𝑫𝒆𝒗',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: AppColors.gold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'اضغط في أي مكان للتخطي',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                        const SizedBox(height: 34),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _letterName(double t, List<Color> colors) {
    const name = 'Alaa Studio Pro';
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < name.length; i++)
            Builder(
              builder: (context) {
                final start = 0.42 + i * 0.018;
                final v = Curves.easeOutBack.transform(
                  _stage(t, start, start + 0.14),
                );
                return Opacity(
                  opacity: v.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - v)),
                    child: ShaderMask(
                      shaderCallback: (bounds) => LinearGradient(
                        colors: [AppColors.text, colors.last],
                      ).createShader(bounds),
                      child: Text(
                        name[i],
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 33,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _glow(Color color, double size, double alpha) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: alpha), Colors.transparent],
          ),
        ),
      ),
    );
  }
}

/// Logo that strokes its rounded square + "A" on, then fills with the
/// accent gradient and pops the gold spark.
class _DrawnLogoPainter extends CustomPainter {
  const _DrawnLogoPainter({
    required this.draw,
    required this.fill,
    required this.colors,
  });
  final double draw; // 0..1 stroke progress
  final double fill; // 0..1 gradient fill + spark
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(w * 0.3),
    );
    // Soft halo behind the mark once it fills.
    if (fill > 0) {
      canvas.drawCircle(
        Offset(w / 2, h / 2),
        w * 0.62,
        Paint()
          ..color = colors.first.withValues(alpha: 0.16 * fill)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.18),
      );
    }
    // Gradient fill fades in behind the stroke.
    if (fill > 0) {
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: colors,
        ).createShader(Offset.zero & size)
        ..color = Colors.white.withValues(alpha: fill);
      canvas.drawRRect(rect, fillPaint);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Color.lerp(colors.first, Colors.white, fill)!;
    // Rounded-square outline draws first (0..0.55 of draw).
    _drawPartial(canvas, Path()..addRRect(rect), _part(draw, 0, 0.55), stroke);
    // Then the stylized A (0.45..1 of draw).
    final a = Path()
      ..moveTo(w * 0.28, h * 0.74)
      ..lineTo(w * 0.5, h * 0.26)
      ..lineTo(w * 0.72, h * 0.74)
      ..moveTo(w * 0.38, h * 0.56)
      ..lineTo(w * 0.62, h * 0.56);
    final aStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Color.lerp(colors.last, Colors.white, fill)!;
    _drawPartial(canvas, a, _part(draw, 0.45, 1), aStroke);
    // Gold spark pops with the fill.
    if (fill > 0) {
      final cx = w * 0.76;
      final cy = h * 0.24;
      final r = w * 0.075 * Curves.easeOutBack.transform(fill);
      final star = Path()
        ..moveTo(cx, cy - r)
        ..quadraticBezierTo(cx, cy, cx + r, cy)
        ..quadraticBezierTo(cx, cy, cx, cy + r)
        ..quadraticBezierTo(cx, cy, cx - r, cy)
        ..quadraticBezierTo(cx, cy, cx, cy - r);
      canvas.drawPath(star, Paint()..color = AppColors.gold);
    }
  }

  double _part(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  void _drawPartial(Canvas canvas, Path path, double fraction, Paint paint) {
    if (fraction <= 0) return;
    if (fraction >= 1) {
      canvas.drawPath(path, paint);
      return;
    }
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * fraction),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DrawnLogoPainter old) =>
      old.draw != draw || old.fill != fill || old.colors != colors;
}
