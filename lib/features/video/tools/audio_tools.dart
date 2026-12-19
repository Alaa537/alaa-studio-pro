import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «aud_convert»: MP3/M4A/WAV/OGG + bitrate for lossy formats, as v3.
class AudioConvertTool extends StatelessWidget {
  const AudioConvertTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  AudioFormat _format(ToolSettingsController s) =>
      AudioFormat.values.firstWhere(
        (f) => f.ext == s.getString('format', 'mp3'),
        orElse: () => AudioFormat.mp3,
      );

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('aud_convert')!,
      fileType: FileType.audio,
      fileStepTitle: 'اختر ملف الصوت',
      pickLabel: 'اضغط لاختيار ملف صوت',
      runLabel: 'تحويل الصوت',
      runIcon: Icons.swap_horiz_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'format': 'mp3', 'bitrate': 192},
      settingsBuilder: (context, settings, files) {
        final format = _format(settings);
        final bitrate = settings.getInt('bitrate', 192).clamp(96, 320);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull, isAudio: true),
            ChipsGroup<AudioFormat>(
              title: 'الصيغة الجديدة',
              options: AudioFormat.values,
              selected: format,
              labelOf: (f) => f.label,
              onSelected: (f) => settings.set('format', f.ext),
            ),
            if (format.lossy) ...[
              const SizedBox(height: 14),
              LabeledSlider(
                label: 'الجودة',
                valueText: '${bitrate}kbps',
                slider: Slider(
                  value: bitrate.toDouble(),
                  min: 96,
                  max: 320,
                  divisions: 7,
                  onChanged: (v) => settings.set('bitrate', v.round()),
                ),
              ),
            ],
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final format = _format(settings);
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'aud_convert',
          title: 'تحويل الصوت',
          kind: 'audio',
          prefix: 'audio_convert',
          ext: format.ext,
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم التحويل إلى ${format.ext.toUpperCase()}',
          args: FfmpegArgs.audioConvert(
            input: file.path,
            output: kOutputPlaceholder,
            format: format,
            bitrateK: settings.getInt('bitrate', 192).clamp(96, 320),
          ),
        );
      },
    );
  }
}

/// «aud_denoise»: strength 6–24 dB, exactly as v3.
class AudioDenoiseTool extends StatelessWidget {
  const AudioDenoiseTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('aud_denoise')!,
      fileType: FileType.audio,
      fileStepTitle: 'اختر ملف الصوت',
      pickLabel: 'اضغط لاختيار ملف صوت',
      runLabel: 'تنقية التسجيل',
      runIcon: Icons.noise_control_off_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'strength': 14},
      settingsBuilder: (context, settings, files) {
        final strength = settings.getInt('strength', 14).clamp(6, 24);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull, isAudio: true),
            LabeledSlider(
              label: 'قوة التنقية',
              valueText: '$strength dB',
              slider: Slider(
                value: strength.toDouble(),
                min: 6,
                max: 24,
                divisions: 18,
                onChanged: (v) => settings.set('strength', v.round()),
              ),
            ),
            Text(
              'قوة متوسطة (12–16) مناسبة لمعظم التسجيلات. القوة العالية ممكن '
              'تأثر على طبيعية الصوت.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'aud_denoise',
          title: 'تنقية التسجيل',
          kind: 'audio',
          prefix: 'audio_denoised',
          ext: 'mp3',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تنقية التسجيل',
          args: FfmpegArgs.audioDenoise(
            input: file.path,
            output: kOutputPlaceholder,
            strengthDb: settings.getInt('strength', 14).clamp(6, 24),
          ),
        );
      },
    );
  }
}

/// «aud_silence»: threshold -55..-30 dB, exactly as v3.
class AudioSilenceTool extends StatelessWidget {
  const AudioSilenceTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('aud_silence')!,
      fileType: FileType.audio,
      fileStepTitle: 'اختر ملف الصوت',
      pickLabel: 'اضغط لاختيار ملف صوت',
      runLabel: 'إزالة الصمت',
      runIcon: Icons.record_voice_over_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'threshold': -42},
      settingsBuilder: (context, settings, files) {
        final threshold = settings.getInt('threshold', -42).clamp(-55, -30);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull, isAudio: true),
            LabeledSlider(
              label: 'حساسية الصمت',
              valueText: '$threshold dB',
              slider: Slider(
                value: threshold.toDouble(),
                min: -55,
                max: -30,
                divisions: 25,
                onChanged: (v) => settings.set('threshold', v.round()),
              ),
            ),
            Text(
              'مكان هادي؟ خليك حوالين -45. مكان فيه دوشة خفيفة؟ جرّب -35. '
              'الوقفات القصيرة الطبيعية هتفضل موجودة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'aud_silence',
          title: 'إزالة الصمت',
          kind: 'audio',
          prefix: 'audio_no_silence',
          ext: 'mp3',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم إزالة الصمت',
          args: FfmpegArgs.audioRemoveSilence(
            input: file.path,
            output: kOutputPlaceholder,
            thresholdDb: settings.getInt('threshold', -42).clamp(-55, -30),
          ),
        );
      },
    );
  }
}
