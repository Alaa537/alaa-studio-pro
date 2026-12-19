import 'dart:convert';

import 'player_logic.dart';

export 'player_logic.dart';

/// Pure models + logic for ProPlayer v2 (settings, bookmarks, playlist
/// order, gesture math). No Flutter/FFmpeg imports: everything here is
/// unit-tested in test/player_v2_test.dart.

/// Caption text colors offered in the subtitle sheet (ARGB).
const List<int> kCaptionColorOptions = [
  0xFFFFFFFF, // white
  0xFFFFFF00, // yellow
  0xFF00E5FF, // cyan
  0xFF69F0AE, // green
];

const List<String> kCaptionColorLabels = ['أبيض', 'أصفر', 'سماوي', 'أخضر'];

/// Persisted player settings (gestures on/off, last speed, subtitle
/// style, ...). Stored as one JSON string in shared_preferences.
class PlayerSettings {
  const PlayerSettings({
    this.horizontalSeekGesture = true,
    this.pinchZoomGesture = true,
    this.doubleTapSeekGesture = true,
    this.longPressBoostGesture = true,
    this.verticalLevelGesture = true,
    this.doubleTapSeconds = 10,
    this.speed = 1.0,
    this.repeatMode = PlayerRepeatMode.off,
    this.fitMode = PlayerFitMode.fit,
    this.autoPip = true,
    this.resumePosition = true,
    this.captionFontSize = 18,
    this.captionColorIndex = 0,
    this.captionBackgroundOpacity = 0.65,
    this.captionAtTop = false,
    this.captionOffsetMs = 0,
  });

  final bool horizontalSeekGesture;
  final bool pinchZoomGesture;
  final bool doubleTapSeekGesture;
  final bool longPressBoostGesture;

  /// Vertical drag: right half = volume, left half = brightness.
  final bool verticalLevelGesture;
  final int doubleTapSeconds;

  /// Last chosen playback speed (restored on next open).
  final double speed;
  final PlayerRepeatMode repeatMode;
  final PlayerFitMode fitMode;

  /// Enter PiP automatically when leaving the app while playing.
  final bool autoPip;

  /// Remember and restore the position per file.
  final bool resumePosition;

  // Subtitle (closed-caption) style.
  final double captionFontSize;
  final int captionColorIndex;
  final double captionBackgroundOpacity;
  final bool captionAtTop;

  /// Caption timing offset; positive shows captions later.
  final int captionOffsetMs;

  static const defaults = PlayerSettings();
  static const prefsKey = 'pro_player_settings_v2';

  PlayerSettings copyWith({
    bool? horizontalSeekGesture,
    bool? pinchZoomGesture,
    bool? doubleTapSeekGesture,
    bool? longPressBoostGesture,
    bool? verticalLevelGesture,
    int? doubleTapSeconds,
    double? speed,
    PlayerRepeatMode? repeatMode,
    PlayerFitMode? fitMode,
    bool? autoPip,
    bool? resumePosition,
    double? captionFontSize,
    int? captionColorIndex,
    double? captionBackgroundOpacity,
    bool? captionAtTop,
    int? captionOffsetMs,
  }) => PlayerSettings(
    horizontalSeekGesture: horizontalSeekGesture ?? this.horizontalSeekGesture,
    pinchZoomGesture: pinchZoomGesture ?? this.pinchZoomGesture,
    doubleTapSeekGesture: doubleTapSeekGesture ?? this.doubleTapSeekGesture,
    longPressBoostGesture: longPressBoostGesture ?? this.longPressBoostGesture,
    verticalLevelGesture: verticalLevelGesture ?? this.verticalLevelGesture,
    doubleTapSeconds: doubleTapSeconds ?? this.doubleTapSeconds,
    speed: speed ?? this.speed,
    repeatMode: repeatMode ?? this.repeatMode,
    fitMode: fitMode ?? this.fitMode,
    autoPip: autoPip ?? this.autoPip,
    resumePosition: resumePosition ?? this.resumePosition,
    captionFontSize: captionFontSize ?? this.captionFontSize,
    captionColorIndex: captionColorIndex ?? this.captionColorIndex,
    captionBackgroundOpacity:
        captionBackgroundOpacity ?? this.captionBackgroundOpacity,
    captionAtTop: captionAtTop ?? this.captionAtTop,
    captionOffsetMs: captionOffsetMs ?? this.captionOffsetMs,
  );

  Map<String, Object?> toJson() => {
    'hSeek': horizontalSeekGesture,
    'pinch': pinchZoomGesture,
    'dblTap': doubleTapSeekGesture,
    'boost': longPressBoostGesture,
    'vLevel': verticalLevelGesture,
    'dblSec': doubleTapSeconds,
    'speed': speed,
    'repeat': repeatMode.name,
    'fit': fitMode.name,
    'autoPip': autoPip,
    'resume': resumePosition,
    'capSize': captionFontSize,
    'capColor': captionColorIndex,
    'capBg': captionBackgroundOpacity,
    'capTop': captionAtTop,
    'capOffset': captionOffsetMs,
  };

  String encode() => jsonEncode(toJson());

  /// Tolerant decode: unknown/missing fields fall back to defaults and
  /// every value is clamped to its supported range.
  static PlayerSettings decode(String? raw) {
    if (raw == null || raw.isEmpty) return defaults;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return defaults;
      bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      double d(String k, double dv) =>
          j[k] is num ? (j[k] as num).toDouble() : dv;
      int i(String k, int dv) => j[k] is num ? (j[k] as num).toInt() : dv;
      final dblSec = i('dblSec', defaults.doubleTapSeconds);
      return PlayerSettings(
        horizontalSeekGesture: b('hSeek', true),
        pinchZoomGesture: b('pinch', true),
        doubleTapSeekGesture: b('dblTap', true),
        longPressBoostGesture: b('boost', true),
        verticalLevelGesture: b('vLevel', true),
        doubleTapSeconds: kDoubleTapSeekOptions.contains(dblSec)
            ? dblSec
            : defaults.doubleTapSeconds,
        speed: d('speed', 1).clamp(0.25, 3.0),
        repeatMode: PlayerRepeatMode.values.firstWhere(
          (e) => e.name == j['repeat'],
          orElse: () => PlayerRepeatMode.off,
        ),
        fitMode: PlayerFitMode.values.firstWhere(
          (e) => e.name == j['fit'],
          orElse: () => PlayerFitMode.fit,
        ),
        autoPip: b('autoPip', true),
        resumePosition: b('resume', true),
        captionFontSize: d('capSize', 18).clamp(12, 32),
        captionColorIndex: i(
          'capColor',
          0,
        ).clamp(0, kCaptionColorOptions.length - 1),
        captionBackgroundOpacity: d('capBg', 0.65).clamp(0, 1),
        captionAtTop: b('capTop', false),
        captionOffsetMs: i('capOffset', 0).clamp(-10000, 10000),
      );
    } catch (_) {
      return defaults;
    }
  }
}

/// One colored bookmark on a file's timeline (persisted per file).
class PlayerBookmark {
  const PlayerBookmark({
    required this.positionMs,
    required this.colorIndex,
    this.label = '',
  });

  final int positionMs;

  /// Index into [kBookmarkColorOptions].
  final int colorIndex;
  final String label;

  Map<String, Object?> toJson() => {
    'ms': positionMs,
    'c': colorIndex,
    'label': label,
  };

  static String encodeList(List<PlayerBookmark> list) =>
      jsonEncode([for (final b in list) b.toJson()]);

  static List<PlayerBookmark> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      if (j is! List) return const [];
      final out = <PlayerBookmark>[];
      for (final e in j) {
        if (e is Map && e['ms'] is num) {
          out.add(
            PlayerBookmark(
              positionMs: (e['ms'] as num).toInt().clamp(0, 1 << 62),
              colorIndex: ((e['c'] as num?)?.toInt() ?? 0).clamp(
                0,
                kBookmarkColorOptions.length - 1,
              ),
              label: e['label'] is String ? e['label'] as String : '',
            ),
          );
        }
      }
      out.sort((a, b) => a.positionMs.compareTo(b.positionMs));
      return out;
    } catch (_) {
      return const [];
    }
  }
}

/// Bookmark marker colors (ARGB) + Arabic labels.
const List<int> kBookmarkColorOptions = [
  0xFF00D4FF,
  0xFFFFD600,
  0xFFFF4081,
  0xFF69F0AE,
  0xFFB388FF,
];
const List<String> kBookmarkColorLabels = [
  'سماوي',
  'أصفر',
  'وردي',
  'أخضر',
  'بنفسجي',
];
