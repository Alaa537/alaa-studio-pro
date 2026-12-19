part of 'widgets.dart';

/// One tool tile: icon + title + one-line description. Long-press explains.
class ToolTile extends StatelessWidget {
  const ToolTile({
    super.key,
    required this.tool,
    required this.onTap,
    this.selected = false,
    this.showFavorite = false,
  });
  final ToolDef tool;
  final VoidCallback onTap;
  final bool selected;
  final bool showFavorite;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = studioGradient(tool.tab);
    return Semantics(
      button: true,
      selected: selected,
      label: '${tool.title}. ${tool.subtitle}',
      child: PressScale(
        onTap: onTap,
        onLongPress: () => showToolHelp(context, tool),
        child: AnimatedContainer(
          duration: context.motion.medium,
          curve: context.motion.standard,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: selected
                  ? [
                      colors.first.withValues(alpha: 0.26),
                      colors.last.withValues(alpha: 0.14),
                    ]
                  : [
                      palette.card.withValues(alpha: 0.88),
                      palette.surface.withValues(alpha: 0.82),
                    ],
            ),
            borderRadius: AppRadius.cardAll,
            border: Border.all(
              color: selected
                  ? colors.first
                  : palette.stroke.withValues(alpha: 0.9),
              width: selected ? 1.6 : 1,
            ),
            boxShadow: selected
                ? AppShadows.glow(colors.first, alpha: 0.32)
                : AppShadows.soft(palette),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GradientIcon(
                    icon: tool.icon,
                    colors: colors,
                    size: 46,
                    iconSize: 24,
                  ),
                  const Spacer(),
                  if (tool.isNew)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        gradient: AppGradients.directional(AppGradients.gold),
                        borderRadius: AppRadius.pillAll,
                      ),
                      child: const Text(
                        'جديد',
                        style: TextStyle(
                          color: Color(0xFF3A2A05),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Tajawal',
                        ),
                      ),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'شرح الأداة',
                    onPressed: () => showToolHelp(context, tool),
                    icon: Icon(
                      Icons.info_outline_rounded,
                      color: palette.muted,
                      size: 20,
                    ),
                  ),
                  if (showFavorite)
                    ValueListenableBuilder<Set<String>>(
                      valueListenable: AppState.instance.favorites,
                      builder: (context, favs, _) {
                        final isFav = favs.contains(tool.id);
                        return IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: isFav ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                          onPressed: () =>
                              AppState.instance.toggleFavorite(tool.id),
                          icon: Icon(
                            isFav
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: isFav ? palette.gold : palette.muted,
                            size: 22,
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                tool.title,
                style: Theme.of(context).textTheme.titleSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                tool.subtitle,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showToolHelp(BuildContext context, ToolDef tool) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIcon(icon: tool.icon, colors: studioGradient(tool.tab)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    tool.title,
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(tool.help, style: Theme.of(ctx).textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text('إزاي تستخدمها؟', style: Theme.of(ctx).textTheme.titleSmall),
            const SizedBox(height: 8),
            for (var i = 0; i < tool.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: AppGradients.directional(
                          studioGradient(tool.tab),
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tool.steps[i],
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.lock_rounded, size: 16, color: ctx.palette.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'كل الشغل بيتم على جهازك بدون إنترنت',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'تمام، فهمت',
              colors: studioGradient(tool.tab),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.icon,
    this.colors,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// Optional leading icon in a small gradient chip.
  final IconData? icon;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          _withAccent(
            colors,
            (c) => GradientIcon(icon: icon!, colors: c, size: 38, iconSize: 20),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// The simple 3-step flow shown at the top of every editor.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.step, this.labels, this.colors});
  final int step; // 0,1,2
  final List<String>? labels;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final motion = context.motion;
    final stepLabels = labels ?? const ['اختر الملف', 'عدّل', 'احفظ وشارك'];
    return _withAccent(colors, (c) {
      return Row(
        children: [
          for (var i = 0; i < stepLabels.length; i++) ...[
            Expanded(
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: motion.medium,
                    curve: motion.standard,
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: i <= step ? AppGradients.directional(c) : null,
                      color: i <= step ? null : palette.surface,
                      border: Border.all(
                        color: i <= step ? Colors.transparent : palette.stroke,
                      ),
                      boxShadow: i == step
                          ? AppShadows.glow(c.first, alpha: 0.4)
                          : null,
                    ),
                    child: Center(
                      child: i < step
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 18,
                            )
                          : Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: i <= step ? Colors.white : palette.muted,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    stepLabels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Tajawal',
                      color: i <= step ? palette.text : palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (i < stepLabels.length - 1)
              Expanded(
                child: Container(
                  height: 3,
                  margin: const EdgeInsets.only(bottom: 22),
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.pillAll,
                    gradient: i < step ? AppGradients.directional(c) : null,
                    color: i < step ? null : palette.stroke,
                  ),
                ),
              ),
          ],
        ],
      );
    });
  }
}
