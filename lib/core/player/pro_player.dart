import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';
import '../../features/video/video_service.dart';
import '../app_state.dart';
import '../catalog.dart';
import '../file_service.dart';
import '../native_bridge.dart';
import 'player_extras.dart';
import 'player_models.dart';
import 'player_settings_screen.dart';

export 'player_models.dart'
    show
        PlayerBookmark,
        PlayerFitMode,
        PlayerRepeatMode,
        PlayerSettings,
        PlayerSleepOption,
        ProPlayerItem;

part 'player_gestures.dart';
part 'player_playlist_sheet.dart';
part 'player_sheets.dart';
part 'player_tracks_sheets.dart';
part 'pro_player_ui.dart';

/// Professional offline media player (video or audio) built on the
/// existing video_player dependency only. v2 additions:
///
/// - Gestures (each toggleable in player settings): horizontal drag
///   seek with a target/delta bubble, pinch zoom + pan (double-tap
///   resets), fit/fill/stretch/16:9/4:3, double-tap seek amount
///   5/10/15/30s, long-press 2x, vertical volume/brightness drags,
///   and a controls lock that opens with a long press.
/// - Speeds 0.25–3x (last choice remembered), repeat off/file/
///   playlist, A-B loop, frame step ±1 (probed fps, else 1/30s),
///   colored bookmarks persisted per file, frame snapshot saved to
///   the library, sleep timer 15/30/60/end-of-file.
/// - External SRT/VTT subtitles via video_player closed captions
///   (style + timing offset persisted); ASS/SSA explicitly
///   unsupported. Embedded audio tracks can be switched when the
///   platform supports it (video_player 2.14.1 Android does);
///   embedded subtitle tracks have no switching API and are shown
///   as probe information only.
/// - Playlist via [ProPlayer.playlist]: auto-next, shuffle,
///   drag-reorder, «التالي» badge near the end.
/// - Auto PiP on leaving the app while playing + PiP play/pause
///   action (native side), keep-screen-on while playing, per-file
///   resume position, Arabic errors with «افتح بتطبيق آخر».
class ProPlayer extends StatefulWidget {
  const ProPlayer(
    this.path, {
    super.key,
    this.isAudio = false,
    this.autoPlay = false,
    this.compact = false,
    this.onEditRequested,
  }) : playlistItems = null,
       playlistIndex = 0;

  /// Playlist player. The library/coordinator wires it like:
  ///
  /// ```dart
  /// ProPlayer.playlist(
  ///   items: [for (final f in files) ProPlayerItem(f.path, name: f.name)],
  ///   initialIndex: tappedIndex,
  ///   autoPlay: true,
  ///   onEditRequested: (path) => openEditor(context, path),
  /// )
  /// ```
  ProPlayer.playlist({
    super.key,
    required List<ProPlayerItem> items,
    int initialIndex = 0,
    this.autoPlay = false,
    this.compact = false,
    this.onEditRequested,
  }) : assert(items.isNotEmpty, 'playlist needs at least one item'),
       playlistItems = items,
       playlistIndex = initialIndex.clamp(0, items.length - 1),
       path = items[initialIndex.clamp(0, items.length - 1)].path,
       isAudio = items[initialIndex.clamp(0, items.length - 1)].isAudio;

  final String path;
  final bool isAudio;
  final bool autoPlay;

  /// Compact = play/seek/time/mute only (result previews, library rows).
  final bool compact;

  /// Playlist items when built with [ProPlayer.playlist], else null.
  final List<ProPlayerItem>? playlistItems;
  final int playlistIndex;

  /// Called with the current file path when the user taps «تعديل».
  /// The editor studio lives in lib/features/editor/ (another team);
  /// the coordinator passes a callback that opens it. The edit button
  /// is hidden when this is null.
  final void Function(String path)? onEditRequested;

  @override
  State<ProPlayer> createState() => _ProPlayerState();
}

class _ProPlayerState extends State<ProPlayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  VideoPlayerController? _c;
  SharedPreferences? _prefs;
  bool _ready = false;
  bool _failed = false;
  bool _disposed = false;
  bool _inFullscreen = false;
  bool _settingsLoaded = false;
  bool _endHandled = false;
  double _surfaceWidth = 0;
  Size _surfaceSize = Size.zero;
  Offset? _doubleTapAt;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _hideTimer;
  Timer? _flashTimer;
  Timer? _levelTimer;
  Timer? _noteTimer;
  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;

  // Playlist state.
  late List<ProPlayerItem> _queue;
  late int _queueIndex;
  List<int> _order = const [];
  final _shuffle = ValueNotifier(false);

  // Native / PiP state.
  bool _keepScreenOn = false;
  bool _wasPlaying = false;
  double? _originalBrightness; // restored on dispose; -1 = system
  double _volume = 0.5;
  double _brightness = 0.5;
  final _level = ValueNotifier<(bool, double)?>(null); // (isVolume, 0..1)
  final _inPip = ValueNotifier(false);

  // Playback state (notifiers so the fullscreen route, which reuses
  // this state and controller, rebuilds in sync).
  final _settings = ValueNotifier(PlayerSettings.defaults);
  final _controls = ValueNotifier(true);
  final _muted = ValueNotifier(false);
  final _boost = ValueNotifier(false);
  final _locked = ValueNotifier(false);
  final _flash = ValueNotifier<(bool, int, int)?>(null); // fwd,count,sec
  final _note = ValueNotifier<String?>(null);
  final _ab = ValueNotifier<(Duration?, Duration?)>((null, null));
  final _bookmarks = ValueNotifier<List<PlayerBookmark>>(const []);
  final _sleep = ValueNotifier(PlayerSleepOption.off);
  final _subtitleName = ValueNotifier<String?>(null);
  final _seekDrag = ValueNotifier<(Duration, int)?>(null); // target,deltaSec
  final _zoom = ValueNotifier<(double, Offset)>((1, Offset.zero));
  late final AnimationController _playAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  // Gesture scratch state (handlers in player_gestures.dart).
  int _gestureMode = 0; // 0 none, 1 seek, 2 level, 3 pinch, 4 pan
  Offset _gestureStartFocal = Offset.zero;
  Duration _gestureStartPosition = Duration.zero;
  bool _gestureLevelIsVolume = true;
  double _pinchStartScale = 1;
  Offset _pinchStartOffset = Offset.zero;
  Offset _pinchStartFocal = Offset.zero;

  // Probe detail for the current file (fps/bitrate/channels/streams).
  double? _fps;
  _StreamDetail? _detail;
  String? _detailPath;

  ProPlayerItem get _item => _queue[_queueIndex];
  String get _currentPath => _item.path;
  bool get _isAudio => _item.isAudio;
  bool get _isPlaylist => _queue.length > 1;
  String get _posKey => 'pro_player_pos_v1::$_currentPath';
  String get _bookmarksKey => 'pro_player_bookmarks_v1::$_currentPath';
  String get _subtitleKey => 'pro_player_subtitle_v1::$_currentPath';
  String get _fileName => _item.displayName;
  PlayerSettings get _s => _settings.value;

  @override
  void initState() {
    super.initState();
    _resetQueueFromWidget();
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.onPipModeChanged = _onPipModeChanged;
    NativeBridge.onPipAction = _onPipAction;
    NativeBridge.getBrightness().then((v) {
      _originalBrightness = v;
      if (v >= 0) _brightness = v;
    });
    NativeBridge.getVolume().then((v) {
      if (v >= 0) _volume = v;
    });
    _init(autoplay: widget.autoPlay);
  }

  void _resetQueueFromWidget() {
    final items = widget.playlistItems;
    if (items != null && items.isNotEmpty) {
      _queue = List.of(items);
      _queueIndex = widget.playlistIndex.clamp(0, _queue.length - 1);
    } else {
      _queue = [ProPlayerItem(widget.path, isAudio: widget.isAudio)];
      _queueIndex = 0;
    }
    _order = [for (var i = 0; i < _queue.length; i++) i];
    _shuffle.value = false;
  }

  @override
  void didUpdateWidget(ProPlayer old) {
    super.didUpdateWidget(old);
    final oldItems = old.playlistItems;
    final newItems = widget.playlistItems;
    final playlistChanged =
        (oldItems == null) != (newItems == null) ||
        (oldItems != null &&
            newItems != null &&
            (oldItems.length != newItems.length ||
                old.playlistIndex != widget.playlistIndex ||
                oldItems[old.playlistIndex].path !=
                    newItems[widget.playlistIndex].path));
    if (playlistChanged ||
        (newItems == null &&
            (old.path != widget.path || old.isAudio != widget.isAudio))) {
      _teardown();
      _resetQueueFromWidget();
      _resetPerFileState();
      _ready = false;
      _failed = false;
      _init(autoplay: widget.autoPlay);
    }
  }

  void _resetPerFileState() {
    _endHandled = false;
    _ab.value = (null, null);
    _bookmarks.value = const [];
    _subtitleName.value = null;
    _fps = null;
    _detail = null;
    _detailPath = null;
    _zoom.value = (1, Offset.zero);
    _seekDrag.value = null;
    _boost.value = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!_inPip.value) _applyKeepScreenOn(false);
    } else if (state == AppLifecycleState.resumed) {
      if (_c?.value.isPlaying ?? false) _applyKeepScreenOn(true);
    }
  }

  void _applyKeepScreenOn(bool on) {
    if (_keepScreenOn == on) return;
    _keepScreenOn = on;
    NativeBridge.setKeepScreenOn(on);
  }

  void _onPipModeChanged(bool inPip) {
    if (_disposed) return;
    _inPip.value = inPip;
    if (inPip) {
      _controls.value = false;
      _hideTimer?.cancel();
    } else {
      _controls.value = true;
      _armHideTimer();
      if (_c?.value.isPlaying ?? false) _applyKeepScreenOn(true);
    }
  }

  /// PiP window play/pause button (native RemoteAction).
  void _onPipAction(String action) {
    if (_disposed || widget.compact) return;
    if (action == 'togglePlay') _togglePlay();
  }

  /// Tells Kotlin the auto-PiP state + current play state (for the
  /// PiP action icon). Compact previews never claim auto-PiP.
  void _syncPipState({bool enabled = true}) {
    if (widget.compact || _isAudio) return;
    final size = _c?.value.size;
    NativeBridge.setPlayerPipState(
      enabled: enabled && _s.autoPip,
      playing: _c?.value.isPlaying ?? false,
      aspectW: (size != null && size.width > 0) ? size.width.round() : 16,
      aspectH: (size != null && size.height > 0) ? size.height.round() : 9,
    );
  }

  Future<void> _enterPip() async {
    AppState.instance.tap();
    final size = _c?.value.size;
    var w = 16, h = 9;
    if (size != null && size.width > 0 && size.height > 0) {
      w = size.width.round();
      h = size.height.round();
    }
    final ok = await NativeBridge.enterPip(aspectW: w, aspectH: h);
    if (!ok && mounted && !_disposed) {
      _showNote('النافذة المصغرة غير مدعومة على هذا الجهاز');
    }
  }

  // ------------------------------------------------------------- loading
  Future<void> _init({required bool autoplay}) async {
    final path = _currentPath;
    final controller = VideoPlayerController.file(File(path));
    _c = controller;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      if (!_settingsLoaded) {
        _settingsLoaded = true;
        _settings.value = PlayerSettings.decode(
          _prefs?.getString(PlayerSettings.prefsKey),
        );
      }
      _bookmarks.value = PlayerBookmark.decodeList(
        _prefs?.getString(_bookmarksKey),
      );
      await controller.initialize();
      if (_disposed || _c != controller) return;
      controller.addListener(_onValue);
      await controller.setPlaybackSpeed(_s.speed);
      await controller.setVolume(_muted.value ? 0 : 1);
      _applyLooping();
      controller.setCaptionOffset(Duration(milliseconds: -_s.captionOffsetMs));
      // Remembered external subtitle for this exact file.
      final savedSubtitle = _prefs?.getString(_subtitleKey);
      if (savedSubtitle != null && File(savedSubtitle).existsSync()) {
        await _loadSubtitleFile(savedSubtitle, silent: true);
        if (_disposed || _c != controller) return;
      }
      // Resume where the user left this exact file (unless basically
      // done, or resume is turned off in settings).
      final savedMs = _prefs?.getInt(_posKey) ?? 0;
      final totalMs = controller.value.duration.inMilliseconds;
      if (_s.resumePosition &&
          savedMs > 3000 &&
          totalMs > 0 &&
          savedMs < totalMs - 5000) {
        await controller.seekTo(Duration(milliseconds: savedMs));
        _showNote(
          'كمّلنا من ${formatDuration(Duration(milliseconds: savedMs))}',
        );
      }
      if (mounted) setState(() => _ready = true);
      _syncPipState();
      unawaited(_fetchProbeDetail(path));
      if (autoplay) {
        await controller.play();
        _armHideTimer();
      }
    } catch (e) {
      debugPrint('[ProPlayer] $path: $e');
      if (mounted && !_disposed && _c == controller) {
        setState(() => _failed = true);
      }
    }
  }

  /// Loads another playlist item (or replays the current one).
  Future<void> _loadItem(int index, {bool autoplay = true}) async {
    if (index < 0 || index >= _queue.length) return;
    _teardown();
    _queueIndex = index;
    _resetPerFileState();
    if (mounted) {
      setState(() {
        _ready = false;
        _failed = false;
      });
    }
    await _init(autoplay: autoplay);
  }

  void _onValue() {
    final c = _c;
    if (c == null || _disposed) return;
    final v = c.value;
    if (v.hasError && !_failed) {
      debugPrint('[ProPlayer] playback error: ${v.errorDescription}');
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (v.isPlaying != _wasPlaying) {
      _wasPlaying = v.isPlaying;
      _applyKeepScreenOn(v.isPlaying);
      _syncPipState();
    }
    if (v.isPlaying) {
      if (!_playAnim.isCompleted) _playAnim.forward();
    } else if (!_playAnim.isDismissed) {
      _playAnim.reverse();
    }
    // A-B loop.
    final (a, b) = _ab.value;
    if (a != null && b != null && v.isPlaying && v.position >= b) {
      c.seekTo(a);
    }
    final now = DateTime.now();
    if (now.difference(_lastSave).inSeconds >= 4) {
      _lastSave = now;
      _savePosition();
    }
    final finished =
        v.duration > Duration.zero &&
        (v.isCompleted || (v.position >= v.duration && !v.isPlaying));
    if (finished && !_endHandled) {
      _endHandled = true;
      _handleFinished();
    } else if (!finished &&
        v.duration > Duration.zero &&
        v.position < v.duration - const Duration(seconds: 2)) {
      _endHandled = false;
    }
  }

  void _handleFinished() {
    _prefs?.remove(_posKey);
    // Sleep timer «نهاية الملف» wins over repeat/playlist advance.
    if (_sleep.value == PlayerSleepOption.endOfFile) {
      _setSleep(PlayerSleepOption.off);
      _controls.value = true;
      _hideTimer?.cancel();
      _showNote('مؤقت النوم: وقفنا عند نهاية الملف');
      return;
    }
    if (_s.repeatMode == PlayerRepeatMode.one ||
        (_s.repeatMode == PlayerRepeatMode.all && !_isPlaylist)) {
      // setLooping normally prevents reaching here; belt and braces.
      _c?.seekTo(Duration.zero);
      _c?.play();
      return;
    }
    final next = playlistNextIndex(
      current: _queueIndex,
      order: _order,
      repeat: _s.repeatMode,
    );
    if (next != null && next != _queueIndex) {
      _loadItem(next);
      return;
    }
    _controls.value = true;
    _hideTimer?.cancel();
  }

  void _savePosition() {
    final c = _c;
    if (c == null || !_ready) return;
    final pos = c.value.position.inMilliseconds;
    final total = c.value.duration.inMilliseconds;
    if (pos > 3000 && total > 0 && pos < total - 5000) {
      _prefs?.setInt(_posKey, pos);
    } else if (pos <= 3000) {
      _prefs?.remove(_posKey);
    }
  }

  void _retry() {
    _teardown();
    _resetPerFileState();
    setState(() => _failed = false);
    _init(autoplay: widget.autoPlay);
  }

  void _teardown() {
    _savePosition();
    _hideTimer?.cancel();
    _flashTimer?.cancel();
    _c?.removeListener(_onValue);
    _c?.dispose();
    _c = null;
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    if (NativeBridge.onPipModeChanged == _onPipModeChanged) {
      NativeBridge.onPipModeChanged = null;
    }
    if (NativeBridge.onPipAction == _onPipAction) {
      NativeBridge.onPipAction = null;
    }
    _syncPipState(enabled: false);
    _applyKeepScreenOn(false);
    final original = _originalBrightness;
    if (original != null) NativeBridge.setBrightness(original);
    _levelTimer?.cancel();
    _noteTimer?.cancel();
    _sleepTimer?.cancel();
    _teardown();
    _playAnim.dispose();
    for (final n in <ChangeNotifier>[
      _controls,
      _muted,
      _boost,
      _locked,
      _flash,
      _note,
      _level,
      _inPip,
      _settings,
      _ab,
      _bookmarks,
      _sleep,
      _subtitleName,
      _seekDrag,
      _zoom,
      _shuffle,
    ]) {
      n.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------- actions
  void _showNote(String text) {
    _note.value = text;
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(milliseconds: 2600), () {
      if (!_disposed) _note.value = null;
    });
  }

  void _armHideTimer() {
    _hideTimer?.cancel();
    if (_locked.value) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!_disposed && (_c?.value.isPlaying ?? false)) {
        _controls.value = false;
      }
    });
  }

  void _toggleControls() {
    if (_locked.value) {
      _showNote('الأزرار مقفولة — اضغط مطولًا على القفل للفتح');
      return;
    }
    AppState.instance.tap();
    _controls.value = !_controls.value;
    if (_controls.value) _armHideTimer();
  }

  Future<void> _togglePlay() async {
    final c = _c;
    if (c == null || !_ready) return;
    AppState.instance.tap();
    if (c.value.isPlaying) {
      await c.pause();
      _savePosition();
      if (!_locked.value) _controls.value = true;
      _hideTimer?.cancel();
    } else {
      if (c.value.duration > Duration.zero &&
          c.value.position >= c.value.duration) {
        await c.seekTo(Duration.zero);
        _endHandled = false;
      }
      await c.play();
      _armHideTimer();
    }
  }

  Future<void> _seekBy(int seconds) async {
    final c = _c;
    if (c == null || !_ready) return;
    final target = c.value.position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > c.value.duration ? c.value.duration : target);
    await c.seekTo(clamped);
    _flash.value = (seconds > 0, (_flash.value?.$2 ?? 0) + 1, seconds.abs());
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 600), () {
      if (!_disposed) _flash.value = null;
    });
    _armHideTimer();
  }

  void _onDoubleTap() {
    if (_locked.value) return;
    // Zoomed in: double-tap returns to normal size (anywhere).
    if (_zoom.value.$1 > 1.01) {
      _zoom.value = (1, Offset.zero);
      _showNote('رجعنا للحجم الطبيعي');
      return;
    }
    if (!_s.doubleTapSeekGesture) return;
    final at = _doubleTapAt;
    if (at == null || _surfaceWidth <= 0) return;
    // Physical sides (left = back, right = forward).
    _seekBy(
      at.dx < _surfaceWidth / 2 ? -_s.doubleTapSeconds : _s.doubleTapSeconds,
    );
  }

  void _updateSettings(PlayerSettings next) {
    final prev = _s;
    _settings.value = next;
    _prefs?.setString(PlayerSettings.prefsKey, next.encode());
    if (next.speed != prev.speed) _c?.setPlaybackSpeed(next.speed);
    if (next.repeatMode != prev.repeatMode) _applyLooping();
    if (next.captionOffsetMs != prev.captionOffsetMs) {
      // video_player looks up caption at position+offset; a positive
      // user offset means "show later", so pass the negation.
      _c?.setCaptionOffset(Duration(milliseconds: -next.captionOffsetMs));
    }
    if (next.autoPip != prev.autoPip) _syncPipState();
  }

  void _applyLooping() {
    final loop =
        _sleep.value != PlayerSleepOption.endOfFile &&
        (_s.repeatMode == PlayerRepeatMode.one ||
            (_s.repeatMode == PlayerRepeatMode.all && !_isPlaylist));
    _c?.setLooping(loop);
  }

  void _setSleep(PlayerSleepOption option) {
    _sleep.value = option;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    final d = option.duration;
    if (d != null) {
      _sleepEndsAt = DateTime.now().add(d);
      _sleepTimer = Timer(d, () {
        if (_disposed) return;
        _sleep.value = PlayerSleepOption.off;
        _sleepEndsAt = null;
        _c?.pause();
        _savePosition();
        if (!_locked.value) _controls.value = true;
        _showNote('مؤقت النوم خلص — وقفنا التشغيل');
      });
    }
    _applyLooping();
  }

  /// Frame step ±1. Pauses first (stepping while playing is useless).
  /// Uses the probed fps; falls back to 1/30s when unknown.
  Future<void> _stepFrame(int direction) async {
    final c = _c;
    if (c == null || !_ready || _isAudio) return;
    if (c.value.isPlaying) await c.pause();
    final step = frameStepDuration(_fps) * direction;
    final target = c.value.position + step;
    await c.seekTo(
      target < Duration.zero
          ? Duration.zero
          : (target > c.value.duration ? c.value.duration : target),
    );
    _showNote(
      _fps != null
          ? 'إطار ${direction > 0 ? 'لقدام' : 'لورا'} (${_fps!.toStringAsFixed(_fps! % 1 == 0 ? 0 : 2)} إطار/ثانية)'
          : 'إطار ${direction > 0 ? 'لقدام' : 'لورا'} (تقدير 30 إطار/ثانية)',
    );
    _armHideTimer();
  }

  /// Saves the current frame to the library as a JPG image.
  Future<void> _snapshotFrame() async {
    final c = _c;
    if (c == null || !_ready || _isAudio) return;
    final posSec = c.value.position.inMilliseconds / 1000.0;
    _showNote('بنلتقط اللقطة...');
    try {
      final out = await OutputDirs.newFile('image', 'frame', 'jpg');
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-ss',
        posSec.toStringAsFixed(3),
        '-i',
        _currentPath,
        '-frames:v',
        '1',
        '-q:v',
        '2',
        out.path,
      ]);
      final rc = await session.getReturnCode();
      final ok =
          ReturnCode.isSuccess(rc) &&
          await out.exists() &&
          await out.length() > 0;
      if (_disposed) return;
      if (!ok) {
        _showNote('اللقطة فشلت — جرّب عند موضع تاني');
        return;
      }
      await AppState.instance.registerOutput(out, 'image');
      if (!_disposed) _showNote('اتحفظت اللقطة في المكتبة');
    } catch (e) {
      debugPrint('[ProPlayer] snapshot: $e');
      if (!_disposed) _showNote('اللقطة فشلت — جرّب تاني');
    }
  }

  // ------------------------------------------------------------ subtitles
  /// Loads an external SRT/VTT file. ASS/SSA get an explicit Arabic
  /// "unsupported" message (video_player renders plain text only).
  Future<bool> _loadSubtitleFile(String path, {bool silent = false}) async {
    final format = subtitleFormatOf(path);
    if (format == 'ass') {
      if (!silent) {
        _showNote('ترجمة ASS/SSA غير مدعومة في المشغل — حوّلها لـ SRT أو VTT');
      }
      return false;
    }
    if (format != 'srt' && format != 'vtt') {
      if (!silent) _showNote('اختر ملف ترجمة بصيغة SRT أو VTT');
      return false;
    }
    try {
      final bytes = await File(path).readAsBytes();
      final text = utf8.decode(bytes, allowMalformed: true);
      final file = format == 'srt'
          ? SubRipCaptionFile(text)
          : WebVTTCaptionFile(text);
      if (file.captions.isEmpty) {
        if (!silent) _showNote('ملف الترجمة فاضي أو صيغته مش مظبوطة');
        return false;
      }
      await _c?.setClosedCaptionFile(Future.value(file));
      _c?.setCaptionOffset(Duration(milliseconds: -_s.captionOffsetMs));
      _subtitleName.value = path.split('/').last;
      _prefs?.setString(_subtitleKey, path);
      if (!silent) _showNote('اتحمّلت الترجمة: ${_subtitleName.value}');
      return true;
    } catch (e) {
      debugPrint('[ProPlayer] subtitle: $e');
      if (!silent) _showNote('مش قادر أقرأ ملف الترجمة ده');
      return false;
    }
  }

  Future<void> _clearSubtitle() async {
    await _c?.setClosedCaptionFile(null);
    _subtitleName.value = null;
    _prefs?.remove(_subtitleKey);
    _showNote('اتشالت الترجمة');
  }

  // ------------------------------------------------------------ bookmarks
  void _addBookmark(int colorIndex) {
    final c = _c;
    if (c == null || !_ready) return;
    final ms = c.value.position.inMilliseconds;
    final next = [
      ..._bookmarks.value.where((b) => (b.positionMs - ms).abs() > 400),
      PlayerBookmark(positionMs: ms, colorIndex: colorIndex),
    ]..sort((a, b) => a.positionMs.compareTo(b.positionMs));
    _bookmarks.value = next;
    _prefs?.setString(_bookmarksKey, PlayerBookmark.encodeList(next));
    _showNote('اتحفظت علامة عند ${formatDuration(c.value.position)}');
  }

  void _removeBookmark(PlayerBookmark bookmark) {
    final next = _bookmarks.value
        .where((b) => b.positionMs != bookmark.positionMs)
        .toList();
    _bookmarks.value = next;
    _prefs?.setString(_bookmarksKey, PlayerBookmark.encodeList(next));
  }

  // -------------------------------------------------------------- probe
  /// Stream detail via FFprobeKit directly: VideoService.probe (the
  /// shared API) does not expose fps/bitrate/channels/stream lists,
  /// so the info sheet + frame step read them here, read-only.
  Future<void> _fetchProbeDetail(String path) async {
    if (_detailPath == path && _detail != null) return;
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final info = session.getMediaInformation();
      if (info == null || _disposed || _currentPath != path) return;
      double? fps;
      int? videoBitrate;
      int? channels;
      String? sampleRate;
      final audioStreams = <String>[];
      final subtitleStreams = <String>[];
      for (final stream in info.getStreams()) {
        final tags = stream.getTags() ?? const {};
        final lang = tags['language']?.toString();
        final title = tags['title']?.toString();
        final label = [
          if (title != null && title.isNotEmpty) title,
          if (lang != null && lang.isNotEmpty && lang != 'und') lang,
          stream.getCodec() ?? '',
        ].where((e) => e.isNotEmpty).join(' • ');
        switch (stream.getType()) {
          case 'video':
            fps ??=
                parseFpsFraction(stream.getAverageFrameRate()) ??
                parseFpsFraction(stream.getRealFrameRate());
            videoBitrate ??= int.tryParse(stream.getBitrate() ?? '');
          case 'audio':
            audioStreams.add(label);
            final ch = stream.getProperty('channels');
            if (channels == null && ch is num) channels = ch.toInt();
            sampleRate ??= stream.getSampleRate();
          case 'subtitle':
            subtitleStreams.add(label);
        }
      }
      _fps = fps;
      _detail = _StreamDetail(
        fps: fps,
        formatBitrate: int.tryParse(info.getBitrate() ?? ''),
        videoBitrate: videoBitrate,
        channels: channels,
        sampleRate: sampleRate,
        audioStreams: audioStreams,
        subtitleStreams: subtitleStreams,
      );
      _detailPath = path;
    } catch (e) {
      debugPrint('[ProPlayer] probe detail: $e');
    }
  }

  Future<void> _openFullscreen(BuildContext context) async {
    if (_inFullscreen) return;
    _inFullscreen = true;
    AppState.instance.tap();
    final aspect = _c?.value.aspectRatio ?? 1;
    final landscape = !_isAudio && aspect >= 1;
    await SystemChrome.setPreferredOrientations(
      landscape
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp],
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (!context.mounted) {
      await _restoreChrome();
      return;
    }
    _controls.value = true;
    _armHideTimer();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          body: _surface(fullscreen: true),
        ),
      ),
    );
    await _restoreChrome();
  }

  Future<void> _restoreChrome() async {
    _inFullscreen = false;
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  // ------------------------------------------------------------------ UI
  @override
  Widget build(BuildContext context) {
    final aspect = (_ready && !_isAudio)
        ? (_c!.value.aspectRatio <= 0 ? 16 / 9 : _c!.value.aspectRatio)
        : 16 / 9;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AspectRatio(
        aspectRatio: _isAudio
            ? (widget.compact ? 16 / 8 : 16 / 9.5)
            : (widget.compact ? 16 / 9 : aspect.clamp(0.5, 2.4)),
        child: _surface(fullscreen: false),
      ),
    );
  }

  Widget _surface({required bool fullscreen}) {
    if (_failed) return _errorFace();
    if (!_ready || _c == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    final c = _c!;
    return LayoutBuilder(
      builder: (context, constraints) {
        _surfaceWidth = constraints.maxWidth;
        _surfaceSize = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Gesture layer under the controls, so buttons/slider in
            // the controls layer always win their own touches.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleControls,
              onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
              onDoubleTap: _onDoubleTap,
              onLongPressStart: (_) => _startBoost(),
              onLongPressEnd: (_) => _endBoost(),
              onLongPressCancel: _endBoost,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onScaleEnd: _onScaleEnd,
              child: ColoredBox(
                color: Colors.black,
                child: _isAudio ? _audioFace(c) : _videoFace(c),
              ),
            ),
            _captionLayer(c),
            _flashLayer(),
            _boostBadge(),
            _seekDragBubble(),
            _noteChip(),
            _levelIndicator(),
            _nextBadge(c),
            ValueListenableBuilder<bool>(
              valueListenable: _inPip,
              builder: (context, inPip, _) => inPip
                  ? const SizedBox.shrink() // PiP: video only.
                  : ValueListenableBuilder<bool>(
                      valueListenable: _locked,
                      builder: (context, locked, _) => locked
                          ? _lockOverlay()
                          : ValueListenableBuilder<bool>(
                              valueListenable: _controls,
                              builder: (context, visible, _) => AnimatedOpacity(
                                opacity: visible ? 1 : 0,
                                duration: const Duration(milliseconds: 260),
                                child: IgnorePointer(
                                  ignoring: !visible,
                                  child: _controlsLayer(context, c, fullscreen),
                                ),
                              ),
                            ),
                    ),
            ),
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: c,
              builder: (context, v, _) => v.isBuffering && v.isPlaying
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }

  void _startBoost() {
    if (_locked.value || !_s.longPressBoostGesture) return;
    final c = _c;
    if (c == null || !c.value.isPlaying || _s.speed >= 2) return;
    _boost.value = true;
    c.setPlaybackSpeed(2);
  }

  void _endBoost() {
    if (!_boost.value) return;
    _boost.value = false;
    _c?.setPlaybackSpeed(_s.speed);
  }
}

/// Extra stream facts for the info sheet / frame step (see
/// [_ProPlayerState._fetchProbeDetail]).
class _StreamDetail {
  const _StreamDetail({
    this.fps,
    this.formatBitrate,
    this.videoBitrate,
    this.channels,
    this.sampleRate,
    this.audioStreams = const [],
    this.subtitleStreams = const [],
  });

  final double? fps;
  final int? formatBitrate;
  final int? videoBitrate;
  final int? channels;
  final String? sampleRate;
  final List<String> audioStreams;
  final List<String> subtitleStreams;
}
