import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/app_state.dart';
import 'cleanup_models.dart';
import 'collections_store.dart';
import 'drafts_models.dart';
import 'drafts_store.dart';

/// Scans the real sources and executes confirmed cleanup deletions.
/// Nothing here runs automatically: [scan] only reads, and [delete]
/// only acts on the exact candidates the user confirmed in the UI.
class CleanupStore {
  CleanupStore._();
  static final CleanupStore instance = CleanupStore._();

  /// Temp subfolders never suggested: `shared` holds files other apps
  /// shared into us that may not have been consumed yet.
  static const List<String> protectedTempFolders = ['shared'];

  Future<CleanupSuggestions> scan({
    CleanupRules rules = const CleanupRules(),
  }) async {
    await CollectionsStore.instance.load();
    final collections = CollectionsStore.instance.state.value;
    final protected = <String>{
      ...collections.favoritePaths,
      ...collections.assignments.keys,
    };

    final outputs = <CleanupOutputInput>[
      for (final rec in AppState.instance.outputs.value)
        (
          path: rec.path,
          name: rec.name,
          sizeBytes: rec.sizeBytes,
          createdAtMs: rec.createdAtMs,
        ),
    ];

    final drafts = await DraftsStore.instance.load();
    final draftInputs = <CleanupDraftInput>[
      for (final draft in drafts)
        (
          storageKey: draft.storageKey,
          title: draft.title,
          sizeBytes: draft.sizeBytes,
          updatedAtMs: draft.updatedAtMs,
          isFile: draft.isFile,
        ),
    ];

    final tempInputs = <CleanupTempInput>[];
    try {
      final tmp = await getTemporaryDirectory();
      var scanned = 0;
      await for (final entity in tmp.list(recursive: true)) {
        if (entity is! File) continue;
        if (++scanned > 2000) break; // Safety cap on huge caches.
        final relative = entity.path.substring(tmp.path.length);
        if (protectedTempFolders.any(
          (folder) => relative.startsWith('/$folder/'),
        )) {
          continue;
        }
        try {
          final stat = await entity.stat();
          tempInputs.add((
            path: entity.path,
            sizeBytes: stat.size,
            modifiedAtMs: stat.modified.millisecondsSinceEpoch,
          ));
        } catch (_) {}
      }
    } catch (_) {
      // Temp scan is best-effort.
    }

    return buildCleanupSuggestions(
      outputs: outputs,
      drafts: draftInputs,
      tempFiles: tempInputs,
      nowMs: DateTime.now().millisecondsSinceEpoch,
      rules: rules,
      protectedPaths: protected,
    );
  }

  /// Deletes exactly [selected] (already confirmed by the user).
  /// Returns freed bytes and the candidates that failed.
  Future<({int freedBytes, List<CleanupCandidate> failures})> delete(
    List<CleanupCandidate> selected,
  ) async {
    var freed = 0;
    final failures = <CleanupCandidate>[];
    for (final candidate in selected) {
      try {
        switch (candidate.kind) {
          case CleanupKind.oldOutput:
            final rec = AppState.instance.outputs.value
                .where((e) => e.path == candidate.path)
                .firstOrNull;
            if (rec != null) {
              await AppState.instance.removeOutput(rec, deleteFile: true);
            } else if (candidate.path != null) {
              await File(candidate.path!).delete();
            }
          case CleanupKind.oldDraft:
            await DraftsStore.instance.delete(
              DraftEntry(
                storageKey: candidate.prefsKey ?? candidate.path ?? '',
                kind: DraftKind.generic,
                title: candidate.title,
                detail: '',
                isFile: candidate.prefsKey == null,
              ),
            );
          case CleanupKind.tempCache:
            if (candidate.path != null) {
              await File(candidate.path!).delete();
            }
        }
        freed += candidate.sizeBytes;
      } catch (_) {
        failures.add(candidate);
      }
    }
    return (freedBytes: freed, failures: failures);
  }
}
