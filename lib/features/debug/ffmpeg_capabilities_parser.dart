import 'dart:convert';

/// Pure model + parsers for the runtime FFmpeg capability probe.
///
/// Kept free of FFmpegKit / Flutter imports so it is unit-testable.
/// The runtime probe lives in `ffmpeg_capabilities.dart` and feeds the
/// raw `ffmpeg -filters` / `ffmpeg -encoders` output into these parsers.

/// Filters the v5 tools may rely on. A tool that needs one of these
/// should hide/disable itself when [FfmpegCapabilitiesResult.hasFilter]
/// is false (see `FfmpegCapabilities.hasFilter`).
const List<String> kRequiredFfmpegFilters = [
  'drawtext',
  'subtitles',
  'overlay',
  'eq',
  'zoompan',
  'xfade',
  'atempo',
  'areverse',
  'reverse',
  'loudnorm',
  'colorchannelmixer',
  'hflip',
  'vflip',
  'transpose',
  'crop',
  'fade',
  'afade',
  'amix',
  'concat',
];

/// Encoders the v5 tools may rely on.
const List<String> kRequiredFfmpegEncoders = ['libx264', 'aac'];

/// Result of one capability probe (or of a cached probe from prefs).
class FfmpegCapabilitiesResult {
  const FfmpegCapabilitiesResult({
    required this.filters,
    required this.encoders,
    this.probedAtMs,
  });

  final Set<String> filters;
  final Set<String> encoders;

  /// When the probe ran (epoch ms); null for hand-built results.
  final int? probedAtMs;

  bool get isEmpty => filters.isEmpty && encoders.isEmpty;

  bool hasFilter(String name) => filters.contains(name.trim().toLowerCase());

  bool hasEncoder(String name) => encoders.contains(name.trim().toLowerCase());

  /// Required filters that are NOT present, in declaration order.
  List<String> get missingRequiredFilters => [
    for (final f in kRequiredFfmpegFilters)
      if (!hasFilter(f)) f,
  ];

  /// Required encoders that are NOT present, in declaration order.
  List<String> get missingRequiredEncoders => [
    for (final e in kRequiredFfmpegEncoders)
      if (!hasEncoder(e)) e,
  ];

  bool get allRequiredAvailable =>
      missingRequiredFilters.isEmpty && missingRequiredEncoders.isEmpty;

  Map<String, Object?> toJson() => {
    'filters': filters.toList()..sort(),
    'encoders': encoders.toList()..sort(),
    'at': probedAtMs,
  };

  String encode() => jsonEncode(toJson());

  static FfmpegCapabilitiesResult? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      Set<String> names(Object? v) => v is List
          ? {
              for (final e in v)
                if (e is String) e.toLowerCase(),
            }
          : <String>{};
      return FfmpegCapabilitiesResult(
        filters: names(j['filters']),
        encoders: names(j['encoders']),
        probedAtMs: (j['at'] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

final _filterLine = RegExp(r'^\s*[A-Z.]{3}\s+([A-Za-z0-9_]+)\s+\S+->\S+');
final _encoderLine = RegExp(r'^\s*[VAS.][A-Z.]{5}\s+([A-Za-z0-9_]+)\s+\S');

/// Parses `ffmpeg -hide_banner -filters` output into filter names.
///
/// Lines look like:
/// ` TSC drawtext            V->V       Draw text on top of video frames.`
/// Legend lines (` T.. = Timeline support`) and the header are ignored
/// because the name must be a word followed by a `X->Y` stream signature.
Set<String> parseFfmpegFilters(String output) {
  final out = <String>{};
  for (final line in output.split('\n')) {
    final m = _filterLine.firstMatch(line);
    if (m != null) out.add(m.group(1)!.toLowerCase());
  }
  return out;
}

/// Parses `ffmpeg -hide_banner -encoders` output into encoder names.
///
/// Lines look like:
/// ` V....D libx264              libx264 H.264 ... (codec h264)`
/// Legend lines (` V..... = Video`) are ignored: the captured name must
/// be a word, never `=`.
Set<String> parseFfmpegEncoders(String output) {
  final out = <String>{};
  for (final line in output.split('\n')) {
    final m = _encoderLine.firstMatch(line);
    if (m != null) out.add(m.group(1)!.toLowerCase());
  }
  return out;
}

/// Builds a result from the two raw probe outputs.
FfmpegCapabilitiesResult ffmpegCapabilitiesFromOutputs({
  required String filtersOutput,
  required String encodersOutput,
  int? probedAtMs,
}) => FfmpegCapabilitiesResult(
  filters: parseFfmpegFilters(filtersOutput),
  encoders: parseFfmpegEncoders(encodersOutput),
  probedAtMs: probedAtMs,
);
