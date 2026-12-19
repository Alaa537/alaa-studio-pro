import 'package:flutter/services.dart';

/// Thin wrapper over the Kotlin side (MainActivity):
/// - renders PDF pages with Android's built-in PdfRenderer (offline),
/// - opens external links (Telegram) in the user's browser/app,
/// - returns files shared/opened into the app via VIEW/SEND intents.
class NativeBridge {
  static const _channel = MethodChannel('com.alaadev.studiopro/native');

  /// Renders one PDF page to a PNG file at [outPath]. Returns page count.
  /// Throws PlatformException with code 'password' for protected files.
  static Future<int> renderPdfPage({
    required String pdfPath,
    required int pageIndex,
    required String outPath,
    int widthPx = 1240,
  }) async {
    final count = await _channel.invokeMethod<int>('renderPdfPage', {
      'path': pdfPath,
      'page': pageIndex,
      'out': outPath,
      'width': widthPx,
    });
    return count ?? 0;
  }

  static Future<int> pdfPageCount(String pdfPath) async {
    final count = await _channel.invokeMethod<int>('pdfPageCount', {
      'path': pdfPath,
    });
    return count ?? 0;
  }

  static Future<bool> openExternal(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// If the app was launched by opening/sharing a file into it, returns
  /// {'path': localCopyPath, 'mime': mimeType, 'name': displayName}.
  static Future<Map<String, String>?> consumeSharedFile() async {
    try {
      final res = await _channel.invokeMapMethod<String, String>(
        'consumeSharedFile',
      );
      if (res == null || (res['path'] ?? '').isEmpty) return null;
      return res;
    } on Exception {
      return null;
    }
  }

  // ---------------------------------------------------------------------
  // v4 additions (stage 5): job foreground service, notifications,
  // in-memory PDF page rendering, screen/orientation helpers.
  // Everything below is additive; the methods above are unchanged.
  // ---------------------------------------------------------------------

  /// Called when the user taps «إلغاء» on a job progress notification.
  /// Set by JobManager.init(); may also be set directly.
  static void Function(String jobId)? onCancelRequested;

  /// Called when the user taps a job notification (progress or done).
  /// Set by JobManager.init(); the shell navigates to ProcessingScreen.
  static void Function(String jobId)? onOpenJob;

  /// Called when the activity enters/leaves picture-in-picture.
  /// Set by ProPlayer while it is mounted.
  static void Function(bool inPip)? onPipModeChanged;

  /// v5: called when the user taps play/pause inside the PiP window.
  /// Argument is 'togglePlay'. Set by ProPlayer while it is mounted.
  static void Function(String action)? onPipAction;

  /// v5: launcher shortcut tapped while the app was already running.
  /// Argument: {'alaa.shortcut.action': ..., 'alaa.shortcut.tool_id': ...}.
  static void Function(Map<String, String> extras)? onShortcut;

  /// v5: shortcut that launched the app (cold start), consumed once.
  static Future<Map<String, String>?> consumeShortcut() async {
    try {
      ensureJobHandlersInstalled();
      final res = await _channel.invokeMapMethod<String, String>(
        'consumeShortcut',
      );
      if (res == null || res.isEmpty) return null;
      return res;
    } on Exception {
      return null;
    }
  }

  static bool _jobHandlersInstalled = false;

  /// Installs the Dart-side handler for native→Dart job events on the
  /// existing channel. NOTE: this replaces any previous
  /// setMethodCallHandler on 'com.alaadev.studiopro/native' — there is
  /// currently no other handler, and future native→Dart events should be
  /// added here rather than installing a competing handler.
  /// Idempotent; also flushes any cancel/open event that arrived natively
  /// before Dart was ready (handled on the Kotlin side).
  static void ensureJobHandlersInstalled() {
    if (_jobHandlersInstalled) return;
    _jobHandlersInstalled = true;
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      final jobId = args is Map
          ? (args['jobId'] as String? ?? '')
          : (args as String? ?? '');
      switch (call.method) {
        case 'onCancelRequested':
          if (jobId.isNotEmpty) onCancelRequested?.call(jobId);
        case 'onOpenJob':
          if (jobId.isNotEmpty) onOpenJob?.call(jobId);
        case 'onPipModeChanged':
          onPipModeChanged?.call(args is Map && args['inPip'] == true);
        case 'onShortcut':
          if (args is Map) {
            onShortcut?.call(
              args.map((k, v) => MapEntry('$k', '${v ?? ''}')),
            );
          }
        case 'onPipAction':
          // v5: PiP window play/pause RemoteAction (see MainActivity).
          onPipAction?.call(
            args is Map ? (args['action'] as String? ?? '') : '',
          );
      }
      return null;
    });
    // Ask Kotlin to flush events queued before this handler existed.
    _channel.invokeMethod('flushPendingJobEvents').catchError((_) => null);
  }

  /// Start (or attach to) the foreground service for a job and show its
  /// Arabic progress notification. Returns false if the platform refused
  /// (e.g. started from background on Android 12+); processing continues
  /// regardless — only the notification/keep-alive is missing.
  static Future<bool> jobStart({
    required String jobId,
    required String title,
    String? stage,
    String? toolId,
    String? kind,
    String? outputKind,
    String? outputPath,
    int? startedAtMs,
  }) async {
    try {
      ensureJobHandlersInstalled();
      final ok = await _channel.invokeMethod<bool>('jobStart', {
        'jobId': jobId,
        'title': title,
        'stage': stage,
        'toolId': toolId,
        'kind': kind,
        'outputKind': outputKind,
        'outputPath': outputPath,
        'startedAtMs': startedAtMs,
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Update a job's progress notification. [progress] is 0..1 or null for
  /// indeterminate. Native side throttles to ≤2 updates/second.
  static Future<bool> jobUpdate({
    required String jobId,
    double? progress,
    String? stage,
    String? outputPath,
    String? status,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('jobUpdate', {
        'jobId': jobId,
        'progress': progress,
        'stage': stage,
        'outputPath': outputPath,
        'status': status,
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Finish a job: removes its progress notification, posts a
  /// success/failure notification (high-importance channel), and stops the
  /// foreground service + releases the WakeLock when no jobs remain.
  static Future<bool> jobFinish({
    required String jobId,
    required String title,
    required bool success,
    String? message,
    String? status,
    String? outputPath,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('jobFinish', {
        'jobId': jobId,
        'title': title,
        'success': success,
        'message': message,
        'status': status,
        'outputPath': outputPath,
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Request POST_NOTIFICATIONS on Android 13+ (API 33). Returns true if
  /// notifications are allowed afterwards (always true below API 33).
  /// Call from a user-visible moment (e.g. first long job), not at startup.
  static Future<bool> requestNotificationPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// 'granted' | 'denied' | 'notDetermined' | 'unsupported'.
  /// Below API 33 this returns 'granted' (no runtime permission exists).
  static Future<String> notificationPermissionStatus() async {
    try {
      final s = await _channel.invokeMethod<String>(
        'notificationPermissionStatus',
      );
      return s ?? 'unsupported';
    } on Exception {
      return 'unsupported';
    }
  }

  /// Open the system battery-optimization settings list so the user can
  /// exempt Alaa Studio Pro (helps long jobs on aggressive OEMs). We do
  /// NOT hold REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, so this only opens
  /// settings; the user decides.
  static Future<bool> openBatterySettings() async {
    try {
      final ok = await _channel.invokeMethod<bool>('openBatterySettings');
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Render one PDF page to encoded image bytes in memory (for the v4 PDF
  /// reader / page picker — no temp file needed).
  ///
  /// [widthPx] is the bitmap width (clamped natively to 100..4000);
  /// height follows the page aspect ratio. [format] is 'png' (default,
  /// lossless) or 'jpeg' (smaller, quality 85, white background).
  ///
  /// Throws [PlatformException] with code 'password' for protected files
  /// (same contract as [renderPdfPage]); returns null on other failures.
  static Future<Uint8List?> renderPdfPageBytes({
    required String pdfPath,
    required int pageIndex,
    int widthPx = 1240,
    String format = 'png',
  }) async {
    try {
      return await _channel.invokeMethod<Uint8List>('renderPdfPageBytes', {
        'path': pdfPath,
        'page': pageIndex,
        'width': widthPx,
        'format': format,
      });
    } on PlatformException catch (e) {
      if (e.code == 'password') rethrow;
      return null;
    } on Exception {
      return null;
    }
  }

  /// Keep the screen on while true (FLAG_KEEP_SCREEN_ON), e.g. while the
  /// PDF reader or video player is open. Remember to turn it off on exit.
  static Future<bool> keepScreenOn(bool on) async {
    try {
      final ok = await _channel.invokeMethod<bool>('keepScreenOn', {'on': on});
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  // ---------------------------------------------------------------------
  // Part 3/5 additions: keep-screen-on alias, volume, brightness, PiP,
  // OEM auto-start settings, durable job-record directory.
  // Every method is safe: failures return false / -1 / null, never throw.
  // ---------------------------------------------------------------------

  /// FLAG_KEEP_SCREEN_ON (player while playing, reader while reading).
  /// Alias of [keepScreenOn] with the part-3 name.
  static Future<bool> setKeepScreenOn(bool on) async {
    try {
      final ok = await _channel.invokeMethod<bool>('setKeepScreenOn', {
        'on': on,
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Music-stream volume 0..1, or -1 if unavailable.
  static Future<double> getVolume() async {
    try {
      final v = await _channel.invokeMethod<double>('getVolume');
      return v ?? -1;
    } on Exception {
      return -1;
    }
  }

  /// Set music-stream volume from 0..1 (no system UI).
  static Future<bool> setVolume(double value) async {
    try {
      final ok = await _channel.invokeMethod<bool>('setVolume', {
        'value': value.clamp(0.0, 1.0),
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// This window's brightness: 0.01..1, or -1 = following system.
  static Future<double> getBrightness() async {
    try {
      final v = await _channel.invokeMethod<double>('getBrightness');
      return v ?? -1;
    } on Exception {
      return -1;
    }
  }

  /// Set this window's brightness only (no permission). Negative
  /// restores the system brightness — call on player exit.
  static Future<bool> setBrightness(double value) async {
    try {
      final ok = await _channel.invokeMethod<bool>('setBrightness', {
        'value': value < 0 ? -1.0 : value.clamp(0.01, 1.0),
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// True when PiP exists on this device (Android 8+ + system feature).
  static Future<bool> isPipSupported() async {
    try {
      ensureJobHandlersInstalled();
      final ok = await _channel.invokeMethod<bool>('isPipSupported');
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Enter picture-in-picture with the given aspect ratio. Returns
  /// false when unsupported/refused so the UI can explain in Arabic.
  static Future<bool> enterPip({
    required int aspectW,
    required int aspectH,
  }) async {
    try {
      ensureJobHandlersInstalled();
      final ok = await _channel.invokeMethod<bool>('enterPip', {
        'aspectW': aspectW,
        'aspectH': aspectH,
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// v5 (ProPlayer v2): tell Kotlin whether leaving the app should
  /// auto-enter PiP ([enabled] while [playing]) and the aspect ratio
  /// to use; also refreshes the PiP play/pause action icon. Call on
  /// play/pause changes and with enabled=false on player dispose.
  static Future<bool> setPlayerPipState({
    required bool enabled,
    required bool playing,
    required int aspectW,
    required int aspectH,
  }) async {
    try {
      ensureJobHandlersInstalled();
      final ok = await _channel.invokeMethod<bool>('setPlayerPipState', {
        'enabled': enabled,
        'playing': playing,
        'aspectW': aspectW,
        'aspectH': aspectH,
      });
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// Open the OEM auto-start/background screen (Xiaomi/Oppo/Samsung/
  /// Huawei) with safe fallbacks. Returns which target opened:
  /// 'autostart' | 'appSettings' | 'battery' | 'none'. Opening a screen
  /// never guarantees background survival.
  static Future<String> openAutoStartSettings() async {
    try {
      final s = await _channel.invokeMethod<String>('openAutoStartSettings');
      return s ?? 'none';
    } on Exception {
      return 'none';
    }
  }

  /// Directory of Kotlin-written per-job JSON records
  /// (`<filesDir>/job_records`), read by JobManager reconcile.
  /// Null when unavailable (tests/desktop).
  static Future<String?> jobRecordsDir() async {
    try {
      return await _channel.invokeMethod<String>('jobRecordsDir');
    } on Exception {
      return null;
    }
  }

  /// Lock/unlock screen orientation via SystemChrome (pure Dart, no
  /// native round-trip). [AppOrientation.auto] restores all orientations.
  static Future<void> setOrientation(AppOrientation orientation) {
    return SystemChrome.setPreferredOrientations(switch (orientation) {
      AppOrientation.portrait => const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
      AppOrientation.landscape => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      AppOrientation.auto => DeviceOrientation.values,
    });
  }
}

/// Orientation choices for [NativeBridge.setOrientation].
enum AppOrientation { portrait, landscape, auto }
