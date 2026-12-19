import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pdf/reader/reader_state.dart' show readerFileKey;
import 'drafts_models.dart';

/// Loads/deletes drafts from every place they can live (see
/// drafts_models.dart for the format survey) and maintains the sidecar
/// index that gives annotation drafts a name/path/date.
///
/// COORDINATOR WIRING for real names/dates: call
/// [registerAnnotationDraft] from the PDF reader next to its existing
/// `annot_draft_` autosave (pdf_reader_pro.dart draftSaver), and
/// [upsertIndex] from the scanner/video-editor autosaves. Without that,
/// pre-v5 annotation drafts still list — just without name/date.
class DraftsStore {
  DraftsStore._();
  static final DraftsStore instance = DraftsStore._();

  static const String indexPrefsKey = 'bigapp.draft_index.v1';

  /// Folder (under app documents) scanned for `*.json` draft files.
  static const String draftsFolderName = 'AlaaStudioPro/Drafts';

  Future<Map<String, DraftIndexEntry>> _loadIndex(
    SharedPreferences prefs,
  ) async {
    final raw = prefs.getString(indexPrefsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return {};
      final map = <String, DraftIndexEntry>{};
      for (final item in decoded) {
        final entry = DraftIndexEntry.fromJson(item);
        if (entry != null) map[entry.storageKey] = entry;
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveIndex(
    SharedPreferences prefs,
    Map<String, DraftIndexEntry> index,
  ) async {
    await prefs.setString(
      indexPrefsKey,
      jsonEncode(index.values.map((e) => e.toJson()).toList()),
    );
  }

  /// Records/refreshes sidecar metadata for one draft (call on autosave).
  Future<void> upsertIndex(DraftIndexEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    index[entry.storageKey] = DraftIndexEntry(
      storageKey: entry.storageKey,
      kind: entry.kind,
      title: entry.title,
      sourcePath: entry.sourcePath,
      toolId: entry.toolId,
      updatedAtMs: entry.updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      thumbnailPath: entry.thumbnailPath,
    );
    await _saveIndex(prefs, index);
  }

  /// Convenience for the PDF reader: computes the existing
  /// `annot_draft_<fnv>` key from path+size exactly like the reader does.
  Future<void> registerAnnotationDraft({
    required String pdfPath,
    required String pdfName,
    required int sizeBytes,
  }) {
    return upsertIndex(
      DraftIndexEntry(
        storageKey: 'annot_draft_${readerFileKey(pdfPath, sizeBytes)}',
        kind: DraftKind.pdfAnnotations,
        title: pdfName,
        sourcePath: pdfPath,
        toolId: 'pdf_view',
      ),
    );
  }

  /// All drafts, newest first. [includeToolSettings] also lists remembered
  /// per-tool options (off by default: they are settings, not work).
  Future<List<DraftEntry>> load({bool includeToolSettings = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    final drafts = <DraftEntry>[];
    final seen = <String>{};

    for (final key in prefs.getKeys()) {
      final kind = draftKindForPrefsKey(key);
      if (kind == null) continue;
      if (kind == DraftKind.toolSettings && !includeToolSettings) continue;
      final raw = prefs.getString(key);
      final entry = switch (kind) {
        DraftKind.pdfAnnotations => parseAnnotationDraft(
          key,
          raw,
          index: index[key],
        ),
        DraftKind.toolSettings => parseGenericDraft(
          key,
          raw,
          kind: kind,
          index: index[key],
        )?.copyToolSettingsTitle(key),
        _ => parseGenericDraft(key, raw, kind: kind, index: index[key]),
      };
      if (entry != null) {
        drafts.add(entry);
        seen.add(key);
      }
    }

    // Index-only entries whose payload lives in a file the generic scan
    // below may miss (different folder): list them if the file exists.
    for (final meta in index.values) {
      if (seen.contains(meta.storageKey)) continue;
      final file = File(meta.storageKey);
      if (!meta.storageKey.contains('/') || !await file.exists()) continue;
      final stat = await file.stat();
      final entry = parseGenericDraft(
        meta.storageKey,
        await _readCapped(file),
        kind: meta.kind,
        index: meta,
        isFile: true,
        fileModifiedMs: stat.modified.millisecondsSinceEpoch,
        fileSizeBytes: stat.size,
      );
      if (entry != null) {
        drafts.add(entry);
        seen.add(meta.storageKey);
      }
    }

    // JSON draft files in the conventional folder.
    try {
      final docs = await getApplicationDocumentsDirectory();
      // v5: scanner drafts nest under Drafts/scanner/<id>/draft.json and
      // editor projects live in EditorProjects/ — scan both recursively.
      final roots = [
        Directory('${docs.path}/$draftsFolderName'),
        Directory('${docs.path}/AlaaStudioPro/EditorProjects'),
      ];
      for (final dir in roots) {
        if (await dir.exists()) {
          await for (final entity in dir.list(recursive: true)) {
            if (entity is! File || !entity.path.endsWith('.json')) continue;
            if (seen.contains(entity.path)) continue;
            final stat = await entity.stat();
            final name = entity.path.toLowerCase();
            final kind = name.contains('scan')
                ? DraftKind.scanner
                : name.contains('editorprojects') ||
                      name.contains('video') ||
                      name.contains('edit')
                ? DraftKind.videoEdit
                : DraftKind.generic;
            final entry = parseGenericDraft(
              entity.path,
              await _readCapped(entity),
              kind: kind,
              index: index[entity.path],
              isFile: true,
              fileModifiedMs: stat.modified.millisecondsSinceEpoch,
              fileSizeBytes: stat.size,
            );
            if (entry != null) drafts.add(entry);
          }
        }
      }
    } catch (_) {
      // Folder scan is best-effort; prefs drafts above still show.
    }

    return sortDrafts(drafts);
  }

  Future<String?> _readCapped(File file) async {
    try {
      if (await file.length() > 2 * 1024 * 1024) return '{}';
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  /// Deletes one draft payload + its index row. UI must confirm first.
  Future<void> delete(DraftEntry draft) async {
    final prefs = await SharedPreferences.getInstance();
    if (draft.isFile) {
      try {
        await File(draft.storageKey).delete();
      } catch (_) {}
    } else {
      await prefs.remove(draft.storageKey);
    }
    final index = await _loadIndex(prefs);
    if (index.remove(draft.storageKey) != null) {
      await _saveIndex(prefs, index);
    }
  }
}

extension on DraftEntry {
  DraftEntry copyToolSettingsTitle(String key) {
    final toolId = key.substring(kToolSettingsPrefix.length);
    return DraftEntry(
      storageKey: storageKey,
      kind: kind,
      title: 'إعدادات محفوظة: $toolId',
      detail: detail,
      sourcePath: sourcePath,
      toolId: toolId,
      updatedAtMs: updatedAtMs,
      sizeBytes: sizeBytes,
      itemCount: itemCount,
      thumbnailPath: thumbnailPath,
      isFile: isFile,
    );
  }
}
