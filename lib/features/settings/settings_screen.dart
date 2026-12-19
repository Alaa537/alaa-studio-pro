import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import '../onboarding/onboarding_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات ⚙️')),
      body: LuxuryBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'لون التطبيق 🎨',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'اختر اللون اللي يريح عينك، هيتطبق فورًا.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<int>(
                      valueListenable: AppState.instance.accentIndex,
                      builder: (context, current, _) {
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (var i = 0; i < kAccentThemes.length; i++)
                              GestureDetector(
                                onTap: () => AppState.instance.setAccent(i),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: kAccentThemes[i].colors,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: current == i
                                              ? AppColors.gold
                                              : AppColors.stroke,
                                          width: current == i ? 3.4 : 1.2,
                                        ),
                                      ),
                                      child: current == i
                                          ? const Icon(
                                              Icons.check_rounded,
                                              color: Colors.white,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      kAccentThemes[i].name,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مظهر التطبيق 🌗',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'الداكن هو هوية التطبيق، والفاتح مريح في النهار.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    ValueListenableBuilder<int>(
                      valueListenable: AppState.instance.themeModeIndex,
                      builder: (context, mode, _) {
                        return Wrap(
                          spacing: 8,
                          children: [
                            for (final (label, icon, index) in [
                              ('داكن', Icons.dark_mode_rounded, 0),
                              ('فاتح', Icons.light_mode_rounded, 1),
                              ('حسب النظام', Icons.brightness_auto_rounded, 2),
                            ])
                              ChoiceChip(
                                avatar: Icon(icon, size: 18),
                                label: Text(label),
                                selected: mode == index,
                                onSelected: (_) =>
                                    AppState.instance.setThemeMode(index),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                child: ValueListenableBuilder<bool>(
                  valueListenable: AppState.instance.haptics,
                  builder: (context, haptics, _) {
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.vibration_rounded),
                      title: const Text('الاهتزاز عند اللمس'),
                      subtitle: const Text('إحساس بسيط عند الضغط على الأزرار'),
                      value: haptics,
                      onChanged: AppState.instance.setHaptics,
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              GlassCard(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    ListTile(
                      leading: const GradientIcon(
                        icon: Icons.school_rounded,
                        colors: [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
                        size: 44,
                        iconSize: 23,
                      ),
                      title: const Text('إعادة الشرح التعريفي'),
                      subtitle: const Text('شوف جولة التعريف بالتطبيق تاني'),
                      trailing: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 17,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          fadeThroughRoute(
                            OnboardingScreen(
                              onDone: () => Navigator.pop(context),
                            ),
                          ),
                        );
                      },
                    ),
                    const Divider(indent: 70),
                    ListTile(
                      leading: const GradientIcon(
                        icon: Icons.history_rounded,
                        colors: [Color(0xFFFF5E3A), Color(0xFFFF9F43)],
                        size: 44,
                        iconSize: 23,
                      ),
                      title: const Text('مسح سجل آخر شغلك'),
                      subtitle: const Text(
                        'يمسح القائمة فقط، ملفاتك نفسها هتفضل موجودة',
                      ),
                      onTap: () async {
                        await AppState.instance.clearRecents();
                        if (context.mounted) {
                          showSnack(context, 'تم مسح السجل ✅');
                        }
                      },
                    ),
                    const Divider(indent: 70),
                    ListTile(
                      leading: const GradientIcon(
                        icon: Icons.cleaning_services_rounded,
                        colors: [Color(0xFF00B894), Color(0xFF00D4FF)],
                        size: 44,
                        iconSize: 23,
                      ),
                      title: const Text('تنظيف الملفات المؤقتة'),
                      subtitle: const Text('يمسح الكاش المؤقت لتحرير مساحة'),
                      onTap: () async {
                        try {
                          await OutputDirs.clearCache();
                          if (context.mounted) {
                            showSnack(context, 'تم تنظيف الملفات المؤقتة 🧹');
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showError(context, e, 'التنظيف');
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'عن Alaa Studio Pro',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'الإصدار 3.0.0 • ${kTools.length} أداة احترافية\n'
                      'يعمل بالكامل بدون إنترنت، بدون إعلانات، وملفاتك لا تخرج من جهازك أبدًا 🔒',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'المطور: 𝑨𝒍𝒂𝒂 𝑫𝒆𝒗 • تليجرام @AR_Bou',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
