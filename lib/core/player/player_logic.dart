import 'dart:math' as math;

/// Pure playlist/gesture/caption logic for ProPlayer v2.
/// Re-exported by player_models.dart; unit-tested directly.

/// How the video fills the player surface.
enum PlayerFitMode {
  fit('ملاءمة'),
  fill('ملء'),
  stretch('تمديد'),
  ratio16x9('16:9'),
  ratio4x3('4:3');

  const PlayerFitMode(this.label);
  final String label;

  PlayerFitMode get next =>
      PlayerFitMode.values[(index + 1) % PlayerFitMode.values.length];
}

/// Repeat behaviour: off, repeat current file, repeat whole playlist
/// (for a single file, [all] behaves like [one]).
enum PlayerRepeatMode {
  off('بدون تكرار'),
  one('تكرار الملف'),
  all('تكرار القائمة');

  const PlayerRepeatMode(this.label);
  final String label;

  PlayerRepeatMode get next =>
      PlayerRepeatMode.values[(index + 1) % PlayerRepeatMode.values.length];
}

/// Sleep-timer choices. [endOfFile] stops at the end of the current
/// file instead of advancing the playlist / looping.
enum PlayerSleepOption {
  off('إيقاف'),
  min15('15 دقيقة'),
  min30('30 دقيقة'),
  min60('60 دقيقة'),
  endOfFile('نهاية الملف');

  const PlayerSleepOption(this.label);
  final String label;

  Duration? get duration => switch (this) {
    PlayerSleepOption.min15 => const Duration(minutes: 15),
    PlayerSleepOption.min30 => const Duration(minutes: 30),
    PlayerSleepOption.min60 => const Duration(minutes: 60),
    _ => null,
  };
}

/// Speeds offered by the player (0.25x .. 3x).
const List<double> kPlayerSpeeds = [
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
];

/// Double-tap seek amounts offered in settings.
const List<int> kDoubleTapSeekOptions = [5, 10, 15, 30];

/// One playlist entry for `ProPlayer.playlist`.
class ProPlayerItem {
  const ProPlayerItem(this.path, {this.name, this.isAudio = false});

  final String path;

  /// Display name; defaults to the file name.
  final String? name;
  final bool isAudio;

  String get displayName {
    final n = name;
    if (n != null && n.isNotEmpty) return n;
    return path.split('/').last;
  }
}

/// Index to play after [current] finishes, or null to stop.
///
/// [order] is the play order (identity, or a shuffled permutation).
/// Repeat-one is handled by the player itself (loop/seek), so here it
/// only matters for [PlayerRepeatMode.all] wrapping around.
int? playlistNextIndex({
  required int current,
  required List<int> order,
  required PlayerRepeatMode repeat,
}) {
  if (order.isEmpty) return null;
  final pos = order.indexOf(current);
  if (pos < 0) return order.first;
  if (pos + 1 < order.length) return order[pos + 1];
  return repeat == PlayerRepeatMode.all ? order.first : null;
}

/// Index before [current] in play order, or null at the start
/// (wraps only with repeat-all).
int? playlistPreviousIndex({
  required int current,
  required List<int> order,
  required PlayerRepeatMode repeat,
}) {
  if (order.isEmpty) return null;
  final pos = order.indexOf(current);
  if (pos < 0) return order.first;
  if (pos > 0) return order[pos - 1];
  return repeat == PlayerRepeatMode.all ? order.last : null;
}

/// A shuffled play order for [count] items that keeps [current] first,
/// so enabling shuffle never interrupts the playing file.
List<int> shuffledOrder(int count, int current, {math.Random? random}) {
  if (count <= 0) return const [];
  final rest = [
    for (var i = 0; i < count; i++)
      if (i != current) i,
  ];
  rest.shuffle(random);
  return [if (current >= 0 && current < count) current, ...rest];
}

/// Seek delta (seconds) for a horizontal drag of [dxPx] pixels across a
/// surface [widthPx] wide playing a file of [durationSec] seconds.
///
/// A full-width drag covers half the file, clamped to 30s..300s, so
/// short clips stay precise and long films stay reachable.
double seekDeltaSecondsForDrag({
  required double dxPx,
  required double widthPx,
  required double durationSec,
}) {
  if (widthPx <= 0 || durationSec <= 0) return 0;
  final fullWidthSec = (durationSec * 0.5).clamp(30.0, 300.0);
  return dxPx / widthPx * fullWidthSec;
}

/// One frame step. Uses the probed [fps] when known; otherwise falls
/// back to 1/30s (documented approximation — most phone video is
/// 24/30fps, and ExoPlayer seeks to the nearest sync sample anyway).
Duration frameStepDuration(double? fps) {
  final effective = (fps != null && fps > 1 && fps <= 240) ? fps : 30.0;
  return Duration(microseconds: (1000000 / effective).round());
}

/// Parses an FFprobe frame-rate fraction like `30000/1001` or `30/1`.
/// Returns null for `0/0`, garbage, or implausible values.
double? parseFpsFraction(String? raw) {
  if (raw == null) return null;
  final parts = raw.trim().split('/');
  if (parts.length != 2) return null;
  final num = double.tryParse(parts[0]);
  final den = double.tryParse(parts[1]);
  if (num == null || den == null || den == 0 || num <= 0) return null;
  final fps = num / den;
  return (fps > 1 && fps <= 240) ? fps : null;
}

/// Strips HTML-ish tags (`<i>`, `<c.color>`, `{\an8}`) that SRT/VTT
/// files often carry, for plain caption display.
String stripCaptionTags(String text) {
  return text
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'\{\\[^}]*\}'), '')
      .trim();
}

/// Whether a subtitle file name is a supported external format.
/// ASS/SSA are explicitly unsupported (styling/scripts are not
/// rendered by video_player's closed captions).
String subtitleFormatOf(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'srt' => 'srt',
    'vtt' => 'vtt',
    'ass' || 'ssa' => 'ass',
    _ => 'unknown',
  };
}
