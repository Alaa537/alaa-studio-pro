part of 'settings_screen.dart';

extension _SettingsAppearanceCards on _SettingsScreenState {
  Widget _sectionTitle(BuildContext context, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _appearanceCard(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            'مظهر التطبيق',
            'الداكن هو هوية التطبيق، والفاتح مريح في النهار.',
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
                    ('أسود AMOLED', Icons.contrast_rounded, 3),
                  ])
                    ChoiceChip(
                      avatar: Icon(icon, size: 18),
                      label: Text(label),
                      selected: mode == index,
                      onSelected: (_) => AppState.instance.setThemeMode(index),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _accentCard(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            'لون التطبيق',
            'اختر اللون اللي يريح عينك، هيتطبق فورًا.',
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder<int>(
            valueListenable: AppState.instance.accentIndex,
            builder: (context, current, _) {
              final colors =
                  kAccentThemes[current.clamp(0, kAccentThemes.length - 1)]
                      .colors;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _accentPreview(context, colors),
                  const SizedBox(height: 16),
                  Wrap(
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
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Mini live preview of the chosen accent: header, button and chip.
  Widget _accentPreview(BuildContext context, List<Color> colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.stroke),
      ),
      child: Row(
        children: [
          GradientIcon(
            icon: Icons.auto_awesome_rounded,
            colors: colors,
            size: 44,
            iconSize: 23,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 11,
                  width: 110,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: colors),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  height: 9,
                  width: 72,
                  decoration: BoxDecoration(
                    color: AppColors.stroke,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: colors),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'ابدأ',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
