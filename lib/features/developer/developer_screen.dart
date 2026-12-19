import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';

class DeveloperScreen extends StatelessWidget {
  const DeveloperScreen({super.key});

  Future<void> _openTelegram(BuildContext context) async {
    final ok = await NativeBridge.openExternal('https://t.me/AR_Bou');
    if (!ok && context.mounted) {
      await Clipboard.setData(const ClipboardData(text: '@AR_Bou'));
      if (context.mounted) {
        showSnack(
          context,
          'مش قادر أفتح تليجرام مباشرة، فنسختلك المعرف @AR_Bou 📋',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = studioGradient(StudioTab.developer);
    return LuxuryBackground(
      accent: colors,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
          children: [
            FadeSlideIn(
              index: 0,
              child: GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 30,
                ),
                child: Column(
                  children: [
                    const LogoMark(
                      size: 104,
                      colors: [Color(0xFFF5A623), Color(0xFFF5C86B)],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '𝑨𝒍𝒂𝒂 𝑫𝒆𝒗',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(color: AppColors.gold),
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'مطور Alaa Studio Pro',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'استوديو متكامل لتعديل PDF والفيديو والصور،\nمصمم ليكون فخمًا وسهلًا ويعمل بدون إنترنت.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 22),
                    PrimaryButton(
                      label: 'تواصل على تليجرام @AR_Bou',
                      icon: Icons.send_rounded,
                      colors: colors,
                      onPressed: () => _openTelegram(context),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: '@AR_Bou'),
                        );
                        if (context.mounted) {
                          showSnack(context, 'تم نسخ المعرف @AR_Bou 📋');
                        }
                      },
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('نسخ معرف تليجرام'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            FadeSlideIn(
              index: 1,
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'عن التطبيق',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 14),
                    const _InfoRow(
                      icon: Icons.apps_rounded,
                      label: 'الاسم',
                      value: 'Alaa Studio Pro',
                    ),
                    const _InfoRow(
                      icon: Icons.tag_rounded,
                      label: 'الإصدار',
                      value: '3.0.0',
                    ),
                    const _InfoRow(
                      icon: Icons.wifi_off_rounded,
                      label: 'الإنترنت',
                      value: 'يعمل 100% بدون إنترنت',
                    ),
                    const _InfoRow(
                      icon: Icons.lock_rounded,
                      label: 'الخصوصية',
                      value: 'ملفاتك لا تخرج من جهازك أبدًا',
                    ),
                    const _InfoRow(
                      icon: Icons.block_rounded,
                      label: 'الإعلانات',
                      value: 'بدون إعلانات نهائيًا',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            FadeSlideIn(
              index: 2,
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'إيه اللي يقدر يعمله؟',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 14),
                    for (final tab in [
                      StudioTab.pdf,
                      StudioTab.video,
                      StudioTab.image,
                    ]) ...[
                      Row(
                        children: [
                          GradientIcon(
                            icon: studioIcon(tab),
                            colors: studioGradient(tab),
                            size: 42,
                            iconSize: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  studioTitle(tab),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                Text(
                                  toolsOf(tab).map((t) => t.title).join(' • '),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      children: [
                        const GradientIcon(
                          icon: Icons.auto_awesome_rounded,
                          colors: [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
                          size: 42,
                          iconSize: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'المساعد الذكي',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                'فقاعة ذكية تفهمك بالعربي وتوصّلك لأي أداة — بدون إنترنت.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'صُنع بحب بواسطة 𝑨𝒍𝒂𝒂 𝑫𝒆𝒗 ✨',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        children: [
          Icon(icon, color: AppColors.gold, size: 22),
          const SizedBox(width: 12),
          SizedBox(
            width: 92,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.titleSmall),
          ),
        ],
      ),
    );
  }
}
