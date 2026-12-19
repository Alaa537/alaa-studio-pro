import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/widgets.dart';
import '../bigapp/adaptive_layout.dart';
import '../assistant/assistant_bubble.dart';

part 'tools_grid_tile.dart';

/// Category filter on the Tools screen. [favorites]/[fresh] are smart
/// lists; the rest map to [ToolCategory].
enum _ToolsFilter { all, pdf, video, audio, image, favorites, fresh }

extension on _ToolsFilter {
  String get label => switch (this) {
    _ToolsFilter.all => 'الكل',
    _ToolsFilter.pdf => 'PDF',
    _ToolsFilter.video => 'فيديو',
    _ToolsFilter.audio => 'صوت',
    _ToolsFilter.image => 'صور',
    _ToolsFilter.favorites => 'المفضلة ⭐',
    _ToolsFilter.fresh => 'جديد',
  };

  IconData get icon => switch (this) {
    _ToolsFilter.all => Icons.grid_view_rounded,
    _ToolsFilter.pdf => Icons.picture_as_pdf_rounded,
    _ToolsFilter.video => Icons.movie_rounded,
    _ToolsFilter.audio => Icons.audiotrack_rounded,
    _ToolsFilter.image => Icons.photo_rounded,
    _ToolsFilter.favorites => Icons.star_rounded,
    _ToolsFilter.fresh => Icons.auto_awesome_rounded,
  };
}

/// «كل الأدوات»: instant search + horizontal category chips + grid with
/// favorite stars and جديد/الأشهر badges. Tapping a tool calls
/// [onOpenTool]; long-press (or the info icon) explains it.
class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key, required this.onOpenTool});

  final ValueChanged<ToolDef> onOpenTool;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _ToolsFilter _filter = _ToolsFilter.all;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ToolDef> _visible(Set<String> favorites) {
    // Search ranks across the whole catalog; the chip then narrows it.
    final base = _query.trim().isEmpty ? kTools : searchTools(_query);
    final filtered = base.where((t) {
      return switch (_filter) {
        _ToolsFilter.all => true,
        _ToolsFilter.pdf => t.resolvedCategory == ToolCategory.pdf,
        _ToolsFilter.video => t.resolvedCategory == ToolCategory.video,
        _ToolsFilter.audio => t.resolvedCategory == ToolCategory.audio,
        _ToolsFilter.image => t.resolvedCategory == ToolCategory.image,
        _ToolsFilter.favorites => favorites.contains(t.id),
        _ToolsFilter.fresh => t.isNew,
      };
    }).toList();
    if (_query.trim().isEmpty && _filter == _ToolsFilter.all) {
      // «الكل» leads with the popular tools, catalog order after that.
      final popular = filtered.where((t) => t.isPopular).toList();
      final rest = filtered.where((t) => !t.isPopular).toList();
      return [...popular, ...rest];
    }
    return filtered;
  }

  int _countFor(_ToolsFilter filter, Set<String> favorites) =>
      kTools.where((t) {
        return switch (filter) {
          _ToolsFilter.all => true,
          _ToolsFilter.pdf => t.resolvedCategory == ToolCategory.pdf,
          _ToolsFilter.video => t.resolvedCategory == ToolCategory.video,
          _ToolsFilter.audio => t.resolvedCategory == ToolCategory.audio,
          _ToolsFilter.image => t.resolvedCategory == ToolCategory.image,
          _ToolsFilter.favorites => favorites.contains(t.id),
          _ToolsFilter.fresh => t.isNew,
        };
      }).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LuxuryBackground(
      child: SafeArea(
        child: ValueListenableBuilder<Set<String>>(
          valueListenable: AppState.instance.favorites,
          builder: (context, favorites, _) {
            final tools = _visible(favorites);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'كل الأدوات',
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                      Text(
                        '${tools.length} أداة',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'دوّر على أداة… جرّب «ضغط» أو «دمج»',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'مسح البحث',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                            filled: true,
                            fillColor: AppColors.card.withValues(alpha: 0.85),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide(color: AppColors.stroke),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide(color: AppColors.stroke),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide(
                                color: studioGradient(StudioTab.home).first,
                                width: 1.6,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ToolAssistantButton(onOpenTool: widget.onOpenTool),
                    ],
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      for (final filter in _ToolsFilter.values) ...[
                        _filterChip(filter, _countFor(filter, favorites)),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: tools.isEmpty
                      ? _emptyState()
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: adaptiveGridColumns(
                                  MediaQuery.sizeOf(context).width,
                                ),
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 0.92,
                              ),
                          itemCount: tools.length,
                          itemBuilder: (context, i) => FadeSlideIn(
                            index: i % 10,
                            child: _ToolGridTile(
                              tool: tools[i],
                              isFavorite: favorites.contains(tools[i].id),
                              onTap: () {
                                AppState.instance.tap();
                                widget.onOpenTool(tools[i]);
                              },
                            ),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _filterChip(_ToolsFilter filter, int count) {
    final selected = _filter == filter;
    final colors = studioGradient(StudioTab.home);
    return PressScale(
      onTap: () {
        AppState.instance.tap();
        setState(() => _filter = filter);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          gradient: selected ? LinearGradient(colors: colors) : null,
          color: selected ? null : AppColors.card.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.stroke,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filter.icon,
              size: 17,
              color: selected ? Colors.white : AppColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              '${filter.label} ($count)',
              style: TextStyle(
                color: selected ? Colors.white : AppColors.text,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    final (icon, title, subtitle) = switch ((_filter, _query.trim().isEmpty)) {
      (_ToolsFilter.favorites, true) => (
        Icons.star_border_rounded,
        'لسه مفيش مفضلة',
        'اضغط النجمة على أي أداة عشان تلاقيها هنا بسرعة.',
      ),
      (_, false) => (
        Icons.search_off_rounded,
        'مش لاقي «$_query»',
        'جرّب كلمة تانية، أو امسح البحث وشوف كل الأدوات.',
      ),
      _ => (
        Icons.grid_view_rounded,
        'مفيش أدوات هنا',
        'جرّب تصنيف تاني من فوق.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: EmptyState(
        icon: icon,
        title: title,
        subtitle: subtitle,
        actionLabel: _query.isEmpty ? null : 'مسح البحث',
        onAction: _query.isEmpty
            ? null
            : () {
                _searchCtrl.clear();
                setState(() => _query = '');
              },
      ),
    );
  }
}
