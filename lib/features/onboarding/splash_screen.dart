import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/widgets.dart';

/// Luxurious animated entrance: drawn logo reveal, gradient name,
/// animated glow background, developer credit. Tap to skip.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);
  Timer? _timer;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2100), _finish);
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
    _intro.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return GestureDetector(
      onTap: _finish,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: AnimatedBuilder(
          animation: Listenable.merge([_intro, _glow]),
          builder: (context, _) {
            final t = Curves.easeOutCubic.transform(_intro.value);
            final logoScale = 0.55 + 0.45 * t;
            final nameOpacity = ((_intro.value - 0.35) / 0.45).clamp(0.0, 1.0);
            final tagOpacity = ((_intro.value - 0.6) / 0.4).clamp(0.0, 1.0);
            final glowShift = math.sin(_glow.value * math.pi) * 60;
            return Stack(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF161D3D), AppColors.bg],
                    ),
                  ),
                  child: SizedBox.expand(),
                ),
                Positioned(
                  top: -90 + glowShift,
                  right: -70,
                  child: _glowBall(colors.first, 340),
                ),
                Positioned(
                  bottom: -120 - glowShift,
                  left: -90,
                  child: _glowBall(colors.last, 380),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      const Spacer(flex: 3),
                      Transform.scale(
                        scale: logoScale,
                        child: Opacity(
                          opacity: t,
                          child: const LogoMark(size: 132),
                        ),
                      ),
                      const SizedBox(height: 30),
                      Opacity(
                        opacity: nameOpacity,
                        child: Transform.translate(
                          offset: Offset(0, 18 * (1 - nameOpacity)),
                          child: Column(
                            children: [
                              ShaderMask(
                                shaderCallback: (bounds) => LinearGradient(
                                  colors: [Colors.white, colors.last],
                                ).createShader(bounds),
                                child: const Text(
                                  'Alaa Studio Pro',
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 33,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'استوديو PDF • فيديو • صور',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Opacity(
                        opacity: tagOpacity,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.card.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppColors.stroke),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.wifi_off_rounded,
                                size: 17,
                                color: AppColors.gold,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'يعمل بالكامل بدون إنترنت',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(flex: 3),
                      Opacity(
                        opacity: tagOpacity,
                        child: Column(
                          children: [
                            SizedBox(
                              width: 130,
                              child: LinearProgressIndicator(
                                value: _intro.value,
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
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _glowBall(Color color, double size) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.34), Colors.transparent],
          ),
        ),
      ),
    );
  }
}
