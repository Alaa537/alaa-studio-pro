import 'dart:math' as math;

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_fade»: fade in/out 0.5s–3s (clamped to half the clip), as v3.
class VideoFadeTool extends StatelessWidget {
  const VideoFadeTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_fade')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تطبيق التلاشي',
      runIcon: Icons.gradient_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'fadeSec': 1.0},
      settingsBuilder: (context, settings, files) {
        final file = files.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: file),
            if (file == null)
              const Text('اختر فيديو الأول، وبعدين حدّد مدة التلاشي.')
            else
              MediaProbe(
                path: file.path,
                builder: (context, info) {
                  final dur = info?.durationSec ?? 0;
                  final fadeMax = dur > 1.2
                      ? math.min(3.0, dur / 2 - 0.1)
                      : 3.0;
                  final fade = settings
                      .getDouble('fadeSec', 1.0)
                      .clamp(0.5, fadeMax)
                      .toDouble();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledSlider(
                        label: 'مدة التلاشي في البداية والنهاية',
                        valueText: '${fade.toStringAsFixed(1)} ثانية',
                        slider: Slider(
                          value: fade,
                          min: 0.5,
                          max: fadeMax,
                          divisions: 10,
                          onChanged: (v) => settings.set('fadeSec', v),
                        ),
                      ),
                      Text(
                        'الصورة والصوت هيظهروا ويختفوا تدريجيًا بشكل ناعم.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (info != null && dur <= 1.2)
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: WarningText('الفيديو قصير جدًا على التلاشي.'),
                        ),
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
        final dur = info.durationSec;
        if (dur <= 1.2) {
          showSnack(context, 'الفيديو قصير جدًا على التلاشي.', error: true);
          return;
        }
        final fade = settings
            .getDouble('fadeSec', 1.0)
            .clamp(0.5, math.min(3.0, dur / 2 - 0.1))
            .toDouble();
        await runVideoJob(
          context,
          toolId: 'vid_fade',
          title: 'إضافة التلاشي',
          kind: 'video',
          prefix: 'video_fade',
          ext: 'mp4',
          expectedDurationSec: dur,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تطبيق التلاشي',
          args: FfmpegArgs.fade(
            input: file.path,
            output: kOutputPlaceholder,
            durationSec: dur,
            fadeSec: fade,
            hasAudio: info.hasAudio,
          ),
        );
      },
    );
  }
}

/// «vid_volume»: boost 1x–3x with limiter, exactly as v3.
class VideoVolumeTool extends StatelessWidget {
  const VideoVolumeTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_volume')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'رفع مستوى الصوت',
      runIcon: Icons.volume_up_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'factor': 1.5},
      settingsBuilder: (context, settings, files) {
        final factor = settings.getDouble('factor', 1.5).clamp(1.0, 3.0);
        final file = files.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: file),
            if (file != null)
              MediaProbe(
                path: file.path,
                builder: (context, info) => (info != null && !info.hasAudio)
                    ? const WarningText(
                        'الفيديو ده بدون صوت، فمفيش مستوى نرفعه.',
                      )
                    : const SizedBox.shrink(),
              ),
            LabeledSlider(
              label: 'معامل رفع الصوت',
              valueText: '${factor.toStringAsFixed(1)}x',
              slider: Slider(
                value: factor.toDouble(),
                min: 1,
                max: 3,
                divisions: 20,
                label: '${factor.toStringAsFixed(1)}x',
                onChanged: (v) => settings.set('factor', v),
              ),
            ),
            Text(
              'فيه حماية تلقائية من التشويش لو الصوت علي زيادة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        if (!requireAudio(
          context,
          info,
          'الفيديو ده بدون صوت، فمفيش مستوى نرفعه.',
        )) {
          return;
        }
        await runVideoJob(
          context,
          toolId: 'vid_volume',
          title: 'رفع مستوى الصوت',
          kind: 'video',
          prefix: 'video_volume',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم رفع مستوى الصوت',
          args: FfmpegArgs.volumeBoost(
            input: file.path,
            output: kOutputPlaceholder,
            factor: settings
                .getDouble('factor', 1.5)
                .clamp(1.0, 3.0)
                .toDouble(),
          ),
        );
      },
    );
  }
}
