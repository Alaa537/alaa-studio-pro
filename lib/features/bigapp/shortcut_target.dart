/// Launcher-shortcut routing (pure Dart, no Flutter imports).
///
/// Static shortcuts live in `android/app/src/main/res/xml/shortcuts.xml`
/// and launch MainActivity with two string extras:
///
///   [kShortcutActionExtra]  = scan_document | compress_video |
///                             open_pdf | play_video
///   [kShortcutToolIdExtra]  = scan_document | vid_compress | pdf_view | ''
///
/// COORDINATOR WIRING (MainActivity.kt + shell.dart):
/// 1. In `handleIncomingIntent` (called from onCreate AND onNewIntent),
///    read both extras; if the action extra is present, stash the pair in
///    a `pendingShortcut` field and remove the extras from the intent so a
///    configuration change does not replay them. Do NOT route them through
///    the VIEW/SEND shared-file path — the intent action is app-private
///    (`com.alaadev.studiopro.action.SHORTCUT`) precisely to avoid that.
/// 2. Expose them on the existing `com.alaadev.studiopro/native` channel:
///    a `consumeShortcut` method returning
///    `{'action': ..., 'toolId': ...}` (or null), mirroring
///    `consumeSharedFile`, PLUS an `onShortcut` native→Dart event for the
///    warm-start case (app already running, onNewIntent). Add the event to
///    `NativeBridge.ensureJobHandlersInstalled`'s handler — never install
///    a second handler on that channel.
/// 3. In the shell, feed the map to [parseShortcutExtras] and route:
///    scanDocument/compressVideo → `_openTool(toolById(target.toolId!))`,
///    openPdf → pick a PDF then `openMediaFile(kind: 'pdf')` (or open the
///    pdf_view tool), playVideo → pick a video then
///    `openMediaFile(kind: 'video')`.
library;

/// Intent extra key carrying the shortcut action value.
const String kShortcutActionExtra = 'alaa.shortcut.action';

/// Intent extra key carrying the catalog tool id (may be empty).
const String kShortcutToolIdExtra = 'alaa.shortcut.tool_id';

/// Catalog id the scanner shortcut targets. NOTE: v4.1 has no scanner
/// tool yet; if the v5 scanner lands under a different id, change this
/// ONE constant and the matching extra in shortcuts.xml.
const String kShortcutScanToolId = 'scan_document';
const String kShortcutCompressToolId = 'vid_compress';
const String kShortcutOpenPdfToolId = 'pdf_view';

enum ShortcutAction { scanDocument, compressVideo, openPdf, playVideo }

extension ShortcutActionX on ShortcutAction {
  /// Value written in shortcuts.xml.
  String get extraValue => switch (this) {
    ShortcutAction.scanDocument => 'scan_document',
    ShortcutAction.compressVideo => 'compress_video',
    ShortcutAction.openPdf => 'open_pdf',
    ShortcutAction.playVideo => 'play_video',
  };

  String get label => switch (this) {
    ShortcutAction.scanDocument => 'ماسح مستندات',
    ShortcutAction.compressVideo => 'ضغط فيديو',
    ShortcutAction.openPdf => 'فتح PDF',
    ShortcutAction.playVideo => 'تشغيل فيديو',
  };

  /// Default tool for the action; null when it is a pick-and-open action.
  String? get defaultToolId => switch (this) {
    ShortcutAction.scanDocument => kShortcutScanToolId,
    ShortcutAction.compressVideo => kShortcutCompressToolId,
    ShortcutAction.openPdf => kShortcutOpenPdfToolId,
    ShortcutAction.playVideo => null,
  };

  /// File kind the shell should ask the user to pick, when relevant.
  String? get pickKind => switch (this) {
    ShortcutAction.openPdf => 'pdf',
    ShortcutAction.playVideo => 'video',
    ShortcutAction.scanDocument || ShortcutAction.compressVideo => null,
  };
}

/// Where a shortcut wants to go: an [action] plus the resolved [toolId]
/// (explicit extra wins over the action default; null = pick-and-open).
class ShortcutTarget {
  const ShortcutTarget({required this.action, this.toolId});

  final ShortcutAction action;
  final String? toolId;

  String get label => action.label;
  String? get pickKind => action.pickKind;

  @override
  bool operator ==(Object other) =>
      other is ShortcutTarget && other.action == action && other.toolId == toolId;

  @override
  int get hashCode => Object.hash(action, toolId);

  @override
  String toString() => 'ShortcutTarget(${action.extraValue}, tool: $toolId)';
}

String _norm(Object? v) =>
    v is String ? v.trim().toLowerCase().replaceAll('-', '_') : '';

ShortcutAction? _actionFromValue(String v) => switch (v) {
  'scan_document' || 'scan' || 'scanner' || 'doc_scan' =>
    ShortcutAction.scanDocument,
  'compress_video' || 'compress' || 'vid_compress' =>
    ShortcutAction.compressVideo,
  'open_pdf' || 'pdf' || 'pdf_view' || 'read_pdf' => ShortcutAction.openPdf,
  'play_video' || 'play' || 'video_player' || 'watch_video' =>
    ShortcutAction.playVideo,
  _ => null,
};

/// Converts raw intent extras (as delivered over the method channel) into
/// a navigation target. Tolerant by design: unknown/missing action falls
/// back to inferring from the tool id; both unknown → null (ignore the
/// intent, e.g. a normal launcher start). Accepts both the full extra
/// keys and the short channel keys (`action` / `toolId`).
ShortcutTarget? parseShortcutExtras(Map<String, Object?> extras) {
  final actionRaw = _norm(extras[kShortcutActionExtra] ?? extras['action']);
  final toolRaw = _norm(
    extras[kShortcutToolIdExtra] ?? extras['toolId'] ?? extras['tool_id'],
  );
  final toolId = toolRaw.isEmpty ? null : toolRaw;
  final action =
      _actionFromValue(actionRaw) ??
      (toolId == null ? null : _actionFromValue(toolId));
  if (action == null) return null;
  return ShortcutTarget(
    action: action,
    toolId: toolId ?? action.defaultToolId,
  );
}

/// Single-string variant for a channel that forwards only the action.
ShortcutTarget? parseShortcutValue(String? value) =>
    parseShortcutExtras({kShortcutActionExtra: value});
