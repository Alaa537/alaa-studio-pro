import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import 'app_state.dart';
import 'catalog.dart';
import 'file_service.dart';
import 'widgets.dart';

part 'tool_scaffold_state.dart';

/// Persisted per-tool settings: a tiny JSON key-value store in
/// shared_preferences, one entry per tool id (`tool_settings_v1::<id>`).
/// Values must be JSON-encodable (num / bool / String / List / Map).
class ToolSettingsController extends ChangeNotifier {
  ToolSettingsController(
    this.toolId, {
    Map<String, Object?> defaults = const {},
  }) : _defaults = Map.of(defaults),
       _values = Map.of(defaults);

  final String toolId;
  final Map<String, Object?> _defaults;
  Map<String, Object?> _values;
  Timer? _saveTimer;
  bool _loaded = false;

  Map<String, Object?> get values => Map.unmodifiable(_values);
  Map<String, Object?> get defaults => Map.unmodifiable(_defaults);

  T get<T>(String key, T fallback) {
    final v = _values[key];
    if (v is T) return v;
    if (v is num && T == double) return v.toDouble() as T;
    if (v is num && T == int) return v.round() as T;
    return fallback;
  }

  int getInt(String key, int fallback) => get<int>(key, fallback);
  double getDouble(String key, double fallback) => get<double>(key, fallback);
  bool getBool(String key, bool fallback) => get<bool>(key, fallback);
  String getString(String key, String fallback) => get<String>(key, fallback);

  void set(String key, Object? value) {
    if (_values[key] == value) return;
    _values[key] = value;
    notifyListeners();
    _scheduleSave();
  }

  /// Back to the tool's defaults (and forget the saved copy).
  Future<void> reset() async {
    _values = Map.of(_defaults);
    notifyListeners();
    _saveTimer?.cancel();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  String get _key => 'tool_settings_v1::$toolId';

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _values = {..._defaults, ...decoded};
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[ToolSettings $toolId] load: $e');
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_key, jsonEncode(_values));
      } catch (e) {
        debugPrint('[ToolSettings $toolId] save: $e');
      }
    });
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}

/// Builds a tool's settings section. Rebuilt whenever a value changes, so
/// read current values from [settings] inside the builder.
typedef ToolSettingsBuilder = Widget Function(
  BuildContext context,
  ToolSettingsController settings,
  List<PickedFile> files,
);

/// The standard shell for one tool screen (v4 pattern, see
/// video_compress_tool.dart for the reference implementation):
///
/// header (icon + name + شرح sheet) → step 1: pick file(s) with
/// name/size preview and change/remove → step 2: basic settings (+ reset
/// to defaults) with an optional collapsed «خيارات متقدمة» section →
/// fixed primary button, disabled until enough files are picked.
///
/// Last-used settings are remembered per tool via [ToolSettingsController]
/// and handed to [onRun]; [onRun] owns processing (JobManager) and
/// navigation to the result.
class ToolScaffold extends StatefulWidget {
  const ToolScaffold({
    super.key,
    required this.tool,
    required this.onRun,
    this.settingsBuilder,
    this.advancedBuilder,
    this.defaultSettings = const {},
    this.allowMultiple = false,
    this.minFiles = 1,
    this.requireFile = true,
    this.extensions,
    this.fileType = FileType.any,
    this.pickLabel,
    this.fileStepTitle = 'اختر الملف',
    this.settingsTitle = 'الإعدادات',
    this.runLabel = 'تنفيذ',
    this.runIcon = Icons.play_arrow_rounded,
    this.initialFiles = const [],
  });

  final ToolDef tool;

  /// Runs the tool. Awaited with a busy button; errors are the caller's to
  /// surface (showError) — uncaught ones get a generic Arabic message.
  final Future<void> Function(
    List<PickedFile> files,
    ToolSettingsController settings,
  )
  onRun;

  final ToolSettingsBuilder? settingsBuilder;
  final ToolSettingsBuilder? advancedBuilder;
  final Map<String, Object?> defaultSettings;

  final bool allowMultiple;
  final int minFiles;

  /// False for tools that create from nothing (e.g. text → PDF).
  final bool requireFile;
  final List<String>? extensions;
  final FileType fileType;
  final String? pickLabel;
  final String fileStepTitle;
  final String settingsTitle;
  final String runLabel;
  final IconData runIcon;
  final List<PickedFile> initialFiles;

  @override
  State<ToolScaffold> createState() => _ToolScaffoldState();
}
