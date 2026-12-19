import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/progress_widgets.dart';
import '../../core/widgets.dart';

/// Debug-only catalog of the v4 design system: every shared component in
/// both brightnesses, with live controls for progress, ETA and motion.
///
/// Not wired into navigation on purpose; push it from a debug entry point
/// with `fadeThroughRoute(const WidgetCatalogScreen())`.
class WidgetCatalogScreen extends StatefulWidget {
  const WidgetCatalogScreen({super.key});

  @override
  State<WidgetCatalogScreen> createState() => _WidgetCatalogScreenState();
}

class _WidgetCatalogScreenState extends State<WidgetCatalogScreen> {
  bool _lightPreview = false;
  double _progress = 0.35;
  int _step = 1;
  int _burstKey = 0;
  Timer? _simulation;

  static const _sampleTool = ToolDef(
    id: 'catalog_sample',
    tab: StudioTab.pdf,
    title: 'دمج ملفات PDF',
    subtitle: 'اجمع كذا ملف في ملف واحد مرتب',
    icon: Icons.merge_rounded,
    keywords: [],
    help: 'أداة تجريبية لعرض شكل البطاقة داخل الكتالوج.',
  );

  @override
  void dispose() {
    _simulation?.cancel();
    super.dispose();
  }

  void _simulateJob() {
    _simulation?.cancel();
    setState(() => _progress = 0);
    _simulation = Timer.periodic(const Duration(milliseconds: 120), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _progress = (_progress + 0.012).clamp(0.0, 1.0);
        if (_progress >= 1) {
          timer.cancel();
          _burstKey++;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final accentIndex = AppState.instance.accentIndex.value;
    final brightness = _lightPreview ? Brightness.light : Brightness.dark;
    return Theme(
      data: buildAppTheme(accentIndex, brightness: brightness),
      child: Builder(
        builder: (context) {
          final palette = context.palette;
          return Scaffold(
            backgroundColor: palette.bg,
            body: LuxuryBackground(
              child: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                  children: [
                    Row(
                      children: [
                        IconPillButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'كتالوج المكونات',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        const LogoMark(size: 44),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'نظام تصميم الإصدار الرابع — للمعاينة والتصحيح فقط',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 20),
                    _controls(context),
                    _section(context, 'الألوان', Icons.palette_rounded),
                    _swatches(context),
                    _section(context, 'الأزرار', Icons.smart_button_rounded),
                    _buttons(context),
                    _section(
                      context,
                      'البطاقات الزجاجية',
                      Icons.layers_rounded,
                    ),
                    _glass(context),
                    _section(
                      context,
                      'الأدوات والعناوين',
                      Icons.grid_view_rounded,
                    ),
                    _tiles(context),
                    _section(
                      context,
                      'التقدم والوقت المتبقي',
                      Icons.timelapse_rounded,
                    ),
                    _progressSection(context),
                    _section(
                      context,
                      'النجاح والتحميل',
                      Icons.celebration_rounded,
                    ),
                    _successAndLoading(context),
                    _section(context, 'الحالة الفارغة', Icons.inbox_rounded),
                    const EmptyState(
                      icon: Icons.folder_open_rounded,
                      title: 'لسه مفيش ملفات هنا',
                      subtitle: 'أول ما تنتج ملف هيظهر في المكان ده على طول',
                      actionLabel: 'اختر ملفًا للبدء',
                      onAction: _noop,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static void _noop() {}

  Widget _section(BuildContext context, String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 0, 14),
      child: SectionTitle(title: title, icon: icon),
    );
  }

  Widget _controls(BuildContext context) {
    final state = AppState.instance;
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('معاينة الوضع الفاتح'),
            subtitle: const Text('المكونات تتبع سطوع المعاينة فورًا'),
            value: _lightPreview,
            onChanged: (v) => setState(() => _lightPreview = v),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: state.reduceMotion,
            builder: (context, value, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تقليل الحركة'),
              subtitle: const Text('يوقف الشفق واللمعة والحركات الزخرفية'),
              value: value,
              onChanged: state.setReduceMotion,
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: state.backgroundJobs,
            builder: (context, value, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('المهام في الخلفية'),
              subtitle: const Text('إعداد محفوظ تستخدمه مراحل لاحقة'),
              value: value,
              onChanged: state.setBackgroundJobs,
            ),
          ),
        ],
      ),
    );
  }

  Widget _swatches(BuildContext context) {
    final palette = context.palette;
    final entries = <(String, Color)>[
      ('bg', palette.bg),
      ('bg2', palette.bg2),
      ('surface', palette.surface),
      ('card', palette.card),
      ('stroke', palette.stroke),
      ('text', palette.text),
      ('muted', palette.muted),
      ('gold', palette.gold),
      ('success', palette.success),
      ('warning', palette.warning),
      ('error', palette.error),
      ('info', palette.info),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (name, color) in entries)
          SizedBox(
            width: 76,
            child: Column(
              children: [
                Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: AppRadius.smallAll,
                    border: Border.all(color: palette.stroke),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  name,
                  style: Theme.of(context).textTheme.labelSmall,
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buttons(BuildContext context) {
    return Column(
      children: [
        PrimaryButton(
          label: 'ابدأ التنفيذ',
          icon: Icons.play_arrow_rounded,
          onPressed: _simulateJob,
        ),
        const SizedBox(height: 12),
        const PrimaryButton(
          label: 'جارٍ التنفيذ',
          busy: true,
          busyLabel: 'جارٍ التنفيذ الآن',
          onPressed: _noop,
        ),
        const SizedBox(height: 12),
        const PrimaryButton(label: 'زر معطّل', onPressed: null),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SecondaryButton(
                label: 'معاينة',
                icon: Icons.visibility_rounded,
                onPressed: () {},
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: SecondaryButton(label: 'معطّل', onPressed: null),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            IconPillButton(
              icon: Icons.star_rounded,
              label: 'المفضلة',
              selected: true,
              onPressed: () {},
            ),
            IconPillButton(
              icon: Icons.history_rounded,
              label: 'الأخيرة',
              onPressed: () {},
            ),
            IconPillButton(
              icon: Icons.share_rounded,
              tooltip: 'مشاركة',
              onPressed: () {},
            ),
            const IconPillButton(
              icon: Icons.lock_rounded,
              label: 'مقفل',
              onPressed: null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _glass(BuildContext context) {
    return Column(
      children: [
        GlassCard(
          accent: studioGradient(StudioTab.video),
          child: Row(
            children: [
              GradientIcon(
                icon: Icons.movie_rounded,
                colors: studioGradient(StudioTab.video),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'زجاج حقيقي مع تمويه خلفي',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'حد متدرج ولمعة علوية فوق الشفق المتحرك',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          blur: false,
          onTap: () {},
          child: Row(
            children: [
              GradientIcon(
                icon: Icons.photo_rounded,
                colors: studioGradient(StudioTab.image),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بدون تمويه للقوائم الطويلة',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'نفس الشكل تقريبًا بأداء أخف، وقابلة للضغط',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: context.palette.muted),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tiles(BuildContext context) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                height: 176,
                child: ToolTile(
                  tool: _sampleTool,
                  showFavorite: true,
                  onTap: () {},
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 176,
                child: ToolTile(
                  tool: _sampleTool,
                  selected: true,
                  onTap: () {},
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        StepHeader(step: _step),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconPillButton(
              icon: Icons.remove_rounded,
              label: 'خطوة أقل',
              onPressed: _step > 0 ? () => setState(() => _step--) : null,
            ),
            const SizedBox(width: 10),
            IconPillButton(
              icon: Icons.add_rounded,
              label: 'خطوة أكثر',
              onPressed: _step < 2 ? () => setState(() => _step++) : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _progressSection(BuildContext context) {
    return GlassCard(
      blur: false,
      child: Column(
        children: [
          Row(
            children: [
              LuxuryProgressRing(
                value: _progress,
                icon: Icons.movie_rounded,
                label: 'تصدير الفيديو',
                colors: studioGradient(StudioTab.video),
              ),
              const SizedBox(width: 18),
              const LuxuryProgressRing(
                value: null,
                size: 96,
                icon: Icons.hourglass_top_rounded,
                label: 'غير محدد',
              ),
            ],
          ),
          const SizedBox(height: 20),
          LuxuryProgressBar(
            value: _progress,
            colors: studioGradient(StudioTab.video),
          ),
          const SizedBox(height: 12),
          const LuxuryProgressBar(value: null),
          const SizedBox(height: 14),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: EtaText(progress: _progress),
          ),
          const SizedBox(height: 8),
          Slider(
            value: _progress,
            onChanged: (v) => setState(() => _progress = v),
          ),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'محاكاة مهمة كاملة',
                  icon: Icons.play_circle_rounded,
                  onPressed: _simulateJob,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'الوقت المتبقي يظهر بعد 5٪ وثلاث ثوانٍ من بدء المهمة',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _successAndLoading(BuildContext context) {
    return GlassCard(
      blur: false,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              SuccessBurst(key: ValueKey(_burstKey), size: 140),
              const AnimatedCheck(size: 76),
            ],
          ),
          const SizedBox(height: 8),
          SecondaryButton(
            label: 'إعادة الاحتفال',
            icon: Icons.replay_rounded,
            expand: false,
            onPressed: () => setState(() => _burstKey++),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const SkeletonBox(width: 52, height: 52, radius: 16),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 160, height: 15),
                    SizedBox(height: 9),
                    SkeletonBox(height: 13),
                    SizedBox(height: 9),
                    SkeletonBox(width: 110, height: 13),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
