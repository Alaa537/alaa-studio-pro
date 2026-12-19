import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/catalog.dart';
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
    body: 'فلاتر وكولاج وكتابة عربية، وفقاعة ذكية توصّلك لأي أداة.',
    points: [
      'فلاتر وكولاج ولوحة ألوان',
      'تحويل صيغ ومسح بيانات الصورة',
      'مساعد ذكي يفهمك بالعربي',
    ],
  ),
];

/// First-launch onboarding: 3 swipeable slides, persisted flag,
/// replayable from Settings.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _slides.length - 1) {
      widget.onDone();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LuxuryBackground(
        accent: _slides[_page].colors,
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
                  itemBuilder: (context, i) {
                    final slide = _slides[i];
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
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
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge,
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
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 320),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: _page == i ? 30 : 9,
                      height: 9,
                      decoration: BoxDecoration(
                        gradient: _page == i
                            ? LinearGradient(colors: _slides[_page].colors)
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
                child: PrimaryButton(
                  label: _page == _slides.length - 1
                      ? 'ابدأ الآن 🚀'
                      : 'التالي',
                  icon: _page == _slides.length - 1
                      ? Icons.rocket_launch_rounded
                      : Icons.arrow_back_rounded,
                  colors: _slides[_page].colors,
                  onPressed: _next,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Referenced to keep catalog import meaningful for future slides.
StudioTab get onboardingStudioHint => StudioTab.home;
