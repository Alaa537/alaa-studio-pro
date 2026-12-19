import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/file_service.dart';
import '../../core/player/pro_player.dart';
import '../../core/widgets.dart';
import '../bigapp/collections_dialogs.dart';
import '../bigapp/collections_models.dart';
import '../bigapp/collections_store.dart';
import '../bigapp/collections_widgets.dart';
import '../editor/edit_studio_screen.dart';
import '../home/widgets/media_open.dart';

part 'library_items.dart';

/// مكتبتي — every produced file: filters, search, multi-select
/// share/delete, open in reader/ProPlayer/preview, thumbnails.
/// [embedded] drops Scaffold/AppBar for the shell tab.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _filter = 'all';
  String _sort = 'date'; // date | size | name
  String _query = '';
  CollectionFilter _collection = const CollectionFilter.all();
  int? _totalBytes;
  final Set<String> _selected = {}; // paths; non-empty = selection mode

  bool get _selecting => _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadTotal();
    CollectionsStore.instance.load();
  }

  Future<void> _loadTotal() async {
    try {
      final total = await OutputDirs.totalBytes();
      if (mounted) setState(() => _totalBytes = total);
    } catch (_) {
      if (mounted) setState(() => _totalBytes = 0);
    }
  }

  List<OutputRecord> _visible(List<OutputRecord> all) {
    var list = all.where((e) => File(e.path).existsSync()).toList();
    final collections = CollectionsStore.instance.state.value;
    list = list.where((e) => _collection.matches(collections, e.path)).toList();
    if (_filter != 'all') {
      list = list.where((e) => e.kind == _filter).toList();
    }
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((e) => e.name.toLowerCase().contains(q)).toList();
    }
    switch (_sort) {
      case 'size':
        list.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      case 'name':
        list.sort((a, b) => a.name.compareTo(b.name));
      default:
        list.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    }
    return list;
  }

  void _toggleSelect(OutputRecord rec) {
    AppState.instance.tap();
    setState(() {
      if (!_selected.remove(rec.path)) _selected.add(rec.path);
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = LuxuryBackground(
      child: SafeArea(
        bottom: false,
        child: ValueListenableBuilder<List<OutputRecord>>(
          valueListenable: AppState.instance.outputs,
          builder: (context, outputs, _) {
            final list = _visible(outputs);
            return Stack(
              children: [
                ListView(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    widget.embedded ? 14 : 10,
                    18,
                    _selecting ? 110 : 36,
                  ),
                  children: [
                    if (widget.embedded) ...[
                      Text(
                        'مكتبتي',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 14),
                    ],
                    _summaryCard(context, outputs.length),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'ابحث في ملفاتك…',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (label, value) in [
                          ('الكل', 'all'),
                          ('PDF', 'pdf'),
                          ('فيديو', 'video'),
                          ('صور', 'image'),
                          ('صوت', 'audio'),
                          ('نص', 'text'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == value,
                            onSelected: (_) => setState(() => _filter = value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    CollectionsBar(
                      filter: _collection,
                      onChanged: (f) => setState(() => _collection = f),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'ترتيب حسب:',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(width: 10),
                        for (final (label, value) in [
                          ('الأحدث', 'date'),
                          ('الحجم', 'size'),
                          ('الاسم', 'name'),
                        ]) ...[
                          ChoiceChip(
                            label: Text(label),
                            selected: _sort == value,
                            onSelected: (_) => setState(() => _sort = value),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (list.any(
                              (e) => e.kind == 'video' || e.kind == 'audio',
                            ) &&
                            !_selecting)
                          TextButton.icon(
                            onPressed: () => _playAll(context, list),
                            icon: const Icon(
                              Icons.playlist_play_rounded,
                              size: 19,
                            ),
                            label: const Text('شغّل الكل'),
                          ),
                        if (list.isNotEmpty && !_selecting)
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _selected.add(list.first.path)),
                            icon: const Icon(Icons.checklist_rounded, size: 19),
                            label: const Text('تحديد'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (list.isEmpty)
                      EmptyState(
                        icon: Icons.folder_open_rounded,
                        title: _query.isEmpty && _filter == 'all'
                            ? 'المكتبة فاضية لسه'
                            : 'مفيش ملفات مطابقة',
                        subtitle: _query.isEmpty && _filter == 'all'
                            ? 'أي ملف هتنتجه من الاستوديوهات هيظهر هنا تلقائيًا.'
                            : 'جرّب كلمة بحث أو فلتر مختلف.',
                      )
                    else
                      for (final (i, rec) in list.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: FadeSlideIn(
                            index: i,
                            child: _tile(context, rec),
                          ),
                        ),
                  ],
                ),
                if (_selecting)
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 14,
                    child: _selectionBar(context, list),
                  ),
              ],
            );
          },
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('مكتبتي')),
      body: body,
    );
  }

  Widget _selectionBar(BuildContext context, List<OutputRecord> visible) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.5),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Text(
            'تم تحديد ${_selected.length}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'تحديد الكل',
            icon: const Icon(Icons.select_all_rounded, color: Colors.white),
            onPressed: () =>
                setState(() => _selected.addAll(visible.map((e) => e.path))),
          ),
          IconButton(
            tooltip: 'إضافة لمجموعة',
            icon: const Icon(Icons.folder_special_rounded, color: Colors.white),
            onPressed: () =>
                showAssignToCollectionSheet(context, _selected.toList()),
          ),
          IconButton(
            tooltip: 'إعادة تسمية دفعة',
            icon: const Icon(
              Icons.drive_file_rename_outline_rounded,
              color: Colors.white,
            ),
            onPressed: () => showBatchRenameDialog(
              context,
              AppState.instance.outputs.value
                  .where((e) => _selected.contains(e.path))
                  .toList(),
            ),
          ),
          IconButton(
            tooltip: 'مشاركة المحدد',
            icon: const Icon(Icons.share_rounded, color: Colors.white),
            onPressed: () => _shareSelected(context),
          ),
          IconButton(
            tooltip: 'حذف المحدد',
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
            onPressed: () => _deleteSelected(context),
          ),
          IconButton(
            tooltip: 'إلغاء التحديد',
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => setState(_selected.clear),
          ),
        ],
      ),
    );
  }

  void _playAll(BuildContext context, List<OutputRecord> list) {
    final media = list
        .where((e) => e.kind == 'video' || e.kind == 'audio')
        .toList();
    if (media.isEmpty) return;
    Navigator.push(
      context,
      fadeThroughRoute(
        Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('قائمة التشغيل'),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: ProPlayer.playlist(
                items: [
                  for (final e in media)
                    ProPlayerItem(
                      e.path,
                      name: e.name,
                      isAudio: e.kind == 'audio',
                    ),
                ],
                autoPlay: true,
                onEditRequested: (p) => Navigator.push(
                  context,
                  fadeThroughRoute(EditStudioScreen(p)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _shareSelected(BuildContext context) async {
    final paths = _selected.toList();
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [for (final p in paths) XFile(p)],
          text: 'تم إنشاؤه بـ Alaa Studio Pro ✨',
          subject: 'Alaa Studio Pro',
        ),
      );
      if (mounted) setState(_selected.clear);
    } catch (e) {
      if (context.mounted) showError(context, e, 'المشاركة');
    }
  }

  Future<void> _deleteSelected(BuildContext context) async {
    final count = _selected.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الملفات المحددة؟'),
        content: Text('هيتم حذف $count ملف نهائيًا من جهازك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final records = AppState.instance.outputs.value
        .where((e) => _selected.contains(e.path))
        .toList();
    for (final rec in records) {
      await AppState.instance.removeOutput(rec, deleteFile: true);
    }
    if (!mounted) return;
    setState(_selected.clear);
    await _loadTotal();
    if (context.mounted) showSnack(context, 'تم حذف $count ملف 🗑️');
  }
}
