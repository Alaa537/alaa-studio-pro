/// Pure logic for the trim timeline: selection maths, magnetic snapping,
/// filmstrip/waveform/preview FFmpeg argument builders and cache naming.
///
/// Everything here is side-effect free and unit-tested in
/// `test/timeline_test.dart`. The widgets that render it live in
/// `trim_timeline.dart`; the code that executes the argument lists and
/// caches the produced images lives in `thumb_cache.dart`.
library;

import 'dart:math' as math;

/// A [startSec]..[endSec] slice of a media file, in seconds.
class TrimSelection {
  const TrimSelection(this.startSec, this.endSec);

  final double startSec;
  final double endSec;

  double get durationSec => math.max(0, endSec - startSec);

  @override
  bool operator ==(Object other) =>
      other is TrimSelection &&
      other.startSec == startSec &&
      other.endSec == endSec;

  @override
  int get hashCode => Object.hash(startSec, endSec);

  @override
  String toString() => 'TrimSelection($startSec, $endSec)';
}

/// Smallest slice the trim tools accept (matches the v3 UI rule).
const double kMinTrimSec = 0.2;

/// Formats seconds as `m:ss.t` (or `h:mm:ss.t` past an hour) so the
/// timeline can show start/end/duration with tenth-of-a-second precision.
String formatPrecise(double seconds) {
  final total = math.max(0.0, seconds);
  final tenths = (total * 10).round();
  final t = tenths % 10;
  final whole = tenths ~/ 10;
  final s = (whole % 60).toString().padLeft(2, '0');
  final m = (whole ~/ 60) % 60;
  final h = whole ~/ 3600;
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s.$t';
  return '$m:$s.$t';
}

/// Magnetic snap: pulls [value] onto the nearest multiple of [step]
/// (default half a second), onto 0, or onto [durationSec], when it is
/// within [thresholdSec] of that point. Returns [value] unchanged
/// otherwise. The result is always inside `0..durationSec`.
double snapSeconds(
  double value,
  double durationSec, {
  double step = 0.5,
  double thresholdSec = 0.12,
}) {
  if (durationSec <= 0) return 0;
  final v = value.clamp(0.0, durationSec).toDouble();
  final candidates = <double>[0, durationSec];
  if (step > 0) {
    final lower = (v / step).floor() * step;
    candidates
      ..add(lower)
      ..add(lower + step);
  }
  var best = v;
  var bestDist = thresholdSec;
  for (final c in candidates) {
    if (c < 0 || c > durationSec) continue;
    final dist = (c - v).abs();
    if (dist <= bestDist) {
      best = c;
      bestDist = dist;
    }
  }
  return best;
}

/// Clamps a raw start/end pair into a valid selection inside
/// `0..durationSec` that is at least [minLengthSec] long (when the media
/// itself is longer than that).
TrimSelection clampSelection(
  double startSec,
  double endSec,
  double durationSec, {
  double minLengthSec = kMinTrimSec,
}) {
  if (durationSec <= 0) return const TrimSelection(0, 0);
  final minLen = math.min(minLengthSec, durationSec);
  var start = startSec.clamp(0.0, durationSec - minLen).toDouble();
  var end = endSec.clamp(start + minLen, durationSec).toDouble();
  if (end - start < minLen) {
    start = math.max(0.0, end - minLen);
    end = start + minLen;
  }
  return TrimSelection(start, end);
}

/// Moves the start handle to [value] (snapped when [snap] is true),
/// keeping at least [minLengthSec] before the current end.
TrimSelection moveStart(
  TrimSelection sel,
  double value,
  double durationSec, {
  bool snap = true,
  double minLengthSec = kMinTrimSec,
}) {
  final v = snap ? snapSeconds(value, durationSec) : value;
  final start = v.clamp(0.0, math.max(0.0, sel.endSec - minLengthSec));
  return TrimSelection(start.toDouble(), sel.endSec);
}

/// Moves the end handle to [value] (snapped when [snap] is true),
/// keeping at least [minLengthSec] after the current start.
TrimSelection moveEnd(
  TrimSelection sel,
  double value,
  double durationSec, {
  bool snap = true,
  double minLengthSec = kMinTrimSec,
}) {
  final v = snap ? snapSeconds(value, durationSec) : value;
  final end = v.clamp(
    math.min(durationSec, sel.startSec + minLengthSec),
    durationSec,
  );
  return TrimSelection(sel.startSec, end.toDouble());
}

/// How many thumbnails the filmstrip generates for [durationSec]:
/// roughly one every two seconds, between 8 and 20.
int frameCountFor(double durationSec) {
  if (durationSec <= 0) return 0;
  return (durationSec / 2).ceil().clamp(8, 20);
}

/// Centre time of each of the [count] filmstrip frames.
List<double> frameTimes(double durationSec, int count) {
  if (durationSec <= 0 || count <= 0) return const [];
  return [for (var i = 0; i < count; i++) durationSec * (i + 0.5) / count];
}

/// File name of filmstrip frame [index] (0-based) inside its cache folder.
String frameFileName(int index) =>
    'frame_${(index + 1).toString().padLeft(3, '0')}.jpg';

/// FFmpeg arguments that extract [count] small thumbnails spread evenly
/// over the whole video into [outputPattern] (e.g. `.../frame_%03d.jpg`).
List<String> filmstripArgs({
  required String input,
  required String outputPattern,
  required double durationSec,
  required int count,
  int thumbWidth = 96,
}) {
  final fps = count / durationSec;
  return [
    '-y',
    '-i',
    input,
    '-vf',
    'fps=${_num(fps)},scale=$thumbWidth:-2',
    '-frames:v',
    '$count',
    '-q:v',
    '4',
    outputPattern,
  ];
}

/// FFmpeg arguments that render the audio waveform of [input] as one wide
/// strip image (used behind the audio-trim handles).
List<String> waveformStripArgs({
  required String input,
  required String output,
  int width = 1200,
  int height = 160,
}) {
  return [
    '-y',
    '-i',
    input,
    '-filter_complex',
    '[0:a]aformat=channel_layouts=mono,'
        'showwavespic=s=${width}x$height:colors=0x7C4DFF|0x00D4FF[vout]',
    '-map',
    '[vout]',
    '-frames:v',
    '1',
    output,
  ];
}

/// Extracts the `-vf` filter chain from an argument list built by
/// `FfmpegArgs`, so a one-frame preview can reuse the exact same filter
/// the real operation will apply. Returns null when there is no `-vf`.
String? vfFromArgs(List<String> args) {
  final i = args.indexOf('-vf');
  if (i < 0 || i + 1 >= args.length) return null;
  return args[i + 1];
}

/// FFmpeg arguments for a single preview frame at [atSec] with the video
/// filter [vf] applied (null = plain frame), scaled down for speed.
List<String> previewFrameArgs({
  required String input,
  required String output,
  required double atSec,
  String? vf,
  int width = 640,
}) {
  final chain = [
    if (vf != null && vf.isNotEmpty) vf,
    'scale=$width:-2',
  ].join(',');
  return [
    '-y',
    '-ss',
    _num(math.max(0.0, atSec)),
    '-i',
    input,
    '-frames:v',
    '1',
    '-vf',
    chain,
    '-q:v',
    '3',
    output,
  ];
}

/// Stable cache folder name for a media file: FNV-1a hash of its path,
/// size and modification time, so a replaced file gets a fresh strip.
String cacheKeyFor(String path, int sizeBytes, int modifiedMs) {
  final source = '$path|$sizeBytes|$modifiedMs';
  var hash = 0x811c9dc5;
  for (final unit in source.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return 'm${hash.toRadixString(16).padLeft(8, '0')}';
}

/// Cache file name for a filtered preview frame: depends on the filter
/// chain and the (tenth-of-a-second rounded) capture moment.
String previewFileName(String? vf, double atSec) {
  final key = cacheKeyFor(vf ?? 'plain', (atSec * 10).round(), 0);
  return 'preview_$key.jpg';
}

String _num(double v) {
  var s = v.toStringAsFixed(4);
  if (s.contains('.')) {
    s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
  return s.isEmpty ? '0' : s;
}
