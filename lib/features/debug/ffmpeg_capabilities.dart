import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ffmpeg_capabilities_parser.dart';

export 'ffmpeg_capabilities_parser.dart';

/// Runtime FFmpeg capability probe (hidden debug tool + public API).
///
/// FFmpegKit builds differ (some are "min" builds without libx264 or
/// drawtext), so v5 tools must not assume a filter exists. Any part of
/// the app can ask:
///
/// ```dart
/// await FfmpegCapabilities.ensureProbed(); // once, e.g. at startup
/// if (FfmpegCapabilities.hasFilter('drawtext')) { ...show tool... }
/// ```
///
/// Before a probe has completed, [hasFilter]/[hasEncoder] return true
/// (unknown = do not hide tools yet); use [hasFilterOrNull] when the
/// distinction matters. The last probe is cached in shared_preferences
/// so later launches know the answer immediately via [loadCached].
class FfmpegCapabilities {
  FfmpegCapabilities._();

  static const _prefsKey = 'ffmpeg_capabilities_v1';

  static FfmpegCapabilitiesResult? _cached;
  static Future<FfmpegCapabilitiesResult>? _inflight;

  /// The most recent probe result, or null if never probed/loaded.
  static FfmpegCapabilitiesResult? get cached => _cached;

  static bool get isProbed => _cached != null && !_cached!.isEmpty;

  /// True when [name] is available. Unknown (not probed yet) counts as
  /// available so tools are not hidden before the first probe finishes.
  static bool hasFilter(String name) =>
      _cached == null || _cached!.isEmpty || _cached!.hasFilter(name);

  /// True when [name] is available; unknown counts as available.
  static bool hasEncoder(String name) =>
      _cached == null || _cached!.isEmpty || _cached!.hasEncoder(name);

  /// Tri-state variant: null = not probed yet.
  static bool? hasFilterOrNull(String name) =>
      isProbed ? _cached!.hasFilter(name) : null;

  /// Tri-state variant: null = not probed yet.
  static bool? hasEncoderOrNull(String name) =>
      isProbed ? _cached!.hasEncoder(name) : null;

  /// Loads the cached probe from prefs (no FFmpeg run). Returns null
  /// when nothing was ever probed on this install.
  static Future<FfmpegCapabilitiesResult?> loadCached() async {
    if (_cached != null) return _cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      _cached = FfmpegCapabilitiesResult.tryDecode(prefs.getString(_prefsKey));
    } catch (e) {
      debugPrint('[ffmpeg_caps] loadCached: $e');
    }
    return _cached;
  }

  /// Probes if needed: returns the cached/persisted result when one
  /// exists, otherwise runs [probe]. Safe to call repeatedly and from
  /// several places at once (concurrent calls share one probe).
  static Future<FfmpegCapabilitiesResult> ensureProbed() async {
    final loaded = await loadCached();
    if (loaded != null && !loaded.isEmpty) return loaded;
    return probe();
  }

  /// Runs `ffmpeg -filters` and `ffmpeg -encoders` (sequentially, so
  /// it never competes with itself) and caches the parsed result.
  ///
  /// Note: this starts real FFmpegKit sessions. Do not call it while a
  /// heavy job is running if that matters on the device; the debug
  /// screen is the intended manual entry point.
  static Future<FfmpegCapabilitiesResult> probe({bool force = false}) {
    final running = _inflight;
    if (running != null) return running;
    if (!force && isProbed) return Future.value(_cached);
    final future = _probe();
    _inflight = future;
    return future.whenComplete(() => _inflight = null);
  }

  static Future<FfmpegCapabilitiesResult> _probe() async {
    var filtersOut = '';
    var encodersOut = '';
    try {
      final filtersSession = await FFmpegKit.executeWithArguments(const [
        '-hide_banner',
        '-filters',
      ]);
      filtersOut = await filtersSession.getOutput() ?? '';
      final encodersSession = await FFmpegKit.executeWithArguments(const [
        '-hide_banner',
        '-encoders',
      ]);
      encodersOut = await encodersSession.getOutput() ?? '';
    } catch (e) {
      debugPrint('[ffmpeg_caps] probe failed: $e');
    }
    final result = ffmpegCapabilitiesFromOutputs(
      filtersOutput: filtersOut,
      encodersOutput: encodersOut,
      probedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    // Only cache a real answer; an empty result means the probe failed
    // and a later call should retry instead of hiding every tool.
    if (!result.isEmpty) {
      _cached = result;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsKey, result.encode());
      } catch (e) {
        debugPrint('[ffmpeg_caps] cache save: $e');
      }
    }
    return result;
  }

  /// Test/debug hook: inject a result without running FFmpeg.
  @visibleForTesting
  static void debugSetCached(FfmpegCapabilitiesResult? result) {
    _cached = result;
  }
}
