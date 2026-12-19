import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import '../video_service.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// One-tap video tools with no settings beyond the file itself:
/// extract audio, mute, reverse, boomerang, loudnorm, waveform image.
/// Each keeps its exact v3 `FfmpegArgs` builder, prefix and output kind.
class SimpleVideoTool extends StatelessWidget {
  const SimpleVideoTool({super.key, required this.toolId, this.initialFile});

  final String toolId;
  final PickedFile? initialFile;

  _SimpleSpec get _spec => _specs[toolId]!;

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    return ToolScaffold(
      tool: toolById(toolId)!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: spec.runLabel,
      runIcon: spec.runIcon,
      initialFiles: [?initialFile],
      settingsBuilder: (context, settings, files) {
        final file = files.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: file),
            if (file == null)
              Text(spec.hint)
            else
              MediaProbe(
                path: file.path,
                builder: (context, info) {
                  final noAudio = info != null && !info.hasAudio;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (noAudio && spec.needsAudio)
                        WarningText(spec.noAudioHint)
                      else
                        Text(spec.hint),
                    ],
                  );
                },
              ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        if (spec.needsAudio && !requireAudio(context, info, spec.noAudioHint)) {
          return;
        }
        await runVideoJob(
          context,
          toolId: toolId,
          title: spec.action,
          kind: spec.kind,
          prefix: spec.prefix,
          ext: spec.ext,
          expectedDurationSec: spec.expected(info),
          originalSizeBytes: file.sizeBytes,
          resultTitle: spec.resultTitle,
          args: spec.args(file.path, info),
        );
      },
    );
  }
}

class _SimpleSpec {
  const _SimpleSpec({
    required this.runLabel,
    required this.runIcon,
    required this.action,
    required this.resultTitle,
    required this.hint,
    required this.noAudioHint,
    required this.needsAudio,
    required this.kind,
    required this.prefix,
    required this.ext,
    required this.args,
    required this.expected,
  });

  final String runLabel;
  final IconData runIcon;
  final String action;
  final String resultTitle;
  final String hint;
  final String noAudioHint;
  final bool needsAudio;
  final String kind;
  final String prefix;
  final String ext;
  final List<String> Function(String input, MediaInfo info) args;
  final double? Function(MediaInfo info) expected;
}

double? _dur(MediaInfo info) => info.durationSec > 0 ? info.durationSec : null;

final _specs = <String, _SimpleSpec>{
  'vid_extract_audio': _SimpleSpec(
    runLabel: 'استخراج الصوت MP3',
    runIcon: Icons.audiotrack_rounded,
    action: 'استخراج الصوت',
    resultTitle: 'تم استخراج الصوت',
    hint: 'هنطلّع الصوت من الفيديو كملف MP3 بجودة 192kbps.',
    noAudioHint: 'الفيديو ده بدون صوت أصلًا، فمفيش حاجة نستخرجها.',
    needsAudio: true,
    kind: 'audio',
    prefix: 'audio_extract',
    ext: 'mp3',
    args: (input, info) =>
        FfmpegArgs.extractAudioMp3(input: input, output: kOutputPlaceholder),
    expected: _dur,
  ),
  'vid_mute': _SimpleSpec(
    runLabel: 'كتم الصوت',
    runIcon: Icons.volume_off_rounded,
    action: 'كتم الصوت',
    resultTitle: 'تم كتم الصوت',
    hint: 'هنحذف الصوت نهائيًا من غير ما نمس جودة الصورة.',
    noAudioHint: 'الفيديو ده صامت أصلًا.',
    needsAudio: true,
    kind: 'video',
    prefix: 'video_mute',
    ext: 'mp4',
    args: (input, info) =>
        FfmpegArgs.mute(input: input, output: kOutputPlaceholder),
    expected: _dur,
  ),
  'vid_reverse': _SimpleSpec(
    runLabel: 'عكس الفيديو',
    runIcon: Icons.replay_rounded,
    action: 'عكس الفيديو',
    resultTitle: 'تم عكس الفيديو',
    hint:
        'هنشغّل الأحداث بالمقلوب. الفيديوهات الطويلة ممكن '
        'تاخد وقت وذاكرة أكتر، فجرّب على مقاطع قصيرة الأول.',
    noAudioHint: '',
    needsAudio: false,
    kind: 'video',
    prefix: 'video_reverse',
    ext: 'mp4',
    args: (input, info) => FfmpegArgs.reverse(
      input: input,
      output: kOutputPlaceholder,
      hasAudio: info.hasAudio,
    ),
    expected: _dur,
  ),
  'vid_boomerang': _SimpleSpec(
    runLabel: 'إنشاء بوميرانج',
    runIcon: Icons.autorenew_rounded,
    action: 'إنشاء البوميرانج',
    resultTitle: 'تم إنشاء البوميرانج',
    hint:
        'هنشغّل المقطع لقدام وبعدين بالمقلوب في حلقة واحدة ناعمة. '
        'أحلى نتيجة مع مقاطع قصيرة من 2 لـ 6 ثواني.',
    noAudioHint: '',
    needsAudio: false,
    kind: 'video',
    prefix: 'video_boomerang',
    ext: 'mp4',
    args: (input, info) => FfmpegArgs.boomerang(
      input: input,
      output: kOutputPlaceholder,
      hasAudio: info.hasAudio,
    ),
    expected: (info) => info.durationSec > 0 ? info.durationSec * 2 : null,
  ),
  'vid_loudnorm': _SimpleSpec(
    runLabel: 'تطبيع مستوى الصوت',
    runIcon: Icons.graphic_eq_rounded,
    action: 'تطبيع الصوت',
    resultTitle: 'تم تطبيع مستوى الصوت',
    hint:
        'هنظبط مستوى الصوت كله على معيار البث الاحترافي (-16 LUFS) '
        'زي يوتيوب وسبوتيفاي، من غير ما نمس جودة الصورة.',
    noAudioHint: 'الفيديو ده بدون صوت أصلًا.',
    needsAudio: true,
    kind: 'video',
    prefix: 'video_loudnorm',
    ext: 'mp4',
    args: (input, info) =>
        FfmpegArgs.loudnorm(input: input, output: kOutputPlaceholder),
    expected: _dur,
  ),
  'vid_waveform': _SimpleSpec(
    runLabel: 'رسم الموجة الصوتية',
    runIcon: Icons.multiline_chart_rounded,
    action: 'رسم الموجة الصوتية',
    resultTitle: 'تم رسم الموجة الصوتية',
    hint:
        'هنرسم شكل الموجة الصوتية لصوت الفيديو كصورة ملونة أنيقة، '
        'تنفع غلاف أو مشاركة.',
    noAudioHint: 'الفيديو ده بدون صوت، فمفيش موجة نرسمها.',
    needsAudio: true,
    kind: 'image',
    prefix: 'waveform',
    ext: 'png',
    args: (input, info) =>
        FfmpegArgs.waveformImage(input: input, output: kOutputPlaceholder),
    expected: (info) => null,
  ),
};
