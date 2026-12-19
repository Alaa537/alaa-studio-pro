import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';

/// Developer card — one golden card only (v4). [embedded] drops the
/// background/scroll wrapper so the shell's «المزيد» tab can stack it
/// above Settings.
class DeveloperScreen extends StatelessWidget {
  const DeveloperScreen({super.key, this.embedded = false});
  final bool embedded;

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

  Future<void> _copyHandle(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: '@AR_Bou'));
    if (context.mounted) showSnack(context, 'تم نسخ المعرف @AR_Bou 📋');
  }

  @override
  Widget build(BuildContext context) {
    final card = _card(context);
    if (embedded) return card;
    return LuxuryBackground(
      accent: studioGradient(StudioTab.developer),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 40),
          children: [FadeSlideIn(index: 0, child: card)],
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final colors = studioGradient(StudioTab.developer);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
      child: Column(
        children: [
          const LogoMark(
            size: 104,
            colors: [Color(0xFFF5A623), Color(0xFFF5C86B)],
          ),
          const SizedBox(height: 18),
          Text(
            '𝑨𝒍𝒂𝒂 𝑫𝒆𝒗',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(color: AppColors.gold),
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: 6),
          Text(
            'مطور Alaa Studio Pro',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'استوديو متكامل فيه ${kTools.length} أداة لتعديل PDF والفيديو '
            'والصور، مصمم ليكون فخمًا وسهلًا ويعمل بالكامل بدون إنترنت.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _badge(
                context,
                Icons.picture_as_pdf_rounded,
                '${toolsOf(StudioTab.pdf).length} أداة PDF',
                studioGradient(StudioTab.pdf),
              ),
              _badge(
                context,
                Icons.movie_rounded,
                '${toolsOf(StudioTab.video).length} أداة فيديو وصوت',
                studioGradient(StudioTab.video),
              ),
              _badge(
                context,
                Icons.photo_rounded,
                '${toolsOf(StudioTab.image).length} أداة صور',
                studioGradient(StudioTab.image),
              ),
            ],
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
            onPressed: () => _copyHandle(context),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('نسخ معرف تليجرام'),
          ),
          const SizedBox(height: 22),
          Divider(color: AppColors.stroke.withValues(alpha: 0.7)),
          const SizedBox(height: 12),
          Text(
            'الإصدار 5.0.0',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _badge(
    BuildContext context,
    IconData icon,
    String label,
    List<Color> colors,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.first.withValues(alpha: 0.28),
            colors.last.withValues(alpha: 0.16),
          ],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.first.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.text),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
