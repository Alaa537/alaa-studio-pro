part of 'shell.dart';

const _destinations = [
  (Icons.home_rounded, 'الرئيسية'),
  (Icons.grid_view_rounded, 'الأدوات'),
  (Icons.folder_special_rounded, 'مكتبتي'),
  (Icons.more_horiz_rounded, 'المزيد'),
];

/// «المزيد» — developer card + settings (incl. عن التطبيق) in one scroll.
class _MoreScreen extends StatelessWidget {
  const _MoreScreen();

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      accent: studioGradient(StudioTab.developer),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
          children: [
            Text('المزيد', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            const DeveloperScreen(embedded: true),
            const SizedBox(height: 22),
            // v5 big-app entries.
            for (final (icon, label, page) in <(IconData, String, Widget)>[
              (
                Icons.drafts_rounded,
                'كمّل شغلك (المسودات)',
                const DraftsScreen(onResume: resumeDraft),
              ),
              (
                Icons.insights_rounded,
                'إحصائيات التوفير',
                const StatsScreen(),
              ),
              (
                Icons.cleaning_services_rounded,
                'تنظيف ذكي',
                const CleanupScreen(),
              ),
              (
                Icons.memory_rounded,
                'قدرات FFmpeg (فحص)',
                const FfmpegCapabilitiesScreen(),
              ),
            ]) ...[
              GlassCard(
                onTap: () =>
                    Navigator.push(context, fadeThroughRoute(page)),
                child: Row(
                  children: [
                    Icon(icon),
                    const SizedBox(width: 12),
                    Expanded(child: Text(label)),
                    const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 12),
            Text('الإعدادات', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            const SettingsScreen(embedded: true),
          ],
        ),
      ),
    );
  }
}

/// Glass bottom bar with a sliding gradient capsule behind the selection.
class _GlassBottomNav extends StatelessWidget {
  const _GlassBottomNav({required this.current, required this.onSelect});
  final int current;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.bg2.withValues(alpha: 0.72),
            border: Border(
              top: BorderSide(color: AppColors.stroke.withValues(alpha: 0.85)),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final itemWidth = constraints.maxWidth / _destinations.length;
                  return Stack(
                    children: [
                      AnimatedPositionedDirectional(
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                        start: current * itemWidth + 6,
                        top: 0,
                        bottom: 0,
                        width: itemWidth - 12,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                colors.first.withValues(alpha: 0.34),
                                colors.last.withValues(alpha: 0.2),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: colors.first.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < _destinations.length; i++)
                            Expanded(child: _item(i)),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int index) {
    final (icon, label) = _destinations[index];
    final selected = index == current;
    return GestureDetector(
      onTap: () => onSelect(index),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: selected ? 1.16 : 1,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              child: Icon(
                icon,
                size: 24,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// NavigationRail for wide screens (>=600dp), same glass language.
class _GlassRail extends StatelessWidget {
  const _GlassRail({required this.current, required this.onSelect});
  final int current;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.bg2.withValues(alpha: 0.72),
            border: BorderDirectional(
              end: BorderSide(color: AppColors.stroke.withValues(alpha: 0.85)),
            ),
          ),
          child: SafeArea(
            child: NavigationRail(
              backgroundColor: Colors.transparent,
              selectedIndex: current,
              onDestinationSelected: onSelect,
              labelType: NavigationRailLabelType.all,
              indicatorColor: colors.first.withValues(alpha: 0.3),
              selectedIconTheme: IconThemeData(color: AppColors.text),
              unselectedIconTheme: IconThemeData(color: AppColors.muted),
              selectedLabelTextStyle: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w800,
                fontFamily: 'Tajawal',
              ),
              unselectedLabelTextStyle: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
                fontFamily: 'Tajawal',
              ),
              leading: const Padding(
                padding: EdgeInsets.only(top: 10, bottom: 18),
                child: LogoMark(size: 46),
              ),
              destinations: [
                for (final (icon, label) in _destinations)
                  NavigationRailDestination(
                    icon: Icon(icon),
                    label: Text(label),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
