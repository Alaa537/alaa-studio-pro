import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/tool_scaffold.dart';
import 'ffmpeg_args.dart';
import 'tools/tool_widgets.dart';
import 'tools/video_job_runner.dart';

/// «vid_compress» tool screen: ToolScaffold shell, JobManager job via
/// [runVideoJob], ResultScreen outcome. Processing is the untouched v3
/// logic ([FfmpegArgs.compress] + VideoService inside the runner).
///
/// [presetHeight]/[presetCrf] implement the «للواتساب» preset: applied
/// once over any saved settings, with [presetLabel] explaining it.
class VideoCompressTool extends StatefulWidget {
  const VideoCompressTool({
    super.key,
    this.initialFile,
    this.presetHeight,
    this.presetCrf,
    this.presetLabel,
  });

  final PickedFile? initialFile;
  final int? presetHeight;
  final int? presetCrf;
  final String? presetLabel;

  @override
  State<VideoCompressTool> createState() => _VideoCompressToolState();
}

class _VideoCompressToolState extends State<VideoCompressTool> {
  final _preset = PresetApplier();

  @override
  void dispose() {
    _preset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_compress')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'ضغط الفيديو',
      runIcon: Icons.compress_rounded,
      initialFiles: [?widget.initialFile],
      defaultSettings: const {'height': 720, 'crf': 26},
      settingsBuilder: _basicSettings,
      advancedBuilder: _advancedSettings,
      onRun: _run,
    );
  }

  Widget _basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    if (widget.presetHeight != null || widget.presetCrf != null) {
      _preset.apply(settings, {
        if (widget.presetHeight != null) 'height': widget.presetHeight,
        if (widget.presetCrf != null) 'crf': widget.presetCrf,
      });
    }
    final height = settings.getInt('height', 720);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MediaPreview(file: files.firstOrNull),
        if (widget.presetLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: WarningText(widget.presetLabel!),
          ),
        ChipsGroup<int>(
          title: 'جودة الإخراج',
          options: const [720, 480],
          selected: height,
          labelOf: (h) => h == 720 ? '720p — متوازنة' : '480p — أصغر حجم',
          onSelected: (h) => settings.set('height', h),
        ),
        const SizedBox(height: 8),
        Text(
          'الفيديو الأصغر من الجودة المختارة مش هيتكبّر، هيتضغط بس. '
          'النتيجة MP4 وتتحفظ في مكتبتي.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final crf = settings.getInt('crf', 26).clamp(20, 32);
    final label = crf <= 22
        ? 'جودة عالية'
        : crf <= 27
        ? 'متوازنة'
        : 'حجم صغير';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledSlider(
          label: 'قوة الضغط',
          valueText: label,
          slider: Slider(
            value: crf.toDouble(),
            min: 20,
            max: 32,
            divisions: 12,
            label: '$crf',
            onChanged: (v) => settings.set('crf', v.round()),
          ),
        ),
        Text(
          'كل ما تزود قوة الضغط الحجم يصغر والجودة تقل شوية. '
          'الافتراضي 26 مناسب لمعظم الفيديوهات.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _run(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final input = files.first;
    final info = await probeForRun(context, input);
    if (info == null || !mounted) return;
    await runVideoJob(
      context,
      toolId: 'vid_compress',
      title: 'ضغط الفيديو',
      kind: 'video',
      prefix: 'video_compress',
      ext: 'mp4',
      expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
      originalSizeBytes: input.sizeBytes,
      resultTitle: 'تم ضغط الفيديو',
      args: FfmpegArgs.compress(
        input: input.path,
        output: kOutputPlaceholder,
        targetHeight: settings.getInt('height', 720),
        crf: settings.getInt('crf', 26).clamp(20, 32),
      ),
    );
  }
}
