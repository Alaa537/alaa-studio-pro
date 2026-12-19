import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/motion.dart';
import '../../core/widgets.dart';
import 'adaptive_layout.dart';
import 'bigapp_widgets.dart';
import 'stats_models.dart';
import 'stats_store.dart';

/// Animated number that counts up to [value] (instant under reduce-motion).
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = const Duration(milliseconds: 900),
  });

  final int value;
  final String Function(int value) format;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (context.motion.reduce) {
      return Text(format(value), style: style);
    }
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, current, _) => Text(format(current), style: style),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.format,
    required this.colors,
    this.caption,
    this.valueText,
  });

  final IconData icon;
  final String label;
  final int value;
  final String Function(int) format;
  final List<Color> colors;
  final String? caption;

  /// Non-numeric value (e.g. a relative date) shown without counting.
  final String? valueText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GradientIcon(icon: icon, colors: colors, size: 42, iconSize: 22),
          const SizedBox(height: 12),
          if (valueText != null)
            Text(valueText!, style: theme.textTheme.titleLarge)
          else
            AnimatedNumber(
              value: value,
              format: format,
              style: theme.textTheme.titleLarge,
            ),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.bodySmall),
          if (caption != null)
            Text(caption!, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}

/// Statistics card grid: saved space, file count, most-used tool.
/// Drop into Home / Library / Settings; loads itself when [summary] is
/// not supplied.
class StatsCard extends StatefulWidget {
  const StatsCard({super.key, this.summary, this.onTap});

  final StatsSummary? summary;
  final VoidCallback? onTap;

  @override
  State<StatsCard> createState() => _StatsCardState();
}

class _StatsCardState extends State<StatsCard> {
  StatsSummary? _loaded;

  @override
  void initState() {
    super.initState();
    if (widget.summary == null) _load();
  }

  Future<void> _load() async {
    final summary = await StatsStore.instance.summary();
    if (mounted) setState(() => _loaded = summary);
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary ?? _loaded;
    if (summary == null) {
      return const GlassCard(
        blur: false,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (summary.isEmpty) {
      return const EmptyState(
        icon: Icons.insights_rounded,
        title: 'إحصائياتك هتظهر هنا',
        subtitle: 'أول ما تنتج ملف، هنحسب لك المساحة اللي وفّرتها وأكتر أداة بتستخدمها.',
      );
    }
    final topTool = summary.topToolId == null
        ? null
        : toolById(summary.topToolId!);
    final tiles = <Widget>[
      _StatTile(
        icon: Icons.savings_rounded,
        label: 'مساحة موفّرة',
        value: summary.savedBytes,
        format: formatBytes,
        colors: studioGradient(StudioTab.image),
        caption: summary.knownInputBytes > 0
            ? 'بنسبة ${summary.savingsPercent.toStringAsFixed(0)}٪ من الحجم الأصلي'
            : 'هتتحسب من أول عملية ضغط',
      ),
      _StatTile(
        icon: Icons.folder_special_rounded,
        label: 'ملف تم إنتاجه',
        value: summary.fileCount,
        format: (v) => '$v',
        colors: studioGradient(StudioTab.home),
        caption: 'حجمها الكلي ${formatBytes(summary.totalOutputBytes)}',
      ),
      _StatTile(
        icon: topTool?.icon ?? Icons.star_rounded,
        label: 'أكتر أداة بتستخدمها',
        value: summary.topToolCount,
        format: (v) => topTool == null ? '—' : '$v مرة',
        colors: studioGradient(StudioTab.video),
        caption: topTool?.title ?? 'هتظهر بعد أول استخدام',
      ),
      _StatTile(
        icon: Icons.schedule_rounded,
        label: 'آخر نشاط',
        value: 0,
        format: (v) => '$v',
        valueText: formatRelativeDate(summary.lastAtMs),
        colors: studioGradient(StudioTab.pdf),
      ),
    ];
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= kWideBreakpoint ? 4 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.gap,
          crossAxisSpacing: AppSpacing.gap,
          childAspectRatio: 0.92,
          children: [
            for (final (i, tile) in tiles.indexed)
              BigAppEntrance(index: i, child: tile),
          ],
        );
      },
    );
    if (widget.onTap == null) return grid;
    return BigAppTile(
      onTap: widget.onTap,
      padding: EdgeInsets.zero,
      child: grid,
    );
  }
}

/// Full statistics screen (Settings / More entry point).
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final body = LuxuryBackground(
      child: SafeArea(
        bottom: false,
        child: MaxWidthContent(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
            children: const [
              BigAppSectionTitle(
                title: 'إحصائياتي',
                subtitle: 'شغلك على الجهاز ده بس، من غير أي تتبع أو إنترنت.',
              ),
              SizedBox(height: 16),
              StatsCard(),
            ],
          ),
        ),
      ),
    );
    if (embedded) return body;
    return Scaffold(appBar: AppBar(title: const Text('إحصائياتي')), body: body);
  }
}
