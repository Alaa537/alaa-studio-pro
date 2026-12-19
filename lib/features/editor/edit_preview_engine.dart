/// محرك المعاينة التقريبية فوق VideoPlayerController خاص بنا.
///
/// لماذا لا ProPlayer؟ لأنه لا يكشف المتحكم، والمعاينة تحتاج تحكمًا
/// كاملًا: قفز فوق المحذوف، سرعة/صوت كل مقطع، تجميد، وعناصر فوق الصورة.
/// الافتراضات الموثقة:
/// * العكس تقريبي: خطوات قفز للخلف كل 120ms (المشغل لا يعكس).
/// * التجميد: إيقاف مؤقت عند آخر إطار لمدة التجميد.
/// * الموسيقى الخارجية لا تُسمع في المعاينة (تظهر في التصدير فقط).
/// * الألوان/التحويل تقريبية بالودجت، والتصدير هو المرجع.
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'edit_project_doc.dart';

class EditPreviewEngine extends ChangeNotifier {
  VideoPlayerController? _controller;
  EditProject? _project;
  double _outputSec = 0;
  bool _playing = false;
  bool _ready = false;
  bool _failed = false;
  bool _seeking = false;
  Timer? _reverseTimer;
  Timer? _freezeTimer;
  int _activeClipIndex = -1;

  VideoPlayerController? get controller => _controller;
  bool get ready => _ready;
  bool get failed => _failed;
  bool get isPlaying => _playing;
  double get outputSec => _outputSec;
  int get activeClipIndex => _activeClipIndex;

  Future<void> init(String path, EditProject project) async {
    _project = project;
    final controller = VideoPlayerController.file(File(path));
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setLooping(false);
      controller.addListener(_onTick);
      _ready = true;
      await seekOutput(0);
    } catch (e) {
      debugPrint('[edit_preview] init: $e');
      _failed = true;
    }
    notifyListeners();
  }

  void updateProject(EditProject project) {
    _project = project;
    if (_outputSec > project.outputDurationSec) {
      _outputSec = project.outputDurationSec;
    }
    _applyClipSettings();
    notifyListeners();
  }

  EditClip? get _activeClip {
    final p = _project;
    if (p == null || p.clips.isEmpty) return null;
    return p.mapOutput(_outputSec).clip;
  }

  void _applyClipSettings() {
    final c = _controller;
    final clip = _activeClip;
    if (c == null || clip == null || !_ready) return;
    final volume = (_project?.audio.masterMuted ?? false) || clip.muted
        ? 0.0
        : (clip.volume * (_project?.audio.masterVolume ?? 1))
              .clamp(0.0, 1.0);
    unawaited(c.setVolume(volume.toDouble()));
    if (!clip.reversed) {
      unawaited(c.setPlaybackSpeed(clip.speed.clamp(0.25, 4).toDouble()));
    }
  }

  Future<void> seekOutput(double outputSec) async {
    final p = _project;
    final c = _controller;
    if (p == null || p.clips.isEmpty) return;
    _outputSec = outputSec.clamp(0, p.outputDurationSec).toDouble();
    final map = p.mapOutput(_outputSec);
    _activeClipIndex = map.clipIndex;
    _freezeTimer?.cancel();
    if (c != null && _ready) {
      _seeking = true;
      await c.seekTo(
        Duration(milliseconds: (map.sourceSec * 1000).round()),
      );
      _seeking = false;
    }
    _applyClipSettings();
    notifyListeners();
  }

  Future<void> play() async {
    final p = _project;
    if (p == null || p.clips.isEmpty) return;
    if (_outputSec >= p.outputDurationSec - 0.05) {
      await seekOutput(0);
    }
    _playing = true;
    _startPlayback();
    notifyListeners();
  }

  Future<void> pause() async {
    _playing = false;
    _reverseTimer?.cancel();
    _freezeTimer?.cancel();
    await _controller?.pause();
    notifyListeners();
  }

  Future<void> toggle() => _playing ? pause() : play();

  void _startPlayback() {
    final p = _project;
    final c = _controller;
    if (p == null || c == null || !_ready) return;
    final map = p.mapOutput(_outputSec);
    _activeClipIndex = map.clipIndex;
    _applyClipSettings();
    _reverseTimer?.cancel();
    _freezeTimer?.cancel();
    if (map.inFreeze) {
      unawaited(c.pause());
      final remaining =
          p.clipOffsets[map.clipIndex] +
          map.clip.outputDurationSec -
          _outputSec;
      _freezeTimer = Timer(
        Duration(milliseconds: (remaining * 1000).round()),
        _advancePastClip,
      );
      return;
    }
    if (map.clip.reversed) {
      unawaited(c.pause());
      _reverseTimer = Timer.periodic(
        const Duration(milliseconds: 120),
        (_) => _reverseStep(),
      );
      return;
    }
    unawaited(c.play());
  }

  Future<void> _reverseStep() async {
    final p = _project;
    if (p == null || !_playing) return;
    final map = p.mapOutput(_outputSec);
    final next = _outputSec + 0.12;
    final clipEnd =
        p.clipOffsets[map.clipIndex] + map.clip.outputDurationSec;
    if (next >= clipEnd) {
      _outputSec = clipEnd;
      _advancePastClip();
      return;
    }
    _outputSec = next;
    final nextMap = p.mapOutput(next);
    await _controller?.seekTo(
      Duration(milliseconds: (nextMap.sourceSec * 1000).round()),
    );
    notifyListeners();
  }

  void _advancePastClip() {
    final p = _project;
    if (p == null || !_playing) return;
    final map = p.mapOutput(_outputSec);
    if (map.clipIndex >= p.clips.length - 1) {
      _outputSec = p.outputDurationSec;
      unawaited(pause());
      notifyListeners();
      return;
    }
    final nextStart = p.clipOffsets[map.clipIndex + 1];
    _outputSec = nextStart;
    unawaited(seekOutput(nextStart).then((_) => _startPlayback()));
  }

  void _onTick() {
    final p = _project;
    final c = _controller;
    if (p == null || c == null || !_playing || _seeking) return;
    final map = p.mapOutput(_outputSec);
    if (map.clip.reversed || map.inFreeze) return;
    final sourceSec = c.value.position.inMilliseconds / 1000;
    final clip = map.clip;
    // نهاية المقطع: اقفز للمقطع التالي (تخطي المحذوف) أو توقف.
    if (sourceSec >= clip.sourceEndSec - 0.03) {
      _outputSec =
          p.clipOffsets[map.clipIndex] + clip.outputDurationSec;
      if (clip.freezeSec > 0) {
        _startPlayback();
      } else {
        _advancePastClip();
      }
      notifyListeners();
      return;
    }
    final progressed = (sourceSec - clip.sourceStartSec) / clip.speed;
    _outputSec = p.clipOffsets[map.clipIndex] + progressed;
    notifyListeners();
  }

  @override
  void dispose() {
    _reverseTimer?.cancel();
    _freezeTimer?.cancel();
    _controller?.removeListener(_onTick);
    unawaited(_controller?.dispose() ?? Future.value());
    super.dispose();
  }
}
