part of 'settings_screen.dart';

extension _SettingsSystemCards on _SettingsScreenState {
  Widget _togglesCard(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Column(
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: AppState.instance.reduceMotion,
            builder: (context, reduce, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.animation_rounded),
              title: const Text('تقليل الحركة'),
              subtitle: const Text('يقلل الأنيميشن والانتقالات في التطبيق'),
              value: reduce,
              onChanged: AppState.instance.setReduceMotion,
            ),
          ),
          Divider(height: 1, color: AppColors.stroke.withValues(alpha: 0.7)),
          ValueListenableBuilder<bool>(
            valueListenable: AppState.instance.haptics,
            builder: (context, haptics, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.vibration_rounded),
              title: const Text('الاهتزاز عند اللمس'),
              subtitle: const Text('إحساس بسيط عند الضغط على الأزرار'),
              value: haptics,
              onChanged: AppState.instance.setHaptics,
            ),
          ),
        ],
      ),
    );
  }

  Widget _backgroundCard(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            'العمل بالخلفية والإشعارات',
            'الشغل الكبير يكمل حتى لو خرجت من التطبيق، '
                'وننبهك أول ما يخلص.',
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<bool>(
            valueListenable: AppState.instance.backgroundJobs,
            builder: (context, enabled, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.work_history_rounded),
              title: const Text('العمل بالخلفية'),
              subtitle: const Text('إكمال العمليات الطويلة خارج التطبيق'),
              value: enabled,
              onChanged: AppState.instance.setBackgroundJobs,
            ),
          ),
          Divider(height: 1, color: AppColors.stroke.withValues(alpha: 0.7)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_rounded),
            title: const Text('إشعارات انتهاء الشغل'),
            subtitle: Text(
              _notificationsGranted == null
                  ? 'جارٍ التحقق من الإذن…'
                  : _notificationsGranted!
                  ? 'مفعّلة ✅'
                  : 'مش مفعّلة — اضغط للتفعيل',
            ),
            trailing: _notificationsGranted == true
                ? Icon(Icons.check_circle_rounded, color: AppColors.gold)
                : const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
            onTap: _notificationsGranted == true ? null : _requestNotifications,
          ),
          Divider(height: 1, color: AppColors.stroke.withValues(alpha: 0.7)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.battery_saver_rounded),
            title: const Text('إعدادات البطارية'),
            subtitle: const Text(
              'لو الشغل بيقف في الخلفية، استثنِ التطبيق من توفير البطارية',
            ),
            trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
            onTap: () async {
              try {
                await NativeBridge.openBatterySettings();
              } catch (_) {
                if (context.mounted) {
                  showSnack(
                    context,
                    'مش قادر أفتح إعدادات البطارية مباشرة.',
                    error: true,
                  );
                }
              }
            },
          ),
          Divider(height: 1, color: AppColors.stroke.withValues(alpha: 0.7)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.rocket_launch_rounded),
            title: const Text('التشغيل التلقائي وإدارة الخلفية'),
            subtitle: const Text(
              'بعض الشركات (شاومي، أوبو، سامسونج، هواوي) بتوقف الشغل '
              'في الخلفية لتوفير البطارية. فعّل التشغيل التلقائي واسمح '
              'بالعمل في الخلفية من هنا. ده بيساعد، لكنه مش ضمان إن '
              'النظام ما يوقفش العملية في ظروف قاسية.',
            ),
            trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
            onTap: () async {
              final target = await NativeBridge.openAutoStartSettings();
              if (!context.mounted) return;
              if (target == 'appSettings' || target == 'battery') {
                showSnack(
                  context,
                  'فتحنا إعدادات التطبيق. دور على البطارية أو التشغيل '
                  'التلقائي واسمح بالعمل في الخلفية.',
                );
              } else if (target == 'none') {
                showSnack(
                  context,
                  'مش قادر أفتح الإعدادات مباشرة على الجهاز ده.',
                  error: true,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _maintenanceCard(BuildContext context) {
    return GlassCard(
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
            trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
            onTap: () {
              Navigator.push(
                context,
                fadeThroughRoute(
                  OnboardingScreen(onDone: () => Navigator.pop(context)),
                ),
              );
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
            subtitle: Text(
              _tempBytes == null
                  ? 'جارٍ حساب حجم الكاش…'
                  : 'الكاش المؤقت: ${formatBytes(_tempBytes!)}',
            ),
            trailing: _cleaning
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
            onTap: _cleaning ? null : _cleanTemp,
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
            subtitle: const Text('يمسح القائمة فقط، ملفاتك نفسها هتفضل موجودة'),
            onTap: () async {
              await AppState.instance.clearRecents();
              if (context.mounted) showSnack(context, 'تم مسح السجل ✅');
            },
          ),
        ],
      ),
    );
  }

  Widget _aboutCard(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'عن Alaa Studio Pro',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          Text(
            'الإصدار 4.0.0 • ${kTools.length} أداة احترافية\n'
            'يعمل بالكامل بدون إنترنت، بدون إعلانات، '
            'وملفاتك لا تخرج من جهازك أبدًا 🔒',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Text(
            'المطور: 𝑨𝒍𝒂𝒂 𝑫𝒆𝒗 • تليجرام @AR_Bou',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}
