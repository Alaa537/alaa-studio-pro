import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'collections_models.dart';
import 'collections_store.dart';

/// Library collections UI: filter chips, favorite toggle, assign-to-
/// collection sheet (multi-select friendly), create/rename/delete and
/// the batch-rename dialog. All state goes through [CollectionsStore].

/// Horizontal filter bar: الكل / المفضلة / collections (color dot) /
/// tags / «مجموعة جديدة». [onChanged] receives the chosen filter; the
/// library applies `filter.matches(state, path)` to its list.
class CollectionsBar extends StatelessWidget {
  const CollectionsBar({
    super.key,
    required this.filter,
    required this.onChanged,
  });

  final CollectionFilter filter;
  final ValueChanged<CollectionFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CollectionsState>(
      valueListenable: CollectionsStore.instance.state,
      builder: (context, state, _) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('الكل'),
                selected: filter.isAll,
                onSelected: (_) => onChanged(const CollectionFilter.all()),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                avatar: const Icon(Icons.star_rounded, size: 18),
                label: Text('المفضلة (${state.favoritePaths.length})'),
                selected: filter.type == 'favorites',
                onSelected: (_) =>
                    onChanged(const CollectionFilter.favorites()),
              ),
              for (final collection in state.collections) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: CircleAvatar(
                    radius: 7,
                    backgroundColor: Color(collection.colorArgb),
                  ),
                  label: Text(
                    '${collection.name} (${state.countIn(collection.id)})',
                  ),
                  selected:
                      filter.type == 'collection' &&
                      filter.value == collection.id,
                  onSelected: (_) =>
                      onChanged(CollectionFilter.collection(collection.id)),
                ),
              ],
              for (final tag in state.allTags) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.sell_rounded, size: 16),
                  label: Text(tag),
                  selected: filter.type == 'tag' && filter.value == tag,
                  onSelected: (_) => onChanged(CollectionFilter.tag(tag)),
                ),
              ],
              const SizedBox(width: 8),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: const Text('مجموعة جديدة'),
                onPressed: () async {
                  AppState.instance.tap();
                  await showCreateCollectionDialog(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Star toggle for one library file.
class FavoritePathButton extends StatelessWidget {
  const FavoritePathButton({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CollectionsState>(
      valueListenable: CollectionsStore.instance.state,
      builder: (context, state, _) {
        final favorite = state.favoritePaths.contains(path);
        return IconButton(
          tooltip: favorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
          icon: Icon(
            favorite ? Icons.star_rounded : Icons.star_border_rounded,
            color: favorite ? AppColors.gold : null,
          ),
          onPressed: () {
            AppState.instance.tap();
            CollectionsStore.instance.toggleFavorite(path);
          },
        );
      },
    );
  }
}

/// Create-collection dialog (name + color). Returns the new collection.
Future<LibraryCollection?> showCreateCollectionDialog(
  BuildContext context,
) async {
  final nameCtrl = TextEditingController();
  var color = kCollectionColors.first;
  final created = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('مجموعة جديدة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'اسم المجموعة',
                hintText: 'مثال: شغل العميل',
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                for (final c in kCollectionColors)
                  GestureDetector(
                    onTap: () => setState(() => color = c),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color == c
                              ? AppColors.gold
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: color == c
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 20,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إنشاء'),
          ),
        ],
      ),
    ),
  );
  if (created != true || nameCtrl.text.trim().isEmpty) return null;
  return CollectionsStore.instance.createCollection(nameCtrl.text, color);
}

/// Bottom sheet assigning [paths] (one file or a multi-selection) to
/// collections, with inline creation. Applies on «حفظ».
Future<void> showAssignToCollectionSheet(
  BuildContext context,
  List<String> paths,
) async {
  await CollectionsStore.instance.load();
  if (!context.mounted) return;
  final state = CollectionsStore.instance.state.value;
  final selected = <String>{
    for (final path in paths) ...?state.assignments[path],
  };
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final current = CollectionsStore.instance.state.value;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  paths.length == 1
                      ? 'إضافة لمجموعة'
                      : 'إضافة ${paths.length} ملف لمجموعة',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (current.collections.isEmpty)
                  const Text('لسه مفيش مجموعات، اعمل أول مجموعة دلوقتي.')
                else
                  for (final collection in current.collections)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: CircleAvatar(
                        radius: 9,
                        backgroundColor: Color(collection.colorArgb),
                      ),
                      title: Text(collection.name),
                      value: selected.contains(collection.id),
                      onChanged: (v) => setState(() {
                        if (v ?? false) {
                          selected.add(collection.id);
                        } else {
                          selected.remove(collection.id);
                        }
                      }),
                    ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.add_rounded),
                  title: const Text('مجموعة جديدة'),
                  onTap: () async {
                    final created = await showCreateCollectionDialog(ctx);
                    if (created != null) {
                      setState(() => selected.add(created.id));
                    }
                  },
                ),
                const SizedBox(height: 8),
                PrimaryButton(
                  label: 'حفظ',
                  icon: Icons.check_rounded,
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (saved == true) {
    await CollectionsStore.instance.assign(paths, selected, replace: true);
    if (context.mounted) showSnack(context, 'تم تحديث المجموعات');
  }
}
