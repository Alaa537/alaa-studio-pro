import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'scan_models.dart';

/// Scanner draft persistence (v5 part 3) — the contract the drafts
/// center reads:
///
/// ```
/// <appDocuments>/AlaaStudioPro/Drafts/scanner/
///   <draftId>/
///     draft.json        ScanDraft JSON, schema version 1, kind=scanner
///     pages/<pageId>.jpg  original page images (untouched)
/// ```
///
/// `draft.json` fields: version, kind, id, title, createdAtMs,
/// updatedAtMs, pageSize (a4|fit), marginPt, qualityIndex (0..2),
/// exportedPath (nullable), pages[] each {id, file, crop:[l,t,r,b],
/// rotation (0..3 quarter turns), mode (original|document|gray|bw)}.
/// Page `file` is a bare file name inside `pages/`, never absolute.
class ScanDraftStore {
  ScanDraftStore._();
  static final ScanDraftStore instance = ScanDraftStore._();

  Future<Directory> _root() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/AlaaStudioPro/Drafts/scanner');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> draftDir(String draftId) async {
    final root = await _root();
    final dir = Directory('${root.path}/$draftId');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> pageFile(String draftId, ScanPageData page) async {
    final dir = await draftDir(draftId);
    return File('${dir.path}/pages/${page.fileName}');
  }

  /// All drafts with at least the JSON present, newest first.
  Future<List<ScanDraft>> listDrafts() async {
    final root = await _root();
    final drafts = <ScanDraft>[];
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      final json = File('${entry.path}/draft.json');
      if (!await json.exists()) continue;
      try {
        drafts.add(ScanDraft.decode(await json.readAsString()));
      } catch (_) {
        // Corrupt draft folder: skip it, never crash the list.
      }
    }
    drafts.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return drafts;
  }

  Future<ScanDraft?> load(String draftId) async {
    final dir = await draftDir(draftId);
    final json = File('${dir.path}/draft.json');
    if (!await json.exists()) return null;
    try {
      return ScanDraft.decode(await json.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// Autosave: writes draft.json atomically-ish (temp + rename) and
  /// stamps updatedAtMs.
  Future<void> save(ScanDraft draft) async {
    draft.updatedAtMs = DateTime.now().millisecondsSinceEpoch;
    final dir = await draftDir(draft.id);
    final tmp = File('${dir.path}/draft.json.tmp');
    await tmp.writeAsString(draft.encode(), flush: true);
    await tmp.rename('${dir.path}/draft.json');
  }

  /// Copies a captured/imported image into the draft as a new page.
  /// The copy keeps the original bytes; edits stay in the JSON.
  Future<ScanPageData> addPageFromFile(
    ScanDraft draft,
    String sourcePath,
  ) async {
    final dir = await draftDir(draft.id);
    final pagesDir = Directory('${dir.path}/pages');
    if (!await pagesDir.exists()) await pagesDir.create(recursive: true);
    final pageId =
        'page_${DateTime.now().millisecondsSinceEpoch}_${draft.pages.length}';
    final ext = sourcePath.split('.').last.toLowerCase();
    final safeExt = ['jpg', 'jpeg', 'png', 'webp'].contains(ext) ? ext : 'jpg';
    final fileName = '$pageId.$safeExt';
    await File(sourcePath).copy('${pagesDir.path}/$fileName');
    final page = ScanPageData(id: pageId, fileName: fileName);
    draft.pages.add(page);
    await save(draft);
    return page;
  }

  Future<void> removePage(ScanDraft draft, ScanPageData page) async {
    draft.pages.removeWhere((p) => p.id == page.id);
    try {
      final file = await pageFile(draft.id, page);
      if (await file.exists()) await file.delete();
    } catch (_) {}
    await save(draft);
  }

  Future<void> deleteDraft(String draftId) async {
    final dir = await draftDir(draftId);
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
