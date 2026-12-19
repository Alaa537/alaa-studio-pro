import 'dart:convert';

/// Draft-center models + tolerant parsers (pure Dart, unit-tested).
///
/// WHAT ACTUALLY EXISTS in v4.1 (verified by reading the code):
/// 1. PDF annotation drafts — shared_preferences key
///    `annot_draft_<fnv1a8(path|size)>`, value JSON
///    `{"v":1,"items":[{id,kind,page,points:[[x,y]..],color,width,
///    opacity,text?,fontSize}]}` (annotation_models.dart). It stores NO
///    file path, name or date — the key hash is one-way. That is why the
///    sidecar index below exists: from v5 the reader registers
///    key → path/name/date on autosave, and older drafts still list with
///    an honest «ملف غير معروف» instead of a fabricated name/date.
/// 2. Per-tool settings — `tool_settings_v1::<toolId>` JSON maps
///    (tool_scaffold.dart). These are remembered options, not drafts, so
///    they are excluded unless explicitly requested.
/// 3. Player resume positions — `pro_player_pos_v1::<path>` int ms.
///    Not a draft; excluded.
/// 4. NO video-editor project draft and NO scanner draft exist yet.
///
/// EXPECTED v5 FORMATS (parallel teams) — the generic parser accepts any
/// of these without code changes here:
/// - prefs keys starting with [kVideoDraftPrefixes] / [kScannerDraftPrefixes]
/// - JSON files under `<docs>/AlaaStudioPro/Drafts/*.json`
/// - JSON fields (any subset): title|name, sourcePath|path|filePath|
///   inputPath, toolId|tool, updatedAtMs|updatedAt|modifiedAt (ms, seconds
///   or ISO-8601), pages|clips|items|segments (list → count),
///   thumbnailPath|thumbPath.

enum DraftKind { pdfAnnotations, videoEdit, scanner, toolSettings, generic }

extension DraftKindX on DraftKind {
  String get label => switch (this) {
    DraftKind.pdfAnnotations => 'تعليقات PDF',
    DraftKind.videoEdit => 'تعديل فيديو',
    DraftKind.scanner => 'ماسح مستندات',
    DraftKind.toolSettings => 'إعدادات أداة',
    DraftKind.generic => 'مسودة',
  };
}

const List<String> kAnnotationDraftPrefix = ['annot_draft_'];
const List<String> kVideoDraftPrefixes = [
  'video_draft_',
  'vid_draft_',
  'editor_draft_',
  'video_project_',
];
const List<String> kScannerDraftPrefixes = [
  'scan_draft_',
  'scanner_draft_',
  'doc_scan_',
  'scan_session_',
];
const String kToolSettingsPrefix = 'tool_settings_v1::';

/// Sidecar metadata that gives a draft a name/path/date. Stored by
/// DraftsStore under `bigapp.draft_index.v1`; written on autosave via
/// `DraftsStore.upsertIndex` / `registerAnnotationDraft`.
class DraftIndexEntry {
  const DraftIndexEntry({
    required this.storageKey,
    required this.kind,
    this.title,
    this.sourcePath,
    this.toolId,
    this.updatedAtMs,
    this.thumbnailPath,
  });

  /// Prefs key or absolute file path of the draft payload.
  final String storageKey;
  final DraftKind kind;
  final String? title;
  final String? sourcePath;
  final String? toolId;
  final int? updatedAtMs;
  final String? thumbnailPath;

  Map<String, Object?> toJson() => {
    'key': storageKey,
    'kind': kind.name,
    if (title != null) 'title': title,
    if (sourcePath != null) 'sourcePath': sourcePath,
    if (toolId != null) 'toolId': toolId,
    if (updatedAtMs != null) 'updatedAtMs': updatedAtMs,
    if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
  };

  static DraftIndexEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key'];
    if (key is! String || key.isEmpty) return null;
    return DraftIndexEntry(
      storageKey: key,
      kind: DraftKind.values.firstWhere(
        (k) => k.name == raw['kind'],
        orElse: () => DraftKind.generic,
      ),
      title: raw['title'] as String?,
      sourcePath: raw['sourcePath'] as String?,
      toolId: raw['toolId'] as String?,
      updatedAtMs: (raw['updatedAtMs'] as num?)?.toInt(),
      thumbnailPath: raw['thumbnailPath'] as String?,
    );
  }
}

/// One row in «كمّل شغلك».
class DraftEntry {
  const DraftEntry({
    required this.storageKey,
    required this.kind,
    required this.title,
    required this.detail,
    this.sourcePath,
    this.toolId,
    this.updatedAtMs,
    this.sizeBytes = 0,
    this.itemCount,
    this.thumbnailPath,
    this.isFile = false,
  });

  /// Prefs key, or absolute path when [isFile].
  final String storageKey;
  final DraftKind kind;
  final String title;

  /// Human preview line, e.g. «12 تعليق على 3 صفحات».
  final String detail;
  final String? sourcePath;
  final String? toolId;

  /// Null when the format never stored a date (pre-v5 annotation drafts).
  final int? updatedAtMs;
  final int sizeBytes;
  final int? itemCount;
  final String? thumbnailPath;
  final bool isFile;

  bool get hasKnownSource => sourcePath != null && sourcePath!.isNotEmpty;
}

String _baseName(String path) => path.split(RegExp(r'[/\\]')).last;

int? _parseTimestamp(Object? v) {
  if (v is num) {
    final n = v.toInt();
    if (n <= 0) return null;
    // Seconds since epoch vs milliseconds: 1e11 ms ≈ year 5138, so any
    // plausible seconds value is < 1e11 and any ms value is > 1e11.
    return n < 100000000000 ? n * 1000 : n;
  }
  if (v is String) {
    return DateTime.tryParse(v)?.millisecondsSinceEpoch;
  }
  return null;
}

String? _firstString(Map<dynamic, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return null;
}

int? _firstCount(Map<dynamic, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is List) return v.length;
    if (v is num) return v.toInt();
  }
  return null;
}

/// Parses a v4.1 annotation draft. Returns null for empty/corrupt drafts
/// (an empty annotation document is not work worth resuming).
DraftEntry? parseAnnotationDraft(
  String key,
  String? raw, {
  DraftIndexEntry? index,
}) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final items = decoded['items'];
    if (items is! List || items.isEmpty) return null;
    final pages = <int>{};
    String? firstText;
    for (final item in items) {
      if (item is Map) {
        final page = item['page'];
        if (page is num) pages.add(page.toInt());
        final text = item['text'];
        if (firstText == null && text is String && text.trim().isNotEmpty) {
          firstText = text.trim();
        }
      }
    }
    final source = index?.sourcePath;
    return DraftEntry(
      storageKey: key,
      kind: DraftKind.pdfAnnotations,
      title:
          index?.title ??
          (source != null ? _baseName(source) : 'تعليقات على ملف PDF'),
      detail:
          '${items.length} تعليق على ${pages.length} صفحة'
          '${firstText != null ? ' — «$firstText»' : ''}'
          '${source == null ? ' — افتح الملف الأصلي عشان تكمل' : ''}',
      sourcePath: source,
      toolId: index?.toolId ?? 'pdf_view',
      updatedAtMs: index?.updatedAtMs,
      sizeBytes: raw.length,
      itemCount: items.length,
      thumbnailPath: index?.thumbnailPath,
    );
  } catch (_) {
    return null;
  }
}

/// Tolerant parser for video-editor / scanner / generic JSON drafts.
DraftEntry? parseGenericDraft(
  String storageKey,
  String? raw, {
  required DraftKind kind,
  DraftIndexEntry? index,
  bool isFile = false,
  int? fileModifiedMs,
  int fileSizeBytes = 0,
}) {
  if (raw == null || raw.isEmpty) return null;
  Map<dynamic, dynamic> j = const {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) j = decoded;
  } catch (_) {
    // Non-JSON payload: still list it (title from index/file name) so the
    // user can delete it; resume is the owning team's callback problem.
  }
  final source =
      index?.sourcePath ??
      _firstString(j, ['sourcePath', 'path', 'filePath', 'inputPath']);
  final count = _firstCount(j, ['pages', 'clips', 'items', 'segments']);
  final countLabel = switch (kind) {
    DraftKind.scanner => 'صفحة ممسوحة',
    DraftKind.videoEdit => 'مقطع',
    _ => 'عنصر',
  };
  return DraftEntry(
    storageKey: storageKey,
    kind: kind,
    title:
        index?.title ??
        _firstString(j, ['title', 'name']) ??
        (source != null
            ? _baseName(source)
            : isFile
            ? _baseName(storageKey)
            : kind.label),
    detail: count != null ? '$count $countLabel' : kind.label,
    sourcePath: source,
    toolId: index?.toolId ?? _firstString(j, ['toolId', 'tool']),
    updatedAtMs:
        index?.updatedAtMs ??
        _parseTimestamp(j['updatedAtMs'] ?? j['updatedAt'] ?? j['modifiedAt']) ??
        fileModifiedMs,
    sizeBytes: isFile ? fileSizeBytes : raw.length,
    itemCount: count,
    thumbnailPath:
        index?.thumbnailPath ?? _firstString(j, ['thumbnailPath', 'thumbPath']),
    isFile: isFile,
  );
}

/// Which kind a prefs key belongs to, or null when it is not a draft key.
DraftKind? draftKindForPrefsKey(String key) {
  bool hasAny(List<String> prefixes) => prefixes.any(key.startsWith);
  if (hasAny(kAnnotationDraftPrefix)) return DraftKind.pdfAnnotations;
  if (hasAny(kVideoDraftPrefixes)) return DraftKind.videoEdit;
  if (hasAny(kScannerDraftPrefixes)) return DraftKind.scanner;
  if (key.startsWith(kToolSettingsPrefix)) return DraftKind.toolSettings;
  return null;
}

/// Newest first; unknown dates sink to the bottom (never guessed).
List<DraftEntry> sortDrafts(List<DraftEntry> drafts) {
  final sorted = [...drafts];
  sorted.sort((a, b) {
    final at = a.updatedAtMs;
    final bt = b.updatedAtMs;
    if (at == null && bt == null) return a.title.compareTo(b.title);
    if (at == null) return 1;
    if (bt == null) return -1;
    return bt.compareTo(at);
  });
  return sorted;
}
