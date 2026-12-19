import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'ffmpeg_args.dart';
import 'video_service.dart';

/// Video Studio: pick a video, preview it, choose a tool,
/// adjust its controls and run — all offline through FFmpeg.
class VideoScreen extends StatefulWidget {
  const VideoScreen({
    super.key,
    this.focusTool,
    this.focusNonce = 0,
    this.incomingFile,
    this.incomingNonce = 0,
  });

  /// Tool id (from the catalog) to select, e.g. when coming from Home
  /// search or the AI assistant. Re-selects whenever [focusNonce] changes.
  final String? focusTool;
  final int focusNonce;

  /// Video path handed over from another screen; loads whenever
  /// [incomingNonce] changes.
  final String? incomingFile;
  final int incomingNonce;

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  String _toolId = 'vid_trim';

  // Main video + preview.
  PickedFile? _video;
  MediaInfo? _info;
  VideoPlayerController? _player;
  bool _playerReady = false;
  bool _loadingVideo = false;
  int _loadToken = 0;
  bool _wasPlayingBeforeScrub = false;

  // Merge.
  final List<PickedFile> _mergeFiles = [];

  // Audio tool.
  PickedFile? _audioFile;
  MediaInfo? _audioInfo;
  AudioMixMode _audioMode = AudioMixMode.mix;
  double _originalVolume = 0.7;
  double _newVolume = 1.0;
  bool _audioShortest = true;

  // Watermark.
  PickedFile? _watermarkImage;
  WatermarkCorner _watermarkCorner = WatermarkCorner.bottomRight;
  double _watermarkOpacity = 0.85;
  double _watermarkSize = 20;

  // Tool parameters.
  RangeValues _trimRange = const RangeValues(0, 0);
  final _trimStartCtrl = TextEditingController(text: '0');
  final _trimEndCtrl = TextEditingController(text: '0');
  double _speed = 1.0;
  int _compressHeight = 720;
  int _compressCrf = 26;
  RotateMode _rotateMode = RotateMode.cw90;
  double _frameTime = 0;
  double _gifStart = 0;
  double _gifDuration = 3;
  int _gifFps = 12;
  int _gifWidth = 480;
  AspectPreset _aspectPreset = AspectPreset.vertical9x16;
  AspectMode _aspectMode = AspectMode.padBlur;
  double _fadeSec = 1.0;
  double _volumeFactor = 1.5;

  // v2 tools state.
  double _cropLeft = 0;
  double _cropRight = 0;
  double _cropTop = 0;
  double _cropBottom = 0;
  int _fps = 30;
  double _enhBrightness = 0;
  double _enhContrast = 1;
  double _enhSaturation = 1.15;
  bool _enhSharpen = false;
  bool _enhDenoise = false;
  int _loopTimes = 3;
  PickedFile? _audioToolFile;
  MediaInfo? _audioToolInfo;
  final List<PickedFile> _audioMergeFiles = [];
  final _audTrimStartCtrl = TextEditingController(text: '0');
  final _audTrimEndCtrl = TextEditingController(text: '0');
  AudioFormat _audioFormat = AudioFormat.mp3;
  int _audioBitrate = 192;

  // v3 tools state.
  int _sheetCols = 3;
  int _sheetRows = 3;
  CinemaFilter _cinemaFilter = CinemaFilter.bw;
  VideoContainer _videoFormat = VideoContainer.mp4;
  int _denoiseStrength = 14;
  int _silenceThreshold = -42;

  // Running operation.
  bool _running = false;
  double? _progress;
  int? _sessionId;

  final _scrollCtrl = ScrollController();
  final _panelKey = GlobalKey();

  List<Color> get _colors => studioGradient(StudioTab.video);
  double get _duration => _info?.durationSec ?? 0;
  bool get _hasVideo => _video != null;
  bool get _hasAudio => _info?.hasAudio ?? true;

  @override
  void initState() {
    super.initState();
    final focus = widget.focusTool;
    if (focus != null && toolById(focus)?.tab == StudioTab.video) {
      _toolId = focus;
    }
    final incoming = widget.incomingFile;
    if (incoming != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadVideo(incoming);
      });
    }
  }

  @override
  void didUpdateWidget(VideoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNonce != oldWidget.focusNonce &&
        widget.focusTool != null &&
        toolById(widget.focusTool!)?.tab == StudioTab.video) {
      _selectTool(widget.focusTool!, scroll: true);
    }
    if (widget.incomingNonce != oldWidget.incomingNonce &&
        widget.incomingFile != null) {
      _loadVideo(widget.incomingFile!);
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    _trimStartCtrl.dispose();
    _trimEndCtrl.dispose();
    _audTrimStartCtrl.dispose();
    _audTrimEndCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ video load

  Future<void> _pickMainVideo() async {
    await _player?.pause();
    try {
      final picked = await pickOne(type: FileType.video, title: 'اختر فيديو');
      if (picked == null || !mounted) return;
      await _loadVideo(picked.path, name: picked.name, size: picked.sizeBytes);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الفيديو');
    }
  }

  Future<void> _loadVideo(String path, {String? name, int? size}) async {
    final token = ++_loadToken;
    setState(() => _loadingVideo = true);
    try {
      final info = await VideoService.probe(path);
      if (!mounted || token != _loadToken) return;

      final old = _player;
      final controller = VideoPlayerController.file(File(path));
      var ready = false;
      try {
        await controller.initialize();
        ready = true;
      } catch (_) {
        // Preview may fail for exotic codecs; FFmpeg tools still work.
        ready = false;
      }
      if (!mounted || token != _loadToken) {
        await controller.dispose();
        return;
      }
      await old?.dispose();

      final dur = info.durationSec;
      setState(() {
        _video = PickedFile(
          path,
          name ?? path.split('/').last,
          size ?? info.sizeBytes,
        );
        _info = info;
        _player = controller;
        _playerReady = ready;
        _loadingVideo = false;
        _trimRange = RangeValues(0, dur);
        _trimStartCtrl.text = '0';
        _trimEndCtrl.text = dur.toStringAsFixed(1);
        _frameTime = 0;
        _gifStart = 0;
        _gifDuration = math.min(3, math.max(1, dur));
      });
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() => _loadingVideo = false);
      showError(context, e, 'فتح الفيديو');
    }
  }

  void _selectTool(String id, {bool scroll = false}) {
    if (_running) {
      showSnack(context, 'استنى العملية الحالية تخلص أو ألغيها الأول');
      return;
    }
    setState(() => _toolId = id);
    if (scroll) _scrollToPanel();
  }

  void _scrollToPanel() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _panelKey.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          alignment: 0.04,
        );
      }
    });
  }

  // --------------------------------------------------------------- running

  Future<void> _execute({
    required String prefix,
    required String kind,
    required String ext,
    required List<String> args,
    required String action,
    double? expectedDurationSec,
  }) async {
    if (_running) return;
    await _player?.pause();
    AppState.instance.markToolUsed(_toolId);
    setState(() {
      _running = true;
      _progress = expectedDurationSec == null ? null : 0;
      _sessionId = null;
    });

    OutputRecord? record;
    var cancelled = false;
    Object? error;
    try {
      final file = await VideoService.run(
        args: args,
        kind: kind,
        prefix: prefix,
        ext: ext,
        expectedDurationSec: expectedDurationSec,
        onSession: (id) => _sessionId = id,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      // run() already registered the output; fetch its record for the sheet.
      record = AppState.instance.outputs.value
          .where((r) => r.path == file.path)
          .firstOrNull;
      record ??= OutputRecord(
        path: file.path,
        name: file.uri.pathSegments.last,
        kind: kind,
        sizeBytes: await file.length(),
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
    } on VideoCancelledException {
      cancelled = true;
    } catch (e) {
      error = e;
    }

    if (!mounted) return;
    setState(() {
      _running = false;
      _progress = null;
      _sessionId = null;
    });
    if (record != null) {
      await showResultSheet(context, record);
    } else if (cancelled) {
      showSnack(context, 'تم إلغاء العملية ⏹️');
    } else if (error != null) {
      showError(context, error, action);
    }
  }

  Future<void> _cancelRunning() async {
    try {
      await VideoService.cancel(_sessionId);
    } catch (e) {
      if (mounted) showError(context, e, 'إلغاء العملية');
    }
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tools = toolsOf(StudioTab.video);
    final selected = toolById(_toolId) ?? tools.first;
    final step = (_hasVideo || _mergeFiles.isNotEmpty) ? 1 : 0;

    return LuxuryBackground(
      accent: _colors,
      child: ListView(
        controller: _scrollCtrl,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
        children: [
          Row(
            children: [
              GradientIcon(
                icon: Icons.movie_rounded,
                colors: _colors,
                size: 56,
                iconSize: 29,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'استوديو الفيديو',
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(
                      'قص، ادمج، ركّب صوت وحوّل مقاسات — كله على جهازك',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          StepHeader(step: step),
          const SizedBox(height: 20),
          if (_loadingVideo)
            const GlassCard(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_hasVideo)
            _previewCard(theme)
          else
            EmptyState(
              icon: Icons.video_library_rounded,
              title: 'اختر فيديو وابدأ 🎬',
              subtitle:
                  'هنعرضه هنا وتقدر تعدّل عليه بأي أداة تحت. '
                  'ولدمج كذا فيديو اختر أداة الدمج على طول.',
              actionLabel: 'اختيار فيديو',
              colors: _colors,
              onAction: _pickMainVideo,
            ),
          const SizedBox(height: 26),
          const SectionTitle(
            title: 'أدوات الفيديو',
            subtitle: 'اضغط على أداة، واضغط مطوّلًا لشرحها',
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 174,
            ),
            itemBuilder: (context, i) {
              final tool = tools[i];
              return FadeSlideIn(
                index: i,
                child: ToolTile(
                  tool: tool,
                  selected: tool.id == _toolId,
                  showFavorite: true,
                  onTap: () {
                    _selectTool(tool.id);
                    _scrollToPanel();
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 22),
          GlassCard(
            key: _panelKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(title: selected.title, subtitle: selected.help),
                const SizedBox(height: 16),
                PanelSwitcher(
                  panelKey: selected.id,
                  child: _toolPanel(selected.id, theme),
                ),
                if (_running) ...[
                  const SizedBox(height: 18),
                  LuxuryProgress(value: _progress, colors: _colors),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _progress == null
                              ? 'جاري المعالجة… خليك معايا'
                              : 'جاري المعالجة… ${(_progress! * 100).round()}%',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _cancelRunning,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('إلغاء'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- preview

  Widget _previewCard(ThemeData theme) {
    final info = _info;
    final player = _player;
    final ratio = (_playerReady && player != null)
        ? player.value.aspectRatio
        : (info != null && info.width > 0 && info.height > 0)
        ? info.width / info.height
        : 16 / 9;

    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: ratio.clamp(0.4, 2.4),
              child: ColoredBox(
                color: Colors.black,
                child: (_playerReady && player != null)
                    ? VideoPlayer(player)
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.movie_rounded,
                              color: AppColors.muted,
                              size: 44,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'المعاينة غير متاحة للصيغة دي،\nبس الأدوات هتشتغل عادي',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
          if (_playerReady && player != null)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: player,
              builder: (context, value, _) {
                final totalMs = value.duration.inMilliseconds;
                final posMs = value.position.inMilliseconds.clamp(
                  0,
                  math.max(totalMs, 0),
                );
                return Row(
                  children: [
                    IconButton(
                      tooltip: value.isPlaying ? 'إيقاف' : 'تشغيل',
                      onPressed: () =>
                          value.isPlaying ? player.pause() : player.play(),
                      icon: Icon(
                        value.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        size: 38,
                        color: _colors.last,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: totalMs > 0 ? posMs / totalMs : 0,
                        onChangeStart: (_) {
                          _wasPlayingBeforeScrub = value.isPlaying;
                          player.pause();
                        },
                        onChanged: totalMs > 0
                            ? (v) => player.seekTo(
                                Duration(milliseconds: (v * totalMs).round()),
                              )
                            : null,
                        onChangeEnd: (_) {
                          if (_wasPlayingBeforeScrub) player.play();
                        },
                      ),
                    ),
                    Text(
                      '${formatDuration(value.position)} / '
                      '${formatDuration(value.duration)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _infoChip(
                Icons.schedule_rounded,
                formatDuration(info?.duration ?? Duration.zero),
              ),
              _infoChip(
                Icons.aspect_ratio_rounded,
                info?.resolutionLabel ?? '—',
              ),
              _infoChip(
                Icons.sd_storage_rounded,
                formatBytes(_video?.sizeBytes ?? 0),
              ),
              _infoChip(
                (info?.hasAudio ?? false)
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                (info?.hasAudio ?? false) ? 'فيه صوت' : 'بدون صوت',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  _video?.name ?? '',
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton.icon(
                onPressed: _running ? null : _pickMainVideo,
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('تغيير الفيديو'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: _colors.last),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- panel pieces

  Widget _toolPanel(String id, ThemeData theme) {
    return switch (id) {
      'vid_trim' => _trimPanel(theme),
      'vid_merge' => _mergePanel(theme),
      'vid_audio' => _audioPanel(theme),
      'vid_extract_audio' => _simplePanel(
        theme,
        hint: _hasAudio
            ? 'هنطلّع الصوت من الفيديو كملف MP3 بجودة 192kbps.'
            : 'الفيديو ده بدون صوت أصلًا، فمفيش حاجة نستخرجها.',
        label: 'استخراج الصوت MP3',
        icon: Icons.audiotrack_rounded,
        enabled: _hasVideo && _hasAudio,
        onRun: () => _execute(
          prefix: 'audio_extract',
          kind: 'audio',
          ext: 'mp3',
          action: 'استخراج الصوت',
          expectedDurationSec: _duration,
          args: FfmpegArgs.extractAudioMp3(
            input: _video!.path,
            output: kOutputPlaceholder,
          ),
        ),
      ),
      'vid_mute' => _simplePanel(
        theme,
        hint: _hasAudio
            ? 'هنحذف الصوت نهائيًا من غير ما نمس جودة الصورة.'
            : 'الفيديو ده صامت أصلًا.',
        label: 'كتم الصوت',
        icon: Icons.volume_off_rounded,
        enabled: _hasVideo && _hasAudio,
        onRun: () => _execute(
          prefix: 'video_mute',
          kind: 'video',
          ext: 'mp4',
          action: 'كتم الصوت',
          expectedDurationSec: _duration,
          args: FfmpegArgs.mute(
            input: _video!.path,
            output: kOutputPlaceholder,
          ),
        ),
      ),
      'vid_speed' => _speedPanel(theme),
      'vid_compress' => _compressPanel(theme),
      'vid_rotate' => _rotatePanel(theme),
      'vid_frame' => _framePanel(theme),
      'vid_gif' => _gifPanel(theme),
      'vid_aspect' => _aspectPanel(theme),
      'vid_fade' => _fadePanel(theme),
      'vid_volume' => _volumePanel(theme),
      'vid_reverse' => _simplePanel(
        theme,
        hint:
            'هنشغّل الأحداث بالمقلوب. الفيديوهات الطويلة ممكن '
            'تاخد وقت وذاكرة أكتر، فجرّب على مقاطع قصيرة الأول.',
        label: 'عكس الفيديو',
        icon: Icons.replay_rounded,
        enabled: _hasVideo,
        onRun: () => _execute(
          prefix: 'video_reverse',
          kind: 'video',
          ext: 'mp4',
          action: 'عكس الفيديو',
          expectedDurationSec: _duration,
          args: FfmpegArgs.reverse(
            input: _video!.path,
            output: kOutputPlaceholder,
            hasAudio: _hasAudio,
          ),
        ),
      ),
      'vid_watermark' => _watermarkPanel(theme),
      'vid_crop' => _cropPanel(theme),
      'vid_fps' => _fpsPanel(theme),
      'vid_enhance' => _enhancePanel(theme),
      'vid_loop' => _loopPanel(theme),
      'aud_trim' => _audTrimPanel(theme),
      'aud_merge' => _audMergePanel(theme),
      'aud_convert' => _audConvertPanel(theme),
      'vid_boomerang' => _simplePanel(
        theme,
        hint:
            'هنشغّل المقطع لقدام وبعدين بالمقلوب في حلقة واحدة ناعمة. '
            'أحلى نتيجة مع مقاطع قصيرة من 2 لـ 6 ثواني.',
        label: 'إنشاء بوميرانج',
        icon: Icons.autorenew_rounded,
        enabled: _hasVideo,
        onRun: () => _execute(
          prefix: 'video_boomerang',
          kind: 'video',
          ext: 'mp4',
          action: 'إنشاء البوميرانج',
          expectedDurationSec: _duration * 2,
          args: FfmpegArgs.boomerang(
            input: _video!.path,
            output: kOutputPlaceholder,
            hasAudio: _hasAudio,
          ),
        ),
      ),
      'vid_loudnorm' => _simplePanel(
        theme,
        hint: _hasAudio
            ? 'هنظبط مستوى الصوت كله على معيار البث الاحترافي (-16 LUFS) '
                  'زي يوتيوب وسبوتيفاي، من غير ما نمس جودة الصورة.'
            : 'الفيديو ده بدون صوت أصلًا.',
        label: 'تطبيع مستوى الصوت',
        icon: Icons.graphic_eq_rounded,
        enabled: _hasVideo && _hasAudio,
        onRun: () => _execute(
          prefix: 'video_loudnorm',
          kind: 'video',
          ext: 'mp4',
          action: 'تطبيع الصوت',
          expectedDurationSec: _duration,
          args: FfmpegArgs.loudnorm(
            input: _video!.path,
            output: kOutputPlaceholder,
          ),
        ),
      ),
      'vid_contact_sheet' => _contactSheetPanel(theme),
      'vid_waveform' => _simplePanel(
        theme,
        hint: _hasAudio
            ? 'هنرسم شكل الموجة الصوتية لصوت الفيديو كصورة ملونة أنيقة، '
                  'تنفع غلاف أو مشاركة.'
            : 'الفيديو ده بدون صوت، فمفيش موجة نرسمها.',
        label: 'رسم الموجة الصوتية',
        icon: Icons.multiline_chart_rounded,
        enabled: _hasVideo && _hasAudio,
        onRun: () => _execute(
          prefix: 'waveform',
          kind: 'image',
          ext: 'png',
          action: 'رسم الموجة الصوتية',
          args: FfmpegArgs.waveformImage(
            input: _video!.path,
            output: kOutputPlaceholder,
          ),
        ),
      ),
      'vid_cinema' => _cinemaPanel(theme),
      'vid_convert' => _convertVideoPanel(theme),
      'aud_denoise' => _audDenoisePanel(theme),
      'aud_silence' => _audSilencePanel(theme),
      _ => const Text('أداة غير معروفة'),
    };
  }

  Widget _needVideo(ThemeData theme) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      'اختر فيديو من فوق الأول 👆 وبعدين كمّل هنا.',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: AppColors.gold,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _runButton(String label, IconData icon, VoidCallback? onPressed) {
    return PrimaryButton(
      label: label,
      icon: icon,
      colors: _colors,
      busy: _running,
      onPressed: _running ? null : onPressed,
    );
  }

  Widget _labeledSlider({
    required ThemeData theme,
    required String label,
    required String valueText,
    required Widget slider,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
            Text(
              valueText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: _colors.last,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        slider,
      ],
    );
  }

  Widget _simplePanel(
    ThemeData theme, {
    required String hint,
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onRun,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Text(hint, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        _runButton(label, icon, enabled ? onRun : null),
      ],
    );
  }

  // ------------------------------------------------------------------ trim

  Widget _trimPanel(ThemeData theme) {
    final dur = _duration;
    final range = RangeValues(
      _trimRange.start.clamp(0, math.max(dur, 0)),
      _trimRange.end.clamp(0, math.max(dur, 0)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Text(
          'حرّك المؤشرين أو اكتب الثواني بدقة. المقطع الناتج: '
          '${formatDuration(Duration(milliseconds: ((range.end - range.start) * 1000).round()))}',
          style: theme.textTheme.bodyMedium,
        ),
        RangeSlider(
          values: range,
          min: 0,
          max: dur > 0 ? dur : 1,
          labels: RangeLabels(
            formatDuration(
              Duration(milliseconds: (range.start * 1000).round()),
            ),
            formatDuration(Duration(milliseconds: (range.end * 1000).round())),
          ),
          onChanged: (_hasVideo && dur > 0)
              ? (v) {
                  if (v.end - v.start < 0.2) return;
                  setState(() {
                    _trimRange = v;
                    _trimStartCtrl.text = v.start.toStringAsFixed(1);
                    _trimEndCtrl.text = v.end.toStringAsFixed(1);
                  });
                }
              : null,
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _trimStartCtrl,
                enabled: _hasVideo,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'البداية (ثانية)',
                  prefixIcon: Icon(Icons.play_arrow_rounded),
                ),
                onSubmitted: (s) => _applyTrimText(start: s),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _trimEndCtrl,
                enabled: _hasVideo,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'النهاية (ثانية)',
                  prefixIcon: Icon(Icons.stop_rounded),
                ),
                onSubmitted: (s) => _applyTrimText(end: s),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: (_playerReady && _player != null && !_running)
                    ? () async {
                        await _player!.seekTo(
                          Duration(milliseconds: (range.start * 1000).round()),
                        );
                        await _player!.play();
                      }
                    : null,
                icon: const Icon(Icons.preview_rounded),
                label: const Text('معاينة الجزء'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _runButton(
                'قص الفيديو',
                Icons.content_cut_rounded,
                (_hasVideo && range.end - range.start >= 0.2)
                    ? () => _execute(
                        prefix: 'video_trim',
                        kind: 'video',
                        ext: 'mp4',
                        action: 'قص الفيديو',
                        expectedDurationSec: range.end - range.start,
                        args: FfmpegArgs.trim(
                          input: _video!.path,
                          output: kOutputPlaceholder,
                          startSec: range.start,
                          endSec: range.end,
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _applyTrimText({String? start, String? end}) {
    final dur = _duration;
    var s = _trimRange.start;
    var e = _trimRange.end;
    if (start != null) s = double.tryParse(start) ?? s;
    if (end != null) e = double.tryParse(end) ?? e;
    s = s.clamp(0, math.max(dur - 0.2, 0)).toDouble();
    e = e.clamp(s + 0.2, math.max(dur, s + 0.2)).toDouble();
    setState(() {
      _trimRange = RangeValues(s, e);
      _trimStartCtrl.text = s.toStringAsFixed(1);
      _trimEndCtrl.text = e.toStringAsFixed(1);
    });
  }

  // ----------------------------------------------------------------- merge

  Widget _mergePanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'أضف فيديوهين أو أكتر، رتّبهم بالأسهم، وهنوحّد مقاسهم وجودتهم '
          'وندمجهم في فيديو واحد.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _running ? null : _addMergeVideos,
          icon: const Icon(Icons.add_rounded),
          label: Text(
            _mergeFiles.isEmpty ? 'اختيار فيديوهات' : 'إضافة فيديوهات تانية',
          ),
        ),
        if (_mergeFiles.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (var i = 0; i < _mergeFiles.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.stroke),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: _colors.first.withValues(alpha: 0.25),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _mergeFiles[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          formatBytes(_mergeFiles[i].sizeBytes),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحريك لأعلى',
                    visualDensity: VisualDensity.compact,
                    onPressed: (i == 0 || _running)
                        ? null
                        : () => setState(() {
                            final f = _mergeFiles.removeAt(i);
                            _mergeFiles.insert(i - 1, f);
                          }),
                    icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'تحريك لأسفل',
                    visualDensity: VisualDensity.compact,
                    onPressed: (i == _mergeFiles.length - 1 || _running)
                        ? null
                        : () => setState(() {
                            final f = _mergeFiles.removeAt(i);
                            _mergeFiles.insert(i + 1, f);
                          }),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    visualDensity: VisualDensity.compact,
                    onPressed: _running
                        ? null
                        : () => setState(() => _mergeFiles.removeAt(i)),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: Color(0xFFFF6B6B),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
        _runButton(
          'دمج ${_mergeFiles.length} فيديو',
          Icons.video_library_rounded,
          _mergeFiles.length >= 2 ? _runMerge : null,
        ),
        if (_mergeFiles.length < 2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'محتاج فيديوهين على الأقل للدمج.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Future<void> _addMergeVideos() async {
    await _player?.pause();
    try {
      final picked = await pickMany(
        type: FileType.video,
        title: 'اختر فيديوهات للدمج',
      );
      if (picked.isEmpty || !mounted) return;
      setState(() {
        for (final f in picked) {
          if (!_mergeFiles.any((e) => e.path == f.path)) _mergeFiles.add(f);
        }
      });
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الفيديوهات');
    }
  }

  Future<void> _runMerge() async {
    final files = List<PickedFile>.of(_mergeFiles);
    try {
      final infos = <MediaInfo>[];
      for (final f in files) {
        infos.add(await VideoService.probe(f.path));
      }
      if (!mounted) return;
      final total = infos.fold<double>(0, (a, b) => a + b.durationSec);
      final first = infos.first;
      final portrait = first.height > first.width && first.width > 0;
      await _execute(
        prefix: 'video_merge',
        kind: 'video',
        ext: 'mp4',
        action: 'دمج الفيديوهات',
        expectedDurationSec: total > 0 ? total : null,
        args: FfmpegArgs.merge(
          inputs: [for (final f in files) f.path],
          output: kOutputPlaceholder,
          width: portrait ? 720 : 1280,
          height: portrait ? 1280 : 720,
          hasAudio: [for (final i in infos) i.hasAudio],
          durationsSec: [for (final i in infos) i.durationSec],
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e, 'دمج الفيديوهات');
    }
  }

  // ----------------------------------------------------------------- audio

  Widget _audioPanel(ThemeData theme) {
    final mixBlocked =
        _audioMode == AudioMixMode.mix && _hasVideo && !_hasAudio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        OutlinedButton.icon(
          onPressed: _running ? null : _pickAudio,
          icon: const Icon(Icons.library_music_rounded),
          label: Text(
            _audioFile == null
                ? 'اختيار ملف صوت (MP3 / WAV…)'
                : 'تغيير ملف الصوت',
          ),
        ),
        if (_audioFile != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.music_note_rounded, color: _colors.last),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_audioFile!.name} • ${formatBytes(_audioFile!.sizeBytes)}'
                  '${_audioInfo != null ? ' • ${formatDuration(_audioInfo!.duration)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Text('طريقة التركيب', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('دمج مع الصوت الأصلي'),
              selected: _audioMode == AudioMixMode.mix,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _audioMode = AudioMixMode.mix),
            ),
            ChoiceChip(
              label: const Text('استبدال الصوت الأصلي'),
              selected: _audioMode == AudioMixMode.replace,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _audioMode = AudioMixMode.replace),
            ),
          ],
        ),
        if (mixBlocked)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'الفيديو ده بدون صوت أصلًا، فاختار «استبدال» عشان نركّب الصوت الجديد.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.gold,
              ),
            ),
          ),
        const SizedBox(height: 8),
        if (_audioMode == AudioMixMode.mix)
          _labeledSlider(
            theme: theme,
            label: 'مستوى الصوت الأصلي',
            valueText: '${(_originalVolume * 100).round()}%',
            slider: Slider(
              value: _originalVolume,
              min: 0,
              max: 1.5,
              divisions: 30,
              onChanged: _running
                  ? null
                  : (v) => setState(() => _originalVolume = v),
            ),
          ),
        _labeledSlider(
          theme: theme,
          label: 'مستوى الصوت الجديد',
          valueText: '${(_newVolume * 100).round()}%',
          slider: Slider(
            value: _newVolume,
            min: 0,
            max: 1.5,
            divisions: 30,
            onChanged: _running ? null : (v) => setState(() => _newVolume = v),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إيقاف عند نهاية الأقصر'),
          subtitle: const Text('الفيديو والصوت يخلصوا مع بعض'),
          value: _audioShortest,
          onChanged: _running
              ? null
              : (v) => setState(() => _audioShortest = v),
        ),
        const SizedBox(height: 8),
        _runButton(
          _audioMode == AudioMixMode.mix ? 'دمج الصوت' : 'استبدال الصوت',
          Icons.library_music_rounded,
          (_hasVideo && _audioFile != null && !mixBlocked)
              ? () {
                  final audioDur = _audioInfo?.durationSec ?? 0;
                  final expected = _audioShortest && audioDur > 0
                      ? math.min(_duration, audioDur)
                      : _duration;
                  _execute(
                    prefix: 'video_audio',
                    kind: 'video',
                    ext: 'mp4',
                    action: 'تركيب الصوت',
                    expectedDurationSec: expected > 0 ? expected : null,
                    args: FfmpegArgs.audioMix(
                      videoInput: _video!.path,
                      audioInput: _audioFile!.path,
                      output: kOutputPlaceholder,
                      mode: _audioMode,
                      originalVolume: _originalVolume,
                      newVolume: _newVolume,
                      shortest: _audioShortest,
                    ),
                  );
                }
              : null,
        ),
      ],
    );
  }

  Future<void> _pickAudio() async {
    await _player?.pause();
    try {
      final picked = await pickOne(
        extensions: const ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
        title: 'اختر ملف صوت',
      );
      if (picked == null || !mounted) return;
      MediaInfo? info;
      try {
        info = await VideoService.probe(picked.path);
      } catch (_) {
        info = null; // Duration is only used for progress; not critical.
      }
      if (!mounted) return;
      setState(() {
        _audioFile = picked;
        _audioInfo = info;
      });
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار ملف الصوت');
    }
  }

  // ----------------------------------------------------- speed / compress

  Widget _speedPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        _labeledSlider(
          theme: theme,
          label: 'السرعة',
          valueText: '${_speed.toStringAsFixed(2)}x',
          slider: Slider(
            value: _speed,
            min: 0.5,
            max: 2,
            divisions: 30,
            label: '${_speed.toStringAsFixed(2)}x',
            onChanged: _running ? null : (v) => setState(() => _speed = v),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final preset in [0.5, 0.75, 1.0, 1.5, 2.0])
              ChoiceChip(
                label: Text('${preset}x'),
                selected: (_speed - preset).abs() < 0.001,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _speed = preset),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _runButton(
          'تطبيق السرعة',
          Icons.speed_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_speed',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تغيير السرعة',
                  expectedDurationSec: _duration > 0
                      ? _duration / _speed
                      : null,
                  args: FfmpegArgs.speed(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    factor: _speed,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _compressPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Text('جودة الإخراج', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('720p — متوازنة'),
              selected: _compressHeight == 720,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _compressHeight = 720),
            ),
            ChoiceChip(
              label: const Text('480p — أصغر حجم'),
              selected: _compressHeight == 480,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _compressHeight = 480),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _labeledSlider(
          theme: theme,
          label: 'قوة الضغط',
          valueText: _compressCrf <= 22
              ? 'جودة عالية'
              : _compressCrf <= 27
              ? 'متوازنة'
              : 'حجم صغير',
          slider: Slider(
            value: _compressCrf.toDouble(),
            min: 20,
            max: 32,
            divisions: 12,
            onChanged: _running
                ? null
                : (v) => setState(() => _compressCrf = v.round()),
          ),
        ),
        Text(
          'كل ما تزود قوة الضغط الحجم يصغر والجودة تقل شوية. '
          'الحجم الحالي: ${formatBytes(_video?.sizeBytes ?? 0)}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'ضغط الفيديو',
          Icons.compress_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_compress',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'ضغط الفيديو',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.compress(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    targetHeight: _compressHeight,
                    crf: _compressCrf,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  // --------------------------------------------------------------- rotate

  Widget _rotatePanel(ThemeData theme) {
    const options = <(RotateMode, String, IconData)>[
      (RotateMode.cw90, 'تدوير يمين 90°', Icons.rotate_right_rounded),
      (RotateMode.ccw90, 'تدوير شمال 90°', Icons.rotate_left_rounded),
      (RotateMode.rotate180, 'قلب 180°', Icons.flip_camera_android_rounded),
      (RotateMode.flipHorizontal, 'مرآة أفقية', Icons.flip_rounded),
      (RotateMode.flipVertical, 'مرآة رأسية', Icons.swap_vert_rounded),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (mode, label, icon) in options)
              ChoiceChip(
                avatar: Icon(icon, size: 18),
                label: Text(label),
                selected: _rotateMode == mode,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _rotateMode = mode),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _runButton(
          'تطبيق التدوير',
          Icons.screen_rotation_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_rotate',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تدوير الفيديو',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.rotateFlip(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    mode: _rotateMode,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  // ---------------------------------------------------------- frame / gif

  Widget _framePanel(ThemeData theme) {
    final dur = _duration;
    final t = _frameTime.clamp(0, math.max(dur, 0)).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        _labeledSlider(
          theme: theme,
          label: 'لحظة الالتقاط',
          valueText: formatDuration(Duration(milliseconds: (t * 1000).round())),
          slider: Slider(
            value: dur > 0 ? t : 0,
            min: 0,
            max: dur > 0 ? dur : 1,
            onChanged: (_hasVideo && dur > 0 && !_running)
                ? (v) => setState(() => _frameTime = v)
                : null,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: (_playerReady && _player != null && !_running)
                    ? () => _player!.seekTo(
                        Duration(milliseconds: (t * 1000).round()),
                      )
                    : null,
                icon: const Icon(Icons.preview_rounded),
                label: const Text('الذهاب للحظة'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _runButton(
                'التقاط الصورة',
                Icons.photo_camera_rounded,
                _hasVideo
                    ? () => _execute(
                        prefix: 'video_frame',
                        kind: 'image',
                        ext: 'jpg',
                        action: 'التقاط صورة من الفيديو',
                        args: FfmpegArgs.extractFrame(
                          input: _video!.path,
                          output: kOutputPlaceholder,
                          atSec: t,
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _gifPanel(ThemeData theme) {
    final dur = _duration;
    final start = _gifStart.clamp(0, math.max(dur, 0)).toDouble();
    final gifDur = _gifDuration.clamp(1, 10).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        _labeledSlider(
          theme: theme,
          label: 'بداية المقطع',
          valueText: formatDuration(
            Duration(milliseconds: (start * 1000).round()),
          ),
          slider: Slider(
            value: dur > 0 ? start : 0,
            min: 0,
            max: dur > 0 ? dur : 1,
            onChanged: (_hasVideo && dur > 0 && !_running)
                ? (v) => setState(() => _gifStart = v)
                : null,
          ),
        ),
        _labeledSlider(
          theme: theme,
          label: 'مدة الـ GIF',
          valueText: '${gifDur.toStringAsFixed(0)} ثواني',
          slider: Slider(
            value: gifDur,
            min: 1,
            max: 10,
            divisions: 9,
            onChanged: _running
                ? null
                : (v) => setState(() => _gifDuration = v),
          ),
        ),
        Text('السلاسة والعرض', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final fps in [10, 12, 15])
              ChoiceChip(
                label: Text('$fps إطار/ث'),
                selected: _gifFps == fps,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _gifFps = fps),
              ),
            for (final w in [360, 480, 640])
              ChoiceChip(
                label: Text('عرض $w'),
                selected: _gifWidth == w,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _gifWidth = w),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _runButton(
          'إنشاء GIF',
          Icons.gif_box_rounded,
          _hasVideo
              ? () {
                  final effective = dur > 0
                      ? math.min(gifDur, dur - start)
                      : gifDur;
                  if (effective < 0.3) {
                    showSnack(
                      context,
                      'بداية المقطع قريبة من نهاية الفيديو، حرّكها شوية',
                    );
                    return;
                  }
                  _execute(
                    prefix: 'video_gif',
                    kind: 'video',
                    ext: 'gif',
                    action: 'إنشاء GIF',
                    expectedDurationSec: effective,
                    args: FfmpegArgs.gif(
                      input: _video!.path,
                      output: kOutputPlaceholder,
                      startSec: start,
                      durationSec: effective,
                      fps: _gifFps,
                      width: _gifWidth,
                    ),
                  );
                }
              : null,
        ),
      ],
    );
  }

  // ------------------------------------------------- aspect / fade / vol

  Widget _aspectPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Text('المقاس', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in AspectPreset.values)
              ChoiceChip(
                label: Text(preset.label),
                selected: _aspectPreset == preset,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _aspectPreset = preset),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text('طريقة التعبئة', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('تعبئة ضبابية (بدون قص)'),
              selected: _aspectMode == AspectMode.padBlur,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _aspectMode = AspectMode.padBlur),
            ),
            ChoiceChip(
              label: const Text('قص وملء الشاشة'),
              selected: _aspectMode == AspectMode.crop,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _aspectMode = AspectMode.crop),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _runButton(
          'تطبيق المقاس',
          Icons.aspect_ratio_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_aspect',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تغيير مقاس الفيديو',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.aspectPreset(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    preset: _aspectPreset,
                    mode: _aspectMode,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _fadePanel(ThemeData theme) {
    final dur = _duration;
    final fadeMax = dur > 1.2 ? math.min(3.0, dur / 2 - 0.1) : 3.0;
    final fade = _fadeSec.clamp(0.5, fadeMax).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        _labeledSlider(
          theme: theme,
          label: 'مدة التلاشي في البداية والنهاية',
          valueText: '${fade.toStringAsFixed(1)} ثانية',
          slider: Slider(
            value: fade,
            min: 0.5,
            max: fadeMax,
            divisions: 10,
            onChanged: _running ? null : (v) => setState(() => _fadeSec = v),
          ),
        ),
        Text(
          'الصورة والصوت هيظهروا ويختفوا تدريجيًا بشكل ناعم.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'تطبيق التلاشي',
          Icons.gradient_rounded,
          (_hasVideo && dur > 1.2)
              ? () => _execute(
                  prefix: 'video_fade',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'إضافة التلاشي',
                  expectedDurationSec: dur,
                  args: FfmpegArgs.fade(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    durationSec: dur,
                    fadeSec: fade,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
        if (_hasVideo && dur <= 1.2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'الفيديو قصير جدًا على التلاشي.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _volumePanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        if (_hasVideo && !_hasAudio)
          Text(
            'الفيديو ده بدون صوت، فمفيش مستوى نرفعه.',
            style: theme.textTheme.bodyMedium,
          ),
        _labeledSlider(
          theme: theme,
          label: 'معامل رفع الصوت',
          valueText: '${_volumeFactor.toStringAsFixed(1)}x',
          slider: Slider(
            value: _volumeFactor,
            min: 1,
            max: 3,
            divisions: 20,
            label: '${_volumeFactor.toStringAsFixed(1)}x',
            onChanged: _running
                ? null
                : (v) => setState(() => _volumeFactor = v),
          ),
        ),
        Text(
          'فيه حماية تلقائية من التشويش لو الصوت علي زيادة.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'رفع مستوى الصوت',
          Icons.volume_up_rounded,
          (_hasVideo && _hasAudio)
              ? () => _execute(
                  prefix: 'video_volume',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'رفع مستوى الصوت',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.volumeBoost(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    factor: _volumeFactor,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  // ------------------------------------------------------------- watermark

  // ------------------------------------------------------------ v2 panels
  Widget _cropPanel(ThemeData theme) {
    Widget side(String label, double value, ValueChanged<double> onChanged) =>
        _labeledSlider(
          theme: theme,
          label: label,
          valueText: '${value.round()}%',
          slider: Slider(
            value: value,
            min: 0,
            max: 40,
            divisions: 40,
            onChanged: _running ? null : onChanged,
          ),
        );
    final info = _info;
    final outW = info == null
        ? null
        : (info.width * (1 - (_cropLeft + _cropRight) / 100)).round();
    final outH = info == null
        ? null
        : (info.height * (1 - (_cropTop + _cropBottom) / 100)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        side('قص من الشمال', _cropLeft, (v) => setState(() => _cropLeft = v)),
        side('قص من اليمين', _cropRight, (v) => setState(() => _cropRight = v)),
        side('قص من فوق', _cropTop, (v) => setState(() => _cropTop = v)),
        side('قص من تحت', _cropBottom, (v) => setState(() => _cropBottom = v)),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('تقريب 10% من كل جهة'),
              selected: false,
              onSelected: _running
                  ? null
                  : (_) => setState(() {
                      _cropLeft = _cropRight = _cropTop = _cropBottom = 10;
                    }),
            ),
            ChoiceChip(
              label: const Text('إزالة شريط أسود فوق وتحت'),
              selected: false,
              onSelected: _running
                  ? null
                  : (_) => setState(() {
                      _cropTop = _cropBottom = 12;
                      _cropLeft = _cropRight = 0;
                    }),
            ),
            ChoiceChip(
              label: const Text('تصفير'),
              selected: false,
              onSelected: _running
                  ? null
                  : (_) => setState(() {
                      _cropLeft = _cropRight = _cropTop = _cropBottom = 0;
                    }),
            ),
          ],
        ),
        if (outW != null && outH != null && outW > 0 && outH > 0) ...[
          const SizedBox(height: 10),
          Text(
            'المقاس بعد القص تقريبًا: $outW×$outH',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 16),
        _runButton(
          'اقتصاص وحفظ',
          Icons.crop_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_crop',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'اقتصاص الفيديو',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.crop(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    leftPct: _cropLeft,
                    rightPct: _cropRight,
                    topPct: _cropTop,
                    bottomPct: _cropBottom,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _fpsPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final fps in [15, 24, 30, 60])
              ChoiceChip(
                label: Text('$fps FPS'),
                selected: _fps == fps,
                onSelected: _running ? null : (_) => setState(() => _fps = fps),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'إطارات أقل = حجم أصغر وحركة أقل نعومة. '
          'إطارات أكثر لا تضيف نعومة حقيقية لو الأصل أقل.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'تطبيق معدل الإطارات',
          Icons.animation_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_fps',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تغيير معدل الإطارات',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.frameRate(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    fps: _fps,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _enhancePanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        _labeledSlider(
          theme: theme,
          label: 'السطوع',
          valueText: '${(_enhBrightness * 100).round()}',
          slider: Slider(
            value: _enhBrightness,
            min: -0.4,
            max: 0.4,
            divisions: 40,
            onChanged: _running
                ? null
                : (v) => setState(() => _enhBrightness = v),
          ),
        ),
        _labeledSlider(
          theme: theme,
          label: 'التباين',
          valueText: _enhContrast.toStringAsFixed(2),
          slider: Slider(
            value: _enhContrast,
            min: 0.6,
            max: 1.4,
            divisions: 40,
            onChanged: _running
                ? null
                : (v) => setState(() => _enhContrast = v),
          ),
        ),
        _labeledSlider(
          theme: theme,
          label: 'تشبع الألوان',
          valueText: _enhSaturation.toStringAsFixed(2),
          slider: Slider(
            value: _enhSaturation,
            min: 0,
            max: 2,
            divisions: 40,
            onChanged: _running
                ? null
                : (v) => setState(() => _enhSaturation = v),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('حدة إضافية (Sharpen)'),
          value: _enhSharpen,
          onChanged: _running ? null : (v) => setState(() => _enhSharpen = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تقليل التشويش (Denoise)'),
          subtitle: const Text('مفيد للتصوير الليلي، وبياخد وقت أطول'),
          value: _enhDenoise,
          onChanged: _running ? null : (v) => setState(() => _enhDenoise = v),
        ),
        const SizedBox(height: 8),
        _runButton(
          'تحسين وحفظ',
          Icons.auto_fix_high_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_enhanced',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تحسين الصورة',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.enhance(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    brightness: _enhBrightness,
                    contrast: _enhContrast,
                    saturation: _enhSaturation,
                    sharpen: _enhSharpen,
                    denoise: _enhDenoise,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _loopPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Row(
          children: [
            const Expanded(child: Text('عدد مرات التشغيل')),
            IconButton(
              tooltip: 'أقل',
              onPressed: _loopTimes > 2 && !_running
                  ? () => setState(() => _loopTimes--)
                  : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            Text('$_loopTimes', style: theme.textTheme.titleMedium),
            IconButton(
              tooltip: 'أكثر',
              onPressed: _loopTimes < 10 && !_running
                  ? () => setState(() => _loopTimes++)
                  : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
        if (_duration > 0)
          Text(
            'المدة بعد التكرار: '
            '${formatDuration(Duration(milliseconds: (_duration * _loopTimes * 1000).round()))}',
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 16),
        _runButton(
          'تكرار وحفظ',
          Icons.loop_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_loop',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تكرار الفيديو',
                  expectedDurationSec: _duration * _loopTimes,
                  args: FfmpegArgs.loop(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    times: _loopTimes,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  // ------------------------------------------------------- v2 audio tools
  Future<void> _pickAudioToolFile() async {
    try {
      final picked = await pickOne(type: FileType.audio, title: 'اختر ملف صوت');
      if (picked == null || !mounted) return;
      final info = await VideoService.probe(picked.path);
      if (!mounted) return;
      setState(() {
        _audioToolFile = picked;
        _audioToolInfo = info;
        _audTrimStartCtrl.text = '0';
        _audTrimEndCtrl.text = info.durationSec.toStringAsFixed(1);
      });
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الصوت');
    }
  }

  Widget _audioToolFileCard(ThemeData theme) {
    final file = _audioToolFile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _running ? null : _pickAudioToolFile,
          icon: const Icon(Icons.audio_file_rounded),
          label: Text(file == null ? 'اختيار ملف صوت' : 'تغيير ملف الصوت'),
        ),
        if (file != null) ...[
          const SizedBox(height: 10),
          Text(
            '${file.name}\n'
            '${formatDuration(_audioToolInfo?.duration ?? Duration.zero)} • '
            '${formatBytes(file.sizeBytes)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _audTrimPanel(ThemeData theme) {
    final dur = _audioToolInfo?.durationSec ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _audioToolFileCard(theme),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _audTrimStartCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'البداية (ثانية)',
                  prefixIcon: Icon(Icons.play_arrow_rounded),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _audTrimEndCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'النهاية (ثانية)',
                  prefixIcon: Icon(Icons.stop_rounded),
                ),
              ),
            ),
          ],
        ),
        if (dur > 0) ...[
          const SizedBox(height: 10),
          Text(
            'مدة الملف: ${dur.toStringAsFixed(1)} ثانية. '
            'النتيجة MP3 بجودة 192kbps.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 16),
        _runButton(
          'قص الصوت وحفظ MP3',
          Icons.content_cut_rounded,
          _audioToolFile == null
              ? null
              : () {
                  final start =
                      double.tryParse(_audTrimStartCtrl.text.trim()) ?? 0;
                  final end = double.tryParse(_audTrimEndCtrl.text.trim()) ?? 0;
                  if (end <= start) {
                    showSnack(
                      context,
                      'النهاية لازم تكون بعد البداية.',
                      error: true,
                    );
                    return;
                  }
                  _execute(
                    prefix: 'audio_trim',
                    kind: 'audio',
                    ext: 'mp3',
                    action: 'قص الصوت',
                    expectedDurationSec: end - start,
                    args: FfmpegArgs.audioTrim(
                      input: _audioToolFile!.path,
                      output: kOutputPlaceholder,
                      startSec: start,
                      endSec: end,
                    ),
                  );
                },
        ),
      ],
    );
  }

  Future<void> _addAudioMergeFiles() async {
    try {
      final picked = await pickMany(
        type: FileType.audio,
        title: 'اختر ملفات صوت للدمج',
      );
      if (picked.isEmpty || !mounted) return;
      setState(() {
        for (final f in picked) {
          if (!_audioMergeFiles.any((e) => e.path == f.path)) {
            _audioMergeFiles.add(f);
          }
        }
      });
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الأصوات');
    }
  }

  Widget _audMergePanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _running ? null : _addAudioMergeFiles,
          icon: const Icon(Icons.add_rounded),
          label: Text(
            _audioMergeFiles.isEmpty ? 'اختيار ملفات صوت' : 'إضافة ملفات تانية',
          ),
        ),
        if (_audioMergeFiles.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (var i = 0; i < _audioMergeFiles.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.stroke),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: _colors.first.withValues(alpha: 0.25),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _audioMergeFiles[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحريك لأعلى',
                    visualDensity: VisualDensity.compact,
                    onPressed: (i == 0 || _running)
                        ? null
                        : () => setState(() {
                            final f = _audioMergeFiles.removeAt(i);
                            _audioMergeFiles.insert(i - 1, f);
                          }),
                    icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'تحريك لأسفل',
                    visualDensity: VisualDensity.compact,
                    onPressed: (i == _audioMergeFiles.length - 1 || _running)
                        ? null
                        : () => setState(() {
                            final f = _audioMergeFiles.removeAt(i);
                            _audioMergeFiles.insert(i + 1, f);
                          }),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    visualDensity: VisualDensity.compact,
                    onPressed: _running
                        ? null
                        : () => setState(() => _audioMergeFiles.removeAt(i)),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: Color(0xFFFF6B6B),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
        _runButton(
          'دمج ${_audioMergeFiles.length} ملف صوت',
          Icons.queue_music_rounded,
          _audioMergeFiles.length >= 2
              ? () => _execute(
                  prefix: 'audio_merge',
                  kind: 'audio',
                  ext: 'mp3',
                  action: 'دمج الأصوات',
                  args: FfmpegArgs.audioMerge(
                    inputs: [for (final f in _audioMergeFiles) f.path],
                    output: kOutputPlaceholder,
                  ),
                )
              : null,
        ),
        if (_audioMergeFiles.length < 2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'محتاج ملفين صوت على الأقل للدمج.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _audConvertPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _audioToolFileCard(theme),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final format in AudioFormat.values)
              ChoiceChip(
                label: Text(format.label),
                selected: _audioFormat == format,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _audioFormat = format),
              ),
          ],
        ),
        if (_audioFormat.lossy) ...[
          const SizedBox(height: 8),
          _labeledSlider(
            theme: theme,
            label: 'الجودة',
            valueText: '${_audioBitrate}kbps',
            slider: Slider(
              value: _audioBitrate.toDouble(),
              min: 96,
              max: 320,
              divisions: 7,
              onChanged: _running
                  ? null
                  : (v) => setState(() => _audioBitrate = v.round()),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _runButton(
          'تحويل إلى ${_audioFormat.ext.toUpperCase()}',
          Icons.swap_horiz_rounded,
          _audioToolFile == null
              ? null
              : () => _execute(
                  prefix: 'audio_convert',
                  kind: 'audio',
                  ext: _audioFormat.ext,
                  action: 'تحويل الصوت',
                  expectedDurationSec: _audioToolInfo?.durationSec,
                  args: FfmpegArgs.audioConvert(
                    input: _audioToolFile!.path,
                    output: kOutputPlaceholder,
                    format: _audioFormat,
                    bitrateK: _audioBitrate,
                  ),
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- v3 panels

  Widget _contactSheetPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Text(
          'صورة واحدة فيها شبكة لقطات متوزعة على كل الفيديو — ملخص بصري سريع.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, cols, rows) in [
              ('3×3 — 9 لقطات', 3, 3),
              ('4×3 — 12 لقطة', 4, 3),
              ('4×4 — 16 لقطة', 4, 4),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _sheetCols == cols && _sheetRows == rows,
                onSelected: _running
                    ? null
                    : (_) => setState(() {
                        _sheetCols = cols;
                        _sheetRows = rows;
                      }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _runButton(
          'إنشاء لوحة اللقطات',
          Icons.grid_on_rounded,
          _hasVideo && _duration > 0
              ? () => _execute(
                  prefix: 'contact_sheet',
                  kind: 'image',
                  ext: 'jpg',
                  action: 'إنشاء لوحة اللقطات',
                  args: FfmpegArgs.contactSheet(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    durationSec: _duration,
                    cols: _sheetCols,
                    rows: _sheetRows,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _cinemaPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final filter in CinemaFilter.values)
              ChoiceChip(
                label: Text(filter.label),
                selected: _cinemaFilter == filter,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _cinemaFilter = filter),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _runButton(
          'تطبيق الفلتر السينمائي',
          Icons.movie_filter_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_cinema',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'تطبيق الفلتر',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.cinemaFilter(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    filter: _cinemaFilter,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _convertVideoPanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final format in VideoContainer.values)
              ChoiceChip(
                label: Text(format.label),
                selected: _videoFormat == format,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _videoFormat = format),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'التحويل بيتم بجودة عالية H.264 + AAC عشان يشتغل في أي مشغّل.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'تحويل إلى ${_videoFormat.ext.toUpperCase()}',
          Icons.swap_horizontal_circle_rounded,
          _hasVideo
              ? () => _execute(
                  prefix: 'video_convert',
                  kind: 'video',
                  ext: _videoFormat.ext,
                  action: 'تحويل الفيديو',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.convertVideo(
                    input: _video!.path,
                    output: kOutputPlaceholder,
                    format: _videoFormat,
                    hasAudio: _hasAudio,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _audDenoisePanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _audioToolFileCard(theme),
        const SizedBox(height: 8),
        _labeledSlider(
          theme: theme,
          label: 'قوة التنقية',
          valueText: '$_denoiseStrength dB',
          slider: Slider(
            value: _denoiseStrength.toDouble(),
            min: 6,
            max: 24,
            divisions: 18,
            onChanged: _running
                ? null
                : (v) => setState(() => _denoiseStrength = v.round()),
          ),
        ),
        Text(
          'قوة متوسطة (12–16) مناسبة لمعظم التسجيلات. القوة العالية ممكن '
          'تأثر على طبيعية الصوت.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'تنقية التسجيل',
          Icons.noise_control_off_rounded,
          _audioToolFile == null
              ? null
              : () => _execute(
                  prefix: 'audio_denoised',
                  kind: 'audio',
                  ext: 'mp3',
                  action: 'تنقية التسجيل',
                  expectedDurationSec: _audioToolInfo?.durationSec,
                  args: FfmpegArgs.audioDenoise(
                    input: _audioToolFile!.path,
                    output: kOutputPlaceholder,
                    strengthDb: _denoiseStrength,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _audSilencePanel(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _audioToolFileCard(theme),
        const SizedBox(height: 8),
        _labeledSlider(
          theme: theme,
          label: 'حساسية الصمت',
          valueText: '$_silenceThreshold dB',
          slider: Slider(
            value: _silenceThreshold.toDouble(),
            min: -55,
            max: -30,
            divisions: 25,
            onChanged: _running
                ? null
                : (v) => setState(() => _silenceThreshold = v.round()),
          ),
        ),
        Text(
          'مكان هادي؟ خليك حوالين -45. مكان فيه دوشة خفيفة؟ جرّب -35. '
          'الوقفات القصيرة الطبيعية هتفضل موجودة.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _runButton(
          'إزالة الصمت',
          Icons.record_voice_over_rounded,
          _audioToolFile == null
              ? null
              : () => _execute(
                  prefix: 'audio_no_silence',
                  kind: 'audio',
                  ext: 'mp3',
                  action: 'إزالة الصمت',
                  expectedDurationSec: _audioToolInfo?.durationSec,
                  args: FfmpegArgs.audioRemoveSilence(
                    input: _audioToolFile!.path,
                    output: kOutputPlaceholder,
                    thresholdDb: _silenceThreshold,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _watermarkPanel(ThemeData theme) {
    const corners = <(WatermarkCorner, String)>[
      (WatermarkCorner.topRight, 'أعلى يمين'),
      (WatermarkCorner.topLeft, 'أعلى يسار'),
      (WatermarkCorner.bottomRight, 'أسفل يمين'),
      (WatermarkCorner.bottomLeft, 'أسفل يسار'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hasVideo) _needVideo(theme),
        OutlinedButton.icon(
          onPressed: _running ? null : _pickWatermark,
          icon: const Icon(Icons.image_rounded),
          label: Text(
            _watermarkImage == null
                ? 'اختيار صورة اللوجو'
                : 'تغيير صورة اللوجو',
          ),
        ),
        if (_watermarkImage != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(_watermarkImage!.path),
                  width: 72,
                  height: 72,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => SizedBox(
                    width: 72,
                    height: 72,
                    child: Icon(
                      Icons.broken_image_rounded,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _watermarkImage!.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Text('مكان اللوجو', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (corner, label) in corners)
              ChoiceChip(
                label: Text(label),
                selected: _watermarkCorner == corner,
                onSelected: _running
                    ? null
                    : (_) => setState(() => _watermarkCorner = corner),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _labeledSlider(
          theme: theme,
          label: 'وضوح اللوجو',
          valueText: '${(_watermarkOpacity * 100).round()}%',
          slider: Slider(
            value: _watermarkOpacity,
            min: 0.1,
            max: 1,
            divisions: 18,
            onChanged: _running
                ? null
                : (v) => setState(() => _watermarkOpacity = v),
          ),
        ),
        _labeledSlider(
          theme: theme,
          label: 'حجم اللوجو من عرض الفيديو',
          valueText: '${_watermarkSize.round()}%',
          slider: Slider(
            value: _watermarkSize,
            min: 5,
            max: 50,
            divisions: 45,
            onChanged: _running
                ? null
                : (v) => setState(() => _watermarkSize = v),
          ),
        ),
        const SizedBox(height: 8),
        _runButton(
          'وضع العلامة المائية',
          Icons.branding_watermark_rounded,
          (_hasVideo && _watermarkImage != null)
              ? () => _execute(
                  prefix: 'video_watermark',
                  kind: 'video',
                  ext: 'mp4',
                  action: 'وضع العلامة المائية',
                  expectedDurationSec: _duration,
                  args: FfmpegArgs.watermarkOverlay(
                    input: _video!.path,
                    imageInput: _watermarkImage!.path,
                    output: kOutputPlaceholder,
                    corner: _watermarkCorner,
                    opacity: _watermarkOpacity,
                    sizePercent: _watermarkSize,
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Future<void> _pickWatermark() async {
    await _player?.pause();
    try {
      final picked = await pickImage();
      if (picked == null || !mounted) return;
      setState(() => _watermarkImage = picked);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار صورة اللوجو');
    }
  }
}
