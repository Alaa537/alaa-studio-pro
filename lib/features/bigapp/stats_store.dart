import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_state.dart';
import 'stats_models.dart';

/// Lifetime statistics event log (see stats_models.dart for the design).
/// Stored as a JSON string list in shared_preferences, capped so it can
/// never grow unbounded; the cap drops the OLDEST events first.
class StatsStore {
  StatsStore._();
  static final StatsStore instance = StatsStore._();

  static const String prefsKey = 'bigapp.stats_events.v1';
  static const int maxEvents = 500;

  Future<List<StatEvent>> loadEvents() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(prefsKey) ?? const [];
    final events = <StatEvent>[];
    for (final item in raw) {
      try {
        final event = StatEvent.fromJson(jsonDecode(item));
        if (event != null) events.add(event);
      } catch (_) {
        // Skip corrupted entries silently, like AppState.outputs does.
      }
    }
    return events;
  }

  Future<void> record(StatEvent event) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = <String>[...(prefs.getStringList(prefsKey) ?? const <String>[])];
    // Same output recorded twice (job completion + result screen) keeps
    // only the newest entry.
    if (event.path != null) {
      raw.removeWhere((item) {
        try {
          final decoded = jsonDecode(item);
          return decoded is Map && decoded['path'] == event.path;
        } catch (_) {
          return false;
        }
      });
    }
    raw.add(jsonEncode(event.toJson()));
    final capped = raw.length > maxEvents
        ? raw.sublist(raw.length - maxEvents)
        : raw;
    await prefs.setStringList(prefsKey, capped);
  }

  /// Convenience for the one recording call site (job completion or
  /// ResultScreen — pick one, see stats_models.dart).
  Future<void> recordOutput({
    required File output,
    required String kind,
    String? toolId,
    int? inputBytes,
  }) async {
    var size = 0;
    try {
      size = await output.length();
    } catch (_) {}
    await record(
      StatEvent(
        kind: kind,
        outputBytes: size,
        atMs: DateTime.now().millisecondsSinceEpoch,
        toolId: toolId,
        inputBytes: inputBytes,
        path: output.path,
      ),
    );
  }

  /// Summary merging the lifetime log with whatever is currently in the
  /// library (so pre-v5 outputs still count toward file totals).
  Future<StatsSummary> summary() async {
    final events = await loadEvents();
    final fallback = <StatEvent>[];
    for (final rec in AppState.instance.outputs.value) {
      final event = StatEvent.fromRecordJson(rec.toJson());
      if (event != null) fallback.add(event);
    }
    return summarizeStats(events, fallback: fallback);
  }

  /// Clears the lifetime log (library files are untouched). Settings may
  /// offer this next to «مسح السجل»; confirm before calling.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefsKey);
  }
}
