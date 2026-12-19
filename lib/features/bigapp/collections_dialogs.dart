import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/file_service.dart';
import 'bigapp_widgets.dart';
import 'collections_models.dart';
import 'collections_store.dart';

/// Batch-rename and manage-collection dialogs (split from
/// collections_widgets.dart to keep files under 400 lines).

/// Batch-rename dialog: pattern «اسم {n}» + start number + live preview.
/// Applies through [CollectionsStore.applyBatchRename] on confirm.
Future<void> showBatchRenameDialog(
  BuildContext context,
  List<OutputRecord> records,
) async {
  if (records.isEmpty) return;
  final patternCtrl = TextEditingController(text: 'ملف {n}');
  final startCtrl = TextEditingController(text: '1');
  final paths = records.map((r) => r.path).toList();
  final existing = {
    for (final rec in AppState.instance.outputs.value)
      if (!paths.contains(rec.path)) rec.name,
  };
  List<RenamePlan> plans() => planBatchRename(
    paths: paths,
    pattern: patternCtrl.text,
    start: int.tryParse(startCtrl.text.trim()) ?? 1,
    existingNames: existing,
  );
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final preview = plans();
        return AlertDialog(
          title: Text('إعادة تسمية ${records.length} ملف'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: patternCtrl,
                  decoration: const InputDecoration(
                    labelText: 'نمط الاسم',
                    hintText: 'مثال: حلقة {n}',
                    helperText: '{n} للرقم، {name} للاسم الأصلي',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: startCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'البدء من رقم',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                Text('معاينة', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                for (final plan in preview.take(6))
                  Text(
                    plan.newName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                if (preview.length > 6)
                  Text(
                    'و${preview.length - 6} ملف كمان…',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تطبيق'),
            ),
          ],
        );
      },
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final failures = await CollectionsStore.instance.applyBatchRename(plans());
  if (!context.mounted) return;
  if (failures.isEmpty) {
    AppState.instance.success();
    showSnack(context, 'تمت إعادة تسمية ${records.length} ملف');
  } else {
    showSnack(
      context,
      'اتسمّى ${records.length - failures.length} ملف، و${failures.length} فشل',
      error: true,
    );
  }
}

/// Manage one collection (rename/delete) — long-press a chip to open.
Future<void> showManageCollectionDialog(
  BuildContext context,
  LibraryCollection collection,
) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline_rounded),
            title: const Text('إعادة تسمية المجموعة'),
            onTap: () => Navigator.pop(ctx, 'rename'),
          ),
          ListTile(
            leading: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
            title: const Text('حذف المجموعة'),
            subtitle: const Text('الملفات نفسها مش هتتمسح'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (action == 'delete') {
    final ok = await showBigAppConfirm(
      context,
      title: 'حذف المجموعة؟',
      message: 'هيتم حذف مجموعة «${collection.name}» بس، الملفات هتفضل موجودة.',
    );
    if (ok) await CollectionsStore.instance.deleteCollection(collection.id);
  } else if (action == 'rename') {
    final ctrl = TextEditingController(text: collection.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تسمية المجموعة'),
        content: TextField(controller: ctrl, autofocus: true),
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
    if (name != null && name.trim().isNotEmpty) {
      await CollectionsStore.instance.renameCollection(collection.id, name);
    }
  }
}
