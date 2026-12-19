part of 'library_screen.dart';

extension _LibraryItems on _LibraryScreenState {
  Widget _summaryCard(BuildContext context, int count) {
    return GlassCard(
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
                  '$count ملف',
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
    );
  }

  Widget _tile(BuildContext context, OutputRecord rec) {
    final selected = _selected.contains(rec.path);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => _selecting
          ? _toggleSelect(rec)
          : openMediaFile(
              context,
              path: rec.path,
              name: rec.name,
              kind: rec.kind,
            ),
      onLongPress: () => _toggleSelect(rec),
      child: Row(
        children: [
          Stack(
            children: [
              FileThumb(path: rec.path, kind: rec.kind, size: 52),
              if (selected)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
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
          if (_selecting)
            Checkbox(value: selected, onChanged: (_) => _toggleSelect(rec))
          else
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

  Future<void> _action(
    BuildContext context,
    OutputRecord rec,
    String action,
  ) async {
    try {
      switch (action) {
        case 'open':
          openMediaFile(
            context,
            path: rec.path,
            name: rec.name,
            kind: rec.kind,
          );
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
