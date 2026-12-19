part of 'tools_screen.dart';

class _ToolGridTile extends StatelessWidget {
  const _ToolGridTile({
    required this.tool,
    required this.isFavorite,
    required this.onTap,
  });

  final ToolDef tool;
  final bool isFavorite;
  final VoidCallback onTap;

  List<Color> get _colors => switch (tool.resolvedCategory) {
    ToolCategory.pdf => studioGradient(StudioTab.pdf),
    ToolCategory.image => studioGradient(StudioTab.image),
    _ => studioGradient(StudioTab.video),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressScale(
      onTap: onTap,
      onLongPress: () => showToolHelp(context, tool),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.card.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIcon(
                  icon: tool.icon,
                  colors: _colors,
                  size: 44,
                  iconSize: 23,
                ),
                const Spacer(),
                if (tool.isNew)
                  _badge('جديد', _colors)
                else if (tool.isPopular)
                  _badge('الأشهر', const [
                    Color(0xFFF5A623),
                    Color(0xFFF5C86B),
                  ]),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                  onPressed: () {
                    AppState.instance.tap();
                    AppState.instance.toggleFavorite(tool.id);
                  },
                  icon: Icon(
                    isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isFavorite ? AppColors.gold : AppColors.muted,
                    size: 23,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tool.title,
              style: theme.textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              tool.subtitle,
              style: theme.textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            Row(
              children: [
                Text(
                  tool.resolvedCategory.label,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'شرح الأداة',
                  onPressed: () => showToolHelp(context, tool),
                  icon: Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.muted,
                    size: 19,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, List<Color> colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
