import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One produced file shown in Home recents and in مكتبتي.
class OutputRecord {
  const OutputRecord({
    required this.path,
    required this.name,
    required this.kind, // pdf | video | image | audio | text
    required this.sizeBytes,
    required this.createdAtMs,
    this.toolId,
    this.inputBytes,
  });

  final String path;
  final String name;
  final String kind;
  final int sizeBytes;
  final int createdAtMs;

  /// v5 statistics: producing tool + input size (optional, old records
  /// simply lack them).
  final String? toolId;
  final int? inputBytes;

  Map<String, Object?> toJson() => {
    'path': path,
    'name': name,
    'kind': kind,
    'size': sizeBytes,
    'at': createdAtMs,
    if (toolId != null) 'tool': toolId,
    if (inputBytes != null) 'inputSize': inputBytes,
  };

  factory OutputRecord.fromJson(Map<String, dynamic> j) => OutputRecord(
    path: j['path'] as String,
    name: j['name'] as String,
    kind: j['kind'] as String,
    sizeBytes: (j['size'] as num).toInt(),
    createdAtMs: (j['at'] as num).toInt(),
    toolId: j['tool'] as String?,
    inputBytes: (j['inputSize'] as num?)?.toInt(),
  );
}

/// Global, persisted app state. Everything is stored on-device only.
class AppState {
  AppState._();
  static final AppState instance = AppState._();

  SharedPreferences? _prefs;

  final ValueNotifier<int> accentIndex = ValueNotifier(0);

  /// 0 = dark (default identity), 1 = light, 2 = follow system.
  final ValueNotifier<int> themeModeIndex = ValueNotifier(0);
  final ValueNotifier<bool> haptics = ValueNotifier(true);

  /// Calm the interface down: no decorative loops, instant transitions.
  /// Combined with the system setting by `Motion.of(context)`.
  final ValueNotifier<bool> reduceMotion = ValueNotifier(false);

  /// Run long jobs in the background (foreground service + notification)
  /// so the user can leave the tool screen while work continues.
  final ValueNotifier<bool> backgroundJobs = ValueNotifier(true);
  final ValueNotifier<bool> onboardingDone = ValueNotifier(false);
  final ValueNotifier<List<OutputRecord>> outputs = ValueNotifier(const []);
  final ValueNotifier<Set<String>> favorites = ValueNotifier(const {});
  final ValueNotifier<List<String>> recentTools = ValueNotifier(const []);

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs!;
    accentIndex.value = (p.getInt('accent') ?? 0).clamp(0, 5);
    themeModeIndex.value = p.getInt('themeMode') ?? 0;
    haptics.value = p.getBool('haptics') ?? true;
    reduceMotion.value = p.getBool('reduceMotion') ?? false;
    backgroundJobs.value = p.getBool('backgroundJobs') ?? true;
    onboardingDone.value = p.getBool('onboardingDone') ?? false;
    favorites.value = (p.getStringList('favorites') ?? const []).toSet();
    recentTools.value = p.getStringList('recentTools') ?? const [];
    final raw = p.getStringList('outputs') ?? const [];
    final list = <OutputRecord>[];
    for (final r in raw) {
      try {
        final rec = OutputRecord.fromJson(
          jsonDecode(r) as Map<String, dynamic>,
        );
        if (File(rec.path).existsSync()) list.add(rec);
      } catch (_) {
        // Skip corrupted entries silently.
      }
    }
    outputs.value = list;
  }

  Future<void> _saveOutputs() async {
    await _prefs?.setStringList(
      'outputs',
      outputs.value.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }

  /// Registers a freshly produced file and returns its record.
  Future<OutputRecord> registerOutput(File file, String kind) async {
    final size = await file.length();
    final rec = OutputRecord(
      path: file.path,
      name: file.uri.pathSegments.last,
      kind: kind,
      sizeBytes: size,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    final next = [rec, ...outputs.value.where((e) => e.path != rec.path)];
    outputs.value = next.take(200).toList();
    await _saveOutputs();
    return rec;
  }

  Future<void> removeOutput(OutputRecord rec, {bool deleteFile = false}) async {
    outputs.value = outputs.value.where((e) => e.path != rec.path).toList();
    await _saveOutputs();
    if (deleteFile) {
      try {
        await File(rec.path).delete();
      } catch (_) {}
    }
  }

  Future<void> renameOutput(OutputRecord rec, String newName) async {
    final dir = File(rec.path).parent.path;
    final target = File('$dir/$newName');
    await File(rec.path).rename(target.path);
    final renamed = OutputRecord(
      path: target.path,
      name: newName,
      kind: rec.kind,
      sizeBytes: rec.sizeBytes,
      createdAtMs: rec.createdAtMs,
    );
    outputs.value = outputs.value
        .map((e) => e.path == rec.path ? renamed : e)
        .toList();
    await _saveOutputs();
  }

  Future<void> clearRecents() async {
    outputs.value = const [];
    recentTools.value = const [];
    await _prefs?.remove('outputs');
    await _prefs?.remove('recentTools');
  }

  Future<void> toggleFavorite(String toolId) async {
    final next = {...favorites.value};
    if (!next.remove(toolId)) next.add(toolId);
    favorites.value = next;
    await _prefs?.setStringList('favorites', next.toList());
  }

  Future<void> markToolUsed(String toolId) async {
    final next = [toolId, ...recentTools.value.where((e) => e != toolId)];
    recentTools.value = next.take(8).toList();
    await _prefs?.setStringList('recentTools', recentTools.value);
  }

  Future<void> setThemeMode(int i) async {
    themeModeIndex.value = i;
    await _prefs?.setInt('themeMode', i);
  }

  Future<void> setAccent(int i) async {
    accentIndex.value = i;
    await _prefs?.setInt('accent', i);
  }

  Future<void> setHaptics(bool v) async {
    haptics.value = v;
    await _prefs?.setBool('haptics', v);
  }

  Future<void> setReduceMotion(bool v) async {
    reduceMotion.value = v;
    await _prefs?.setBool('reduceMotion', v);
  }

  Future<void> setBackgroundJobs(bool v) async {
    backgroundJobs.value = v;
    await _prefs?.setBool('backgroundJobs', v);
  }

  Future<void> setOnboardingDone(bool v) async {
    onboardingDone.value = v;
    await _prefs?.setBool('onboardingDone', v);
  }

  void tap() {
    if (haptics.value) HapticFeedback.selectionClick();
  }

  void success() {
    if (haptics.value) HapticFeedback.mediumImpact();
  }
}

/// Output folders under the app documents directory:
/// AlaaStudioPro/{PDF,Video,Images,Audio,Text}
class OutputDirs {
  static Future<Directory> _base() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/AlaaStudioPro');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<Directory> forKind(String kind) async {
    final base = await _base();
    final sub = switch (kind) {
      'pdf' => 'PDF',
      'video' => 'Video',
      'image' => 'Images',
      'audio' => 'Audio',
      _ => 'Text',
    };
    final dir = Directory('${base.path}/$sub');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// A fresh timestamped output file path, e.g. pdf_merge_20261219_061500.pdf
  static Future<File> newFile(String kind, String prefix, String ext) async {
    final dir = await forKind(kind);
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
    var file = File('${dir.path}/${prefix}_$stamp.$ext');
    var i = 1;
    while (await file.exists()) {
      file = File('${dir.path}/${prefix}_${stamp}_$i.$ext');
      i++;
    }
    return file;
  }

  static Future<int> totalBytes() async {
    final base = await _base();
    var total = 0;
    await for (final e in base.list(recursive: true)) {
      if (e is File) total += await e.length();
    }
    return total;
  }

  /// Deletes temporary cache files created while editing.
  static Future<void> clearCache() async {
    final tmp = await getTemporaryDirectory();
    await for (final e in tmp.list()) {
      try {
        await e.delete(recursive: true);
      } catch (_) {}
    }
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes بايت';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} ك.ب';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} ج.ب';
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String formatDate(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}
