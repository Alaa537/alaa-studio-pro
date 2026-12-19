import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'adaptive_layout.dart';
import 'bigapp_widgets.dart';
import 'cleanup_models.dart';
import 'cleanup_store.dart';

/// «تنظيف ذكي» — suggestions with reclaimable size, grouped, individually
/// selectable, and deleted ONLY after an explicit confirmation showing
/// the exact total. Old library outputs start unselected (they are the
/// user's real files); favorites/collection files are never suggested.
class CleanupScreen extends StatefulWidget {
  const CleanupScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<CleanupScreen> createState() => _CleanupScreenState();
}

class _CleanupScreenState extends State<CleanupScreen> {
  CleanupSuggestions? _suggestions;
  final Set<String> _selected = {};
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final suggestions = await CleanupStore.instance.scan();
    if (!mounted) return;
    setState(() {
      _suggestions = suggestions;
      _selected
        ..clear()
        ..addAll([
          for (final group in suggestions.groups)
            if (group.kind.preselected)
              for (final item in group.items) item.id,
        ]);
    });
  }

  List<CleanupCandidate> get _selectedItems => [
    for (final item in _suggestions?.all ?? const <CleanupCandidate>[])
      if (_selected.contains(item.id)) item,
  ];

  int get _selectedBytes =>
      _selectedItems.fold(0, (sum, e) => sum + e.sizeBytes);

  IconData _iconFor(CleanupKind kind) => switch (kind) {
    CleanupKind.oldOutput => Icons.folder_open_rounded,
    CleanupKind.oldDraft => Icons.drafts_rounded,
    CleanupKind.tempCache => Icons.cleaning_services_rounded,
  };

  Future<void> _confirmDelete() async {
    final items = _selectedItems;
    if (items.isEmpty || _deleting) return;
    final ok = await showBigAppConfirm(
      context,
      title: 'تأكيد التنظيف',
      message:
          'هيتم حذف ${items.length} عنصر وتوفير ${formatBytes(_selectedBytes)} '
          'نهائيًا من جهازك. الملفات المفضلة واللي في مجموعات مش ضمن الاقتراحات أصلًا.',
      confirmLabel: 'نظّف دلوقتي',
    );
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    final result = await CleanupStore.instance.delete(items);
    if (!mounted) return;
    setState(() => _deleting = false);
    AppState.instance.success();
    showSnack(
      context,
      result.failures.isEmpty
          ? 'تم التنظيف وتوفير ${formatBytes(result.freedBytes)}'
          : 'تم توفير ${formatBytes(result.freedBytes)}، و${result.failures.length} عنصر ما اتمسحش',
      error: result.failures.isNotEmpty,
    );
    _scan();
  }

  Widget _groupCard(BuildContext context, CleanupGroup group, int index) {
    final theme = Theme.of(context);
    final allSelected = group.items.every((e) => _selected.contains(e.id));
    return BigAppEntrance(
      index: index,
      child: GlassCard(
        blur: false,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIcon(
                  icon: _iconFor(group.kind),
                  colors: studioGradient(StudioTab.home),
                  size: 42,
                  iconSize: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(group.kind.label, style: theme.textTheme.titleMedium),
                      Text(
                        '${group.kind.description} • ${group.items.length} عنصر • ${formatBytes(group.totalBytes)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () {
                    AppState.instance.tap();
                    setState(() {
                      if (allSelected) {
                        _selected.removeAll(group.items.map((e) => e.id));
                      } else {
                        _selected.addAll(group.items.map((e) => e.id));
                      }
                    });
                  },
                  child: Text(allSelected ? 'إلغاء الكل' : 'تحديد الكل'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final item in group.items.take(8))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${item.reason} • ${formatBytes(item.sizeBytes)}',
                ),
                value: _selected.contains(item.id),
                onChanged: (v) {
                  AppState.instance.tap();
                  setState(() {
                    if (v ?? false) {
                      _selected.add(item.id);
                    } else {
                      _selected.remove(item.id);
                    }
                  });
                },
              ),
            if (group.items.length > 8)
              Text(
                'و${group.items.length - 8} عنصر كمان بنفس النوع…',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = _suggestions;
    final body = LuxuryBackground(
      child: SafeArea(
        bottom: false,
        child: MaxWidthContent(
          child: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
                children: [
                  const BigAppSectionTitle(
                    title: 'تنظيف ذكي',
                    subtitle:
                        'اقتراحات بس، مفيش حاجة هتتمسح من غير ما تأكد بنفسك.',
                  ),
                  const SizedBox(height: 16),
                  if (suggestions == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (suggestions.isEmpty)
                    const EmptyState(
                      icon: Icons.verified_rounded,
                      title: 'جهازك نضيف',
                      subtitle:
                          'مفيش نواتج قديمة ولا مسودات مهجورة ولا مؤقتات تستاهل تتمسح دلوقتي.',
                    )
                  else ...[
                    GlassCard(
                      blur: false,
                      child: Row(
                        children: [
                          const GradientIcon(
                            icon: Icons.cleaning_services_rounded,
                            colors: [Color(0xFF00B894), Color(0xFF00D4FF)],
                            size: 52,
                            iconSize: 26,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ممكن توفّر ${formatBytes(suggestions.totalBytes)}',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                Text(
                                  'من ${suggestions.totalCount} عنصر مقترح',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (final (i, group) in suggestions.groups.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _groupCard(context, group, i),
                      ),
                  ],
                ],
              ),
              if (suggestions != null && !suggestions.isEmpty)
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: PrimaryButton(
                    label: _selected.isEmpty
                        ? 'اختر عناصر للتنظيف'
                        : 'تنظيف ${_selected.length} عنصر • ${formatBytes(_selectedBytes)}',
                    icon: Icons.cleaning_services_rounded,
                    busy: _deleting,
                    busyLabel: 'جارٍ التنظيف…',
                    onPressed: _selected.isEmpty ? null : _confirmDelete,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('تنظيف ذكي')),
      body: body,
    );
  }
}
