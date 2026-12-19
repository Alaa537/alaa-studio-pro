/// Smart-cleanup suggestions (pure Dart, unit-tested).
///
/// Rules (suggestions only — NOTHING here deletes, and the UI always asks
/// for confirmation with the exact total before deleting):
/// - library outputs older than [CleanupRules.oldOutputDays] (30),
/// - drafts whose known update time is older than
///   [CleanupRules.oldDraftDays] (14); drafts with an UNKNOWN date are
///   never suggested, because they might be yesterday's work,
/// - temporary/cache files older than [CleanupRules.tempMinAgeHours] (24).
/// Favorite / collection-assigned paths are protected and never suggested.
library;

enum CleanupKind { oldOutput, oldDraft, tempCache }

extension CleanupKindX on CleanupKind {
  String get label => switch (this) {
    CleanupKind.oldOutput => 'نواتج قديمة',
    CleanupKind.oldDraft => 'مسودات قديمة',
    CleanupKind.tempCache => 'ملفات مؤقتة',
  };

  String get description => switch (this) {
    CleanupKind.oldOutput => 'ملفات أنتجتها من أكتر من 30 يوم',
    CleanupKind.oldDraft => 'مسودات ما اتلمستش من أكتر من أسبوعين',
    CleanupKind.tempCache => 'صور مصغرة وملفات معاينة مؤقتة',
  };

  /// Pre-selected in the UI? Old outputs are the user's real files, so
  /// they start UNselected; drafts/temp start selected.
  bool get preselected => this != CleanupKind.oldOutput;
}

class CleanupRules {
  const CleanupRules({
    this.oldOutputDays = 30,
    this.oldDraftDays = 14,
    this.tempMinAgeHours = 24,
  });

  final int oldOutputDays;
  final int oldDraftDays;
  final int tempMinAgeHours;
}

/// One deletable thing. Exactly one of [path] / [prefsKey] identifies it.
class CleanupCandidate {
  const CleanupCandidate({
    required this.id,
    required this.kind,
    required this.title,
    required this.sizeBytes,
    required this.reason,
    this.path,
    this.prefsKey,
    this.modifiedAtMs,
  });

  final String id;
  final CleanupKind kind;
  final String title;
  final int sizeBytes;
  final String reason;
  final String? path;
  final String? prefsKey;
  final int? modifiedAtMs;
}

class CleanupGroup {
  const CleanupGroup({required this.kind, required this.items});

  final CleanupKind kind;
  final List<CleanupCandidate> items;

  int get totalBytes => items.fold(0, (sum, e) => sum + e.sizeBytes);
}

class CleanupSuggestions {
  const CleanupSuggestions(this.groups);

  final List<CleanupGroup> groups;

  int get totalBytes => groups.fold(0, (sum, g) => sum + g.totalBytes);
  int get totalCount => groups.fold(0, (sum, g) => sum + g.items.length);
  bool get isEmpty => totalCount == 0;

  List<CleanupCandidate> get all => [
    for (final group in groups) ...group.items,
  ];
}

/// Input shapes are plain records so this stays decoupled from AppState /
/// DraftEntry; cleanup_store.dart adapts the real objects.
typedef CleanupOutputInput = ({
  String path,
  String name,
  int sizeBytes,
  int createdAtMs,
});
typedef CleanupDraftInput = ({
  String storageKey,
  String title,
  int sizeBytes,
  int? updatedAtMs,
  bool isFile,
});
typedef CleanupTempInput = ({String path, int sizeBytes, int modifiedAtMs});

CleanupSuggestions buildCleanupSuggestions({
  required List<CleanupOutputInput> outputs,
  required List<CleanupDraftInput> drafts,
  required List<CleanupTempInput> tempFiles,
  required int nowMs,
  CleanupRules rules = const CleanupRules(),
  Set<String> protectedPaths = const {},
}) {
  const dayMs = 24 * 60 * 60 * 1000;
  final oldOutputs = <CleanupCandidate>[];
  final oldDrafts = <CleanupCandidate>[];
  final temps = <CleanupCandidate>[];
  final seenPaths = <String>{};

  for (final output in outputs) {
    if (protectedPaths.contains(output.path)) continue;
    final ageMs = nowMs - output.createdAtMs;
    if (ageMs <= rules.oldOutputDays * dayMs) continue;
    if (!seenPaths.add(output.path)) continue;
    oldOutputs.add(
      CleanupCandidate(
        id: 'out:${output.path}',
        kind: CleanupKind.oldOutput,
        title: output.name,
        sizeBytes: output.sizeBytes,
        reason: 'منذ ${ageMs ~/ dayMs} يوم',
        path: output.path,
        modifiedAtMs: output.createdAtMs,
      ),
    );
  }

  for (final draft in drafts) {
    final updated = draft.updatedAtMs;
    if (updated == null) continue; // Unknown age: never suggest.
    if (draft.isFile && protectedPaths.contains(draft.storageKey)) continue;
    final ageMs = nowMs - updated;
    if (ageMs <= rules.oldDraftDays * dayMs) continue;
    if (draft.isFile && !seenPaths.add(draft.storageKey)) continue;
    oldDrafts.add(
      CleanupCandidate(
        id: 'draft:${draft.storageKey}',
        kind: CleanupKind.oldDraft,
        title: draft.title,
        sizeBytes: draft.sizeBytes,
        reason: 'ما اتعدلتش من ${ageMs ~/ dayMs} يوم',
        path: draft.isFile ? draft.storageKey : null,
        prefsKey: draft.isFile ? null : draft.storageKey,
        modifiedAtMs: updated,
      ),
    );
  }

  for (final temp in tempFiles) {
    if (protectedPaths.contains(temp.path)) continue;
    final ageMs = nowMs - temp.modifiedAtMs;
    if (ageMs <= rules.tempMinAgeHours * 60 * 60 * 1000) continue;
    if (!seenPaths.add(temp.path)) continue;
    temps.add(
      CleanupCandidate(
        id: 'tmp:${temp.path}',
        kind: CleanupKind.tempCache,
        title: temp.path.split(RegExp(r'[/\\]')).last,
        sizeBytes: temp.sizeBytes,
        reason: 'ملف مؤقت',
        path: temp.path,
        modifiedAtMs: temp.modifiedAtMs,
      ),
    );
  }

  List<CleanupCandidate> bySize(List<CleanupCandidate> items) =>
      items..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));

  return CleanupSuggestions([
    if (oldOutputs.isNotEmpty)
      CleanupGroup(kind: CleanupKind.oldOutput, items: bySize(oldOutputs)),
    if (oldDrafts.isNotEmpty)
      CleanupGroup(kind: CleanupKind.oldDraft, items: bySize(oldDrafts)),
    if (temps.isNotEmpty)
      CleanupGroup(kind: CleanupKind.tempCache, items: bySize(temps)),
  ]);
}
