import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/file_service.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';

class _Slide {
  const _Slide({
    required this.icon,
    required this.colors,
    required this.title,
    required this.body,
    required this.points,
  });
  final IconData icon;
  final List<Color> colors;
  final String title;
  final String body;
  final List<String> points;
}

const _slides = [
  _Slide(
    icon: Icons.picture_as_pdf_rounded,
    colors: [Color(0xFFFF5E3A), Color(0xFFFF9F43)],
    title: 'استوديو PDF كامل',
    body: 'كل ما تحتاجه لملفاتك في مكان واحد، بسرعة وبدون إنترنت.',
    points: [
      'دمج وتقسيم وضغط وترتيب الصفحات',
      'توقيع وعلامة مائية وترقيم رسمي',
      'حماية بكلمة مرور وتحويل صور',
    ],
  ),
  _Slide(
    icon: Icons.movie_rounded,
    colors: [Color(0xFF7C4DFF), Color(0xFFB388FF)],
    title: 'استوديو فيديو احترافي',
    body: 'قص وادمج وركّب صوتك المفضل على فيديوهاتك بسهولة.',
    points: [
      'قص ودمج ودمج صوت وأغاني',
      'أدوات صوت: قص ودمج وتحويل صيغ',
      'مقاسات ريلز وتيك توك جاهزة',
    ],
  ),
  _Slide(
    icon: Icons.auto_awesome_rounded,
    colors: [Color(0xFF00B894), Color(0xFF00D4FF)],
    title: 'صور أجمل + مساعد ذكي',
    body: 'فلاتر وكولاج وكتابة عربية، ومساعد ذكي جنب البحث يوصّلك لأي أداة.',
    points: [
      'فلاتر وكولاج ولوحة ألوان',
      'تحويل صيغ ومسح بيانات الصورة',
      'مساعد ذكي يفهمك بالعربي',
    ],
  ),
  _Slide(
    icon: Icons.notifications_active_rounded,
    colors: [Color(0xFFF5A623), Color(0xFFF5C86B)],
    title: 'ننبهك لما شغلك يخلص 🔔',
    body:
        'فعّل الإشعارات عشان الشغل الكبير يكمل في الخلفية '
        'ونبعتلك تنبيه أول ما يجهز — اختياري تمامًا.',
    points: [
      'تنبيه فوري عند انتهاء أي عملية',
      'الشغل يكمل حتى لو خرجت من التطبيق',
      'تقدر توقفها أي وقت من الإعدادات',
    ],
  ),
];

/// First-launch onboarding: 3 studio slides + an optional notifications
/// slide. Skip is always visible; replayable from Settings.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  bool _asking = false;

  bool get _isLast => _page == _slides.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      widget.onDone();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _enableNotifications() async {
    if (_asking) return;
    setState(() => _asking = true);
    var granted = false;
    try {
      final Object res = await NativeBridge.requestNotificationPermission();
      granted = res == true || res == 'granted' || res == 'authorized';
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    setState(() => _asking = false);
    if (granted) {
      AppState.instance.setBackgroundJobs(true);
      showSnack(context, 'تمام! هننبهك لما شغلك يخلص 🔔');
    } else {
      showSnack(context, 'مفيش مشكلة، تقدر تفعّلها بعدين من الإعدادات.');
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_page];
    return Scaffold(
      body: LuxuryBackground(
        accent: slide.colors,
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: widget.onDone,
                  child: const Text('تخطي'),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => _slideView(context, _slides[i]),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: _page == i ? 32 : 9,
                      height: 9,
                      decoration: BoxDecoration(
                        gradient: _page == i
                            ? LinearGradient(colors: slide.colors)
                            : null,
                        color: _page == i ? null : AppColors.stroke,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
                child: Column(
                  children: [
                    PrimaryButton(
                      label: _isLast ? 'تفعيل الإشعارات' : 'التالي',
                      icon: _isLast
                          ? Icons.notifications_active_rounded
                          : Icons.arrow_back_rounded,
                      colors: slide.colors,
                      busy: _asking,
                      onPressed: _isLast ? _enableNotifications : _next,
                    ),
                    if (_isLast) ...[
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: widget.onDone,
                        child: const Text('لاحقًا، ابدأ الآن'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _slideView(BuildContext context, _Slide slide) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GradientIcon(
            icon: slide.icon,
            colors: slide.colors,
            size: 118,
            iconSize: 58,
          ),
          const SizedBox(height: 34),
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Text(
            slide.body,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 26),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              children: [
                for (final point in slide.points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: slide.colors.last,
                          size: 21,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            point,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
