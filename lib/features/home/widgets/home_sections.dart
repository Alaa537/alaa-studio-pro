import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/widgets.dart';
import 'media_open.dart';
import 'smart_start.dart';

/// One-tap templates that jump straight into an existing tool by id.
class TemplatesRow extends StatelessWidget {
  const TemplatesRow({super.key, required this.onOpenTool});
  final OpenTool onOpenTool;

  // (label, subtitle, icon, toolId, preset) — preset names are the
  // studio preset ids understood by the shell (whatsapp / reels_blur_9x16
  // for video, emailSmall for images, print / sign for PDF).
  static const _templates = [
    (
      'واتساب',
      'ضغط فيديو مناسب للإرسال',
      Icons.chat_rounded,
      'vid_compress',
      'whatsapp',
    ),
    (
      'ريلز',
      'مقاس 9:16 بخلفية ضبابية',
      Icons.smartphone_rounded,
      'vid_aspect',
      'reels_blur_9x16',
    ),
    (
      'إيميل',
      'صورة صغيرة الحجم للإرسال',
      Icons.mail_rounded,
      'img_target_size',
      'emailSmall',
    ),
    ('طباعة', 'وضع طباعة نظيف', Icons.print_rounded, 'pdf_print_mode', 'print'),
    ('توقيع', 'وقّع أي ملف PDF', Icons.draw_rounded, 'pdf_sign', 'sign'),
    ('GIF', 'حوّل فيديو لصورة متحركة', Icons.gif_box_rounded, 'vid_gif', null),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          title: 'قوالب بضغطة واحدة',
          subtitle: 'أشهر المهام جاهزة على طول',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _templates.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final (label, sub, icon, toolId, preset) = _templates[i];
              final tool = toolById(toolId);
              final colors = tool == null
                  ? studioGradient(StudioTab.home)
                  : studioGradient(tool.tab);
              return SizedBox(
                width: 132,
                child: GlassCard(
                  padding: const EdgeInsets.all(14),
                  onTap: tool == null ? null : () => onOpenTool(tool, preset: preset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GradientIcon(icon: icon, colors: colors, size: 42),
                      const SizedBox(height: 10),
                      Text(label, style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// «كمّل من حيث وقفت» — last produced file + last used tool from AppState.
class ContinueCard extends StatelessWidget {
  const ContinueCard({super.key, required this.onOpenTool});
  final OpenTool onOpenTool;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<OutputRecord>>(
      valueListenable: AppState.instance.outputs,
      builder: (context, outputs, _) {
        return ValueListenableBuilder<List<String>>(
          valueListenable: AppState.instance.recentTools,
          builder: (context, recent, _) {
            final lastFile = outputs.isEmpty ? null : outputs.first;
            final lastTool = recent.isEmpty ? null : toolById(recent.first);
            if (lastFile == null && lastTool == null) {
              return const SizedBox.shrink();
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle(title: 'كمّل من حيث وقفت ⏯️'),
                const SizedBox(height: 12),
                GlassCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      if (lastFile != null)
                        _row(
                          context,
                          thumb: FileThumb(
                            path: lastFile.path,
                            kind: lastFile.kind,
                            size: 48,
                          ),
                          title: lastFile.name,
                          subtitle:
                              'آخر ملف • ${formatBytes(lastFile.sizeBytes)}',
                          onTap: () => openMediaFile(
                            context,
                            path: lastFile.path,
                            name: lastFile.name,
                            kind: lastFile.kind,
                          ),
                        ),
                      if (lastFile != null && lastTool != null)
                        Divider(
                          height: 20,
                          color: AppColors.stroke.withValues(alpha: 0.7),
                        ),
                      if (lastTool != null)
                        _row(
                          context,
                          thumb: GradientIcon(
                            icon: lastTool.icon,
                            colors: studioGradient(lastTool.tab),
                            size: 48,
                            iconSize: 25,
                          ),
                          title: lastTool.title,
                          subtitle: 'آخر أداة استخدمتها',
                          onTap: () => onOpenTool(lastTool),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            );
          },
        );
      },
    );
  }

  Widget _row(
    BuildContext context, {
    required Widget thumb,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return PressScale(
      onTap: onTap,
      child: Row(
        children: [
          thumb,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 17,
            color: AppColors.muted,
          ),
        ],
      ),
    );
  }
}

/// آخر شغلك — up to 4 thumbnails + «عرض الكل» to the library tab.
class RecentWork extends StatelessWidget {
  const RecentWork({super.key, required this.onOpenLibrary});
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<OutputRecord>>(
      valueListenable: AppState.instance.outputs,
      builder: (context, outputs, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(
              title: 'آخر شغلك',
              subtitle: outputs.isEmpty
                  ? 'الملفات اللي هتعملها هتظهر هنا'
                  : 'أحدث الملفات اللي أنتجتها',
              trailing: TextButton.icon(
                onPressed: onOpenLibrary,
                icon: const Icon(Icons.folder_special_rounded, size: 18),
                label: const Text('عرض الكل'),
              ),
            ),
            const SizedBox(height: 12),
            if (outputs.isEmpty)
              GlassCard(
                child: Row(
                  children: [
                    const GradientIcon(
                      icon: Icons.auto_awesome_rounded,
                      colors: [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'ابدأ بأي أداة من فوق، وشغلك هيتحفظ هنا تلقائيًا 📂',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: outputs.take(4).length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 104,
                ),
                itemBuilder: (context, i) {
                  final rec = outputs[i];
                  return PressScale(
                    onTap: () => openMediaFile(
                      context,
                      path: rec.path,
                      name: rec.name,
                      kind: rec.kind,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, c) => FileThumb(
                              path: rec.path,
                              kind: rec.kind,
                              size: c.maxWidth,
                              radius: 16,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          rec.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

/// نصيحة اليوم — rotates through 10 tips by day of year.
class TipOfDay extends StatelessWidget {
  const TipOfDay({super.key});

  static const _tips = [
    'اضغط ملف PDF قبل ما تبعته واتساب عشان يوصل أسرع ويوفر مساحة.',
    'عاوز ريلز مظبوط؟ أداة مقاس الفيديو تجهز 9:16 من غير ما تقص المحتوى المهم.',
    'وقّع أي PDF بإصبعك من أداة توقيع PDF — من غير طباعة ولا سكانر.',
    'غطّي أي بيانات حساسة في PDF أو صورة قبل ما تشاركها مع حد.',
    'الصورة تقيلة على الإيميل؟ قالب واتساب يوصلها لحجم مستهدف بضغطة.',
    'استخرج صوت أي فيديو MP3 من أداة استخراج الصوت في استوديو الفيديو.',
    'دمج ملفات PDF يرتب ملفاتك بالسحب قبل الدمج — جرّب ترتيبهم بإيدك.',
    'المساعد الذكي جنب البحث يفهمك بالعامية ويوصّلك للأداة على طول.',
    'فعّل العمل بالخلفية من الإعدادات عشان الشغل الكبير يكمل وانت بره التطبيق.',
    'كل شغلك محفوظ في مكتبتي — حدّد كذا ملف وشاركهم مرة واحدة.',
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final dayOfYear = now.difference(DateTime(now.year)).inDays;
    final tip = _tips[dayOfYear % _tips.length];
    return GlassCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const GradientIcon(
            icon: Icons.lightbulb_rounded,
            colors: [Color(0xFFF5A623), Color(0xFFF5C86B)],
            size: 48,
            iconSize: 26,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نصيحة اليوم',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(tip, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
