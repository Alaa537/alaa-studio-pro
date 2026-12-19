import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import '../pdf/pdf_viewer_screen.dart';

/// مكتبتي — every produced file in one place.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _filter = 'all';
  String _sort = 'date'; // date | size | name
  int? _totalBytes;

  @override
  void initState() {
    super.initState();
    _loadTotal();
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
    if (_filter != 'all') {
      list = list.where((e) => e.kind == _filter).toList();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مكتبتي 📂')),
      body: LuxuryBackground(
        child: SafeArea(
          child: ValueListenableBuilder<List<OutputRecord>>(
            valueListenable: AppState.instance.outputs,
            builder: (context, outputs, _) {
              final list = _visible(outputs);
              return ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
                children: [
                  GlassCard(
                    child: Row(
                      children: [
                        const GradientIcon(
                          icon: Icons.folder_special_rounded,
                          colors: [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
                          size: 54,
                          iconSize: 28,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${outputs.length} ملف',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                _totalBytes == null
                                    ? 'جارٍ حساب المساحة…'
                                    : 'المساحة المستخدمة: ${formatBytes(_totalBytes!)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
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
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (list.isEmpty)
                    const EmptyState(
                      icon: Icons.folder_open_rounded,
                      title: 'المكتبة فاضية لسه',
                      subtitle:
                          'أي ملف هتنتجه من الاستوديوهات هيظهر هنا تلقائيًا.',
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
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, OutputRecord rec) {
    final tab = switch (rec.kind) {
      'pdf' => StudioTab.pdf,
      'video' || 'audio' => StudioTab.video,
      _ => StudioTab.image,
    };
    final icon = switch (rec.kind) {
      'pdf' => Icons.picture_as_pdf_rounded,
      'video' => Icons.movie_rounded,
      'audio' => Icons.audiotrack_rounded,
      'image' => Icons.image_rounded,
      _ => Icons.text_snippet_rounded,
    };
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => _open(context, rec),
      child: Row(
        children: [
          if (rec.kind == 'image')
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(rec.path),
                width: 52,
                height: 52,
                fit: BoxFit.cover,
              ),
            )
          else
            GradientIcon(
              icon: icon,
              colors: studioGradient(tab),
              size: 52,
              iconSize: 26,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rec.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatBytes(rec.sizeBytes)} • ${formatDate(rec.createdAtMs)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'خيارات',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) => _action(context, rec, v),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'open',
                child: ListTile(
                  leading: Icon(Icons.open_in_new_rounded),
                  title: Text('فتح'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'share',
                child: ListTile(
                  leading: Icon(Icons.share_rounded),
                  title: Text('مشاركة'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'saveas',
                child: ListTile(
                  leading: Icon(Icons.save_alt_rounded),
                  title: Text('حفظ باسم'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'rename',
                child: ListTile(
                  leading: Icon(Icons.drive_file_rename_outline_rounded),
                  title: Text('إعادة تسمية'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  title: Text('حذف'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, OutputRecord rec) {
    if (rec.kind == 'pdf') {
      Navigator.push(
        context,
        fadeThroughRoute(PdfViewerScreen(path: rec.path, name: rec.name)),
      );
    } else if (rec.kind == 'image') {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Image.file(File(rec.path), fit: BoxFit.contain),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  rec.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (rec.kind == 'text') {
      _showText(context, rec);
    } else {
      shareFile(rec.path).catchError((Object e) {
        if (context.mounted) showError(context, e, 'فتح الملف');
      });
    }
  }

  Future<void> _showText(BuildContext context, OutputRecord rec) async {
    String content;
    try {
      content = await File(rec.path).readAsString();
    } catch (_) {
      content = 'تعذر قراءة الملف.';
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.75,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  rec.name,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: SelectableText(content),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _action(
    BuildContext context,
    OutputRecord rec,
    String action,
  ) async {
    try {
      switch (action) {
        case 'open':
          _open(context, rec);
        case 'share':
          await shareFile(rec.path);
        case 'saveas':
          final ok = await saveAs(rec.path, rec.name, mimeFor(rec.path));
          if (ok && context.mounted) {
            showSnack(context, 'تم الحفظ في المكان اللي اخترته ✅');
          }
        case 'rename':
          await _rename(context, rec);
        case 'delete':
          await _delete(context, rec);
      }
    } catch (e) {
      if (context.mounted) showError(context, e, 'تنفيذ العملية');
    }
  }

  Future<void> _rename(BuildContext context, OutputRecord rec) async {
    final dot = rec.name.lastIndexOf('.');
    final base = dot > 0 ? rec.name.substring(0, dot) : rec.name;
    final ext = dot > 0 ? rec.name.substring(dot) : '';
    final ctrl = TextEditingController(text: base);
    final newBase = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تسمية'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'الاسم الجديد',
            suffixText: ext,
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (newBase == null || newBase.trim().isEmpty || !context.mounted) {
      return;
    }
    final clean = newBase.trim().replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    await AppState.instance.renameOutput(rec, '$clean$ext');
    if (context.mounted) showSnack(context, 'تم تغيير الاسم ✅');
  }

  Future<void> _delete(BuildContext context, OutputRecord rec) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الملف؟'),
        content: Text('هيتم حذف «${rec.name}» نهائيًا من جهازك.'),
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
    await AppState.instance.removeOutput(rec, deleteFile: true);
    await _loadTotal();
    if (context.mounted) showSnack(context, 'تم حذف الملف 🗑️');
  }
}
