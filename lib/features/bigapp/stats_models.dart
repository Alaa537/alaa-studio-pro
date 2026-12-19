/// Usage-statistics models + pure computation (unit-tested).
///
/// STORAGE DESIGN (additive, never breaks v4 data):
/// 1. OutputRecord JSON gains two OPTIONAL keys — `tool` (tool id) and
///    `inputSize` (bytes before processing). Old records simply lack them;
///    [OutputStatsFields.fromRecordJson] reads missing keys as null and
///    [OutputStatsFields.mergeInto] only writes keys that are set, so a
///    v4 build reading v5 records ignores the extras and a v5 build
///    reading v4 records shows file counts without invented savings.
/// 2. A separate event log (`bigapp.stats_events.v1`, see stats_store)
///    survives library deletions, so «مساحة موفّرة» is lifetime, not just
///    what is still on disk. Events and output records are de-duplicated
///    by path in [summarizeStats].
///
/// COORDINATOR WIRING:
/// - app_state.dart: add `String? toolId, int? inputBytes` to OutputRecord
///   (+ toJson/fromJson via [OutputStatsFields]), extend
///   `registerOutput(file, kind, {toolId, inputBytes})`, preserve both in
///   `renameOutput`.
/// - job_manager.dart completion: pass the job's toolId and the input size
///   the runner already knows; ResultScreen already receives
///   `originalSizeBytes` — add a `toolId` parameter next to it and record
///   one event via `StatsStore.recordOutput(...)` when it first shows.
///   Record in ONE place only (job completion OR ResultScreen), the path
///   de-dupe is a safety net, not a license to double-record.
library;

/// Optional per-output statistics fields (see library doc).
class OutputStatsFields {
  const OutputStatsFields({this.toolId, this.inputBytes});

  final String? toolId;
  final int? inputBytes;

  bool get isEmpty => toolId == null && inputBytes == null;

  /// Reads the optional keys from an OutputRecord JSON map (any vintage).
  factory OutputStatsFields.fromRecordJson(Map<String, dynamic> json) {
    final tool = json['tool'];
    final input = json['inputSize'];
    return OutputStatsFields(
      toolId: tool is String && tool.isNotEmpty ? tool : null,
      inputBytes: input is num && input > 0 ? input.toInt() : null,
    );
  }

  /// Returns a copy of [recordJson] with the set fields merged in.
  Map<String, Object?> mergeInto(Map<String, Object?> recordJson) => {
    ...recordJson,
    if (toolId != null) 'tool': toolId,
    if (inputBytes != null) 'inputSize': inputBytes,
  };
}

/// One produced file, as recorded for statistics.
class StatEvent {
  const StatEvent({
    required this.kind,
    required this.outputBytes,
    required this.atMs,
    this.toolId,
    this.inputBytes,
    this.path,
  });

  final String kind; // pdf | video | image | audio | text
  final int outputBytes;
  final int atMs;
  final String? toolId;

  /// Size before processing; null when unknown (never guessed).
  final int? inputBytes;
  final String? path;

  /// Bytes saved by this job (0 when input unknown or output grew).
  int get savedBytes {
    final input = inputBytes;
    if (input == null || input <= outputBytes) return 0;
    return input - outputBytes;
  }

  /// Bytes the output grew by (e.g. merge), 0 otherwise.
  int get grownBytes {
    final input = inputBytes;
    if (input == null || outputBytes <= input) return 0;
    return outputBytes - input;
  }

  Map<String, Object?> toJson() => {
    'kind': kind,
    'out': outputBytes,
    'at': atMs,
    if (toolId != null) 'tool': toolId,
    if (inputBytes != null) 'in': inputBytes,
    if (path != null) 'path': path,
  };

  static StatEvent? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final out = raw['out'];
    if (out is! num) return null;
    return StatEvent(
      kind: raw['kind'] as String? ?? 'text',
      outputBytes: out.toInt(),
      atMs: (raw['at'] as num?)?.toInt() ?? 0,
      toolId: raw['tool'] as String?,
      inputBytes: (raw['in'] as num?)?.toInt(),
      path: raw['path'] as String?,
    );
  }

  /// Builds an event from an OutputRecord JSON map (any vintage).
  static StatEvent? fromRecordJson(Map<String, dynamic> json) {
    final size = json['size'];
    if (size is! num) return null;
    final fields = OutputStatsFields.fromRecordJson(json);
    return StatEvent(
      kind: json['kind'] as String? ?? 'text',
      outputBytes: size.toInt(),
      atMs: (json['at'] as num?)?.toInt() ?? 0,
      toolId: fields.toolId,
      inputBytes: fields.inputBytes,
      path: json['path'] as String?,
    );
  }
}

/// Aggregated statistics for display.
class StatsSummary {
  const StatsSummary({
    required this.fileCount,
    required this.totalOutputBytes,
    required this.savedBytes,
    required this.grownBytes,
    required this.knownInputBytes,
    required this.knownOutputBytes,
    required this.byKind,
    required this.byTool,
    required this.topToolId,
    required this.topToolCount,
    required this.lastAtMs,
  });

  static const StatsSummary empty = StatsSummary(
    fileCount: 0,
    totalOutputBytes: 0,
    savedBytes: 0,
    grownBytes: 0,
    knownInputBytes: 0,
    knownOutputBytes: 0,
    byKind: {},
    byTool: {},
    topToolId: null,
    topToolCount: 0,
    lastAtMs: null,
  );

  final int fileCount;
  final int totalOutputBytes;

  /// Sum of per-job savings (only jobs whose input size is known).
  final int savedBytes;
  final int grownBytes;

  /// Input/output totals over jobs with a known input (for the %).
  final int knownInputBytes;
  final int knownOutputBytes;
  final Map<String, int> byKind;
  final Map<String, int> byTool;
  final String? topToolId;
  final int topToolCount;
  final int? lastAtMs;

  bool get isEmpty => fileCount == 0;

  /// Net saved (savings minus growth) over known-input jobs.
  int get netSavedBytes => savedBytes - grownBytes;

  /// Savings as a percentage of known input, 0 when nothing is known.
  double get savingsPercent => knownInputBytes <= 0
      ? 0
      : (netSavedBytes / knownInputBytes * 100).clamp(-100, 100).toDouble();
}

/// Pure aggregation. [events] is the lifetime log; [fallback] holds
/// events derived from current library records — a fallback whose path
/// already appears in [events] is skipped so nothing counts twice.
StatsSummary summarizeStats(
  List<StatEvent> events, {
  List<StatEvent> fallback = const [],
}) {
  final seenPaths = {
    for (final e in events)
      if (e.path != null) e.path!,
  };
  final all = [
    ...events,
    ...fallback.where((e) => e.path == null || !seenPaths.contains(e.path)),
  ];
  if (all.isEmpty) return StatsSummary.empty;

  var totalOut = 0;
  var saved = 0;
  var grown = 0;
  var knownIn = 0;
  var knownOut = 0;
  int? lastAt;
  final byKind = <String, int>{};
  final byTool = <String, int>{};
  for (final e in all) {
    totalOut += e.outputBytes;
    saved += e.savedBytes;
    grown += e.grownBytes;
    if (e.inputBytes != null) {
      knownIn += e.inputBytes!;
      knownOut += e.outputBytes;
    }
    byKind[e.kind] = (byKind[e.kind] ?? 0) + 1;
    final tool = e.toolId;
    if (tool != null && tool.isNotEmpty) {
      byTool[tool] = (byTool[tool] ?? 0) + 1;
    }
    if (e.atMs > 0 && (lastAt == null || e.atMs > lastAt)) lastAt = e.atMs;
  }
  String? topTool;
  var topCount = 0;
  // Deterministic tie-break: higher count, then alphabetically first id.
  final toolIds = byTool.keys.toList()..sort();
  for (final id in toolIds) {
    if (byTool[id]! > topCount) {
      topTool = id;
      topCount = byTool[id]!;
    }
  }
  return StatsSummary(
    fileCount: all.length,
    totalOutputBytes: totalOut,
    savedBytes: saved,
    grownBytes: grown,
    knownInputBytes: knownIn,
    knownOutputBytes: knownOut,
    byKind: byKind,
    byTool: byTool,
    topToolId: topTool,
    topToolCount: topCount,
    lastAtMs: lastAt,
  );
}
