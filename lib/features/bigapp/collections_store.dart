import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_state.dart';
import 'collections_models.dart';

/// Persists [CollectionsState] as one JSON blob in shared_preferences
/// (`bigapp.library_collections.v1`) and exposes it as a [ValueNotifier]
/// so the library rebuilds on change, like AppState.outputs does.
///
/// COORDINATOR WIRING (library_screen.dart):
/// - `await CollectionsStore.instance.load()` once (AppState.load or the
///   library initState), then filter `_visible()` with
///   `filter.matches(state, rec.path)`.
/// - Selection bar gains: «مجموعة» → showAssignToCollectionSheet(paths),
///   «إعادة تسمية» → showBatchRenameDialog(records).
/// - Tile menu gains favorite toggle + tags; call
///   `state.renamePaths({old: new})` after any single rename too (the
///   store helpers below already do it for batch rename).
class CollectionsStore {
  CollectionsStore._();
  static final CollectionsStore instance = CollectionsStore._();

  static const String prefsKey = 'bigapp.library_collections.v1';

  final ValueNotifier<CollectionsState> state = ValueNotifier(
    CollectionsState.empty,
  );
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    state.value = CollectionsState.decode(prefs.getString(prefsKey));
  }

  Future<void> _save(CollectionsState next) async {
    state.value = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, next.encode());
  }

  /// Creates a collection and returns it (id = creation timestamp based).
  Future<LibraryCollection> createCollection(
    String name,
    int colorArgb,
  ) async {
    await load();
    final now = DateTime.now();
    final collection = LibraryCollection(
      id: 'col_${now.millisecondsSinceEpoch}',
      name: name.trim(),
      colorArgb: colorArgb,
      createdAtMs: now.millisecondsSinceEpoch,
    );
    await _save(state.value.addCollection(collection));
    return collection;
  }

  Future<void> renameCollection(String id, String name) async {
    await load();
    await _save(state.value.renameCollection(id, name.trim()));
  }

  Future<void> deleteCollection(String id) async {
    await load();
    await _save(state.value.deleteCollection(id));
  }

  Future<void> toggleFavorite(String path) async {
    await load();
    await _save(state.value.toggleFavorite(path));
  }

  Future<void> assign(
    Iterable<String> paths,
    Iterable<String> collectionIds, {
    bool replace = false,
  }) async {
    await load();
    await _save(state.value.assign(paths, collectionIds, replace: replace));
  }

  Future<void> setTags(String path, Iterable<String> tags) async {
    await load();
    await _save(state.value.setTags(path, tags));
  }

  /// Applies a batch-rename plan: renames through AppState (so the
  /// library records follow) and re-keys collections/favorites/tags.
  /// Returns the plans that failed; successful ones are already applied.
  /// [renameOne] is injectable for tests / alternate record stores.
  Future<List<RenamePlan>> applyBatchRename(
    List<RenamePlan> plans, {
    Future<void> Function(RenamePlan plan)? renameOne,
  }) async {
    await load();
    final failures = <RenamePlan>[];
    final moved = <String, String>{};
    for (final plan in plans) {
      if (plan.isNoop) continue;
      try {
        if (renameOne != null) {
          await renameOne(plan);
        } else {
          final rec = AppState.instance.outputs.value
              .where((e) => e.path == plan.oldPath)
              .firstOrNull;
          if (rec == null) {
            failures.add(plan);
            continue;
          }
          await AppState.instance.renameOutput(rec, plan.newName);
        }
        moved[plan.oldPath] = plan.newPath;
      } catch (_) {
        failures.add(plan);
      }
    }
    if (moved.isNotEmpty) {
      await _save(state.value.renamePaths(moved));
    }
    return failures;
  }

  /// Keeps the mapping honest after deletions elsewhere.
  Future<void> pruneMissing() async {
    await load();
    final existing = {
      for (final rec in AppState.instance.outputs.value) rec.path,
    };
    await _save(state.value.pruneMissing(existing));
  }
}
