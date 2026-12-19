import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_speed»: 0.5x–2x slider + presets, exactly as v3.
class VideoSpeedTool extends StatelessWidget {
  const VideoSpeedTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_speed')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تطبيق السرعة',
      runIcon: Icons.speed_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'speed': 1.0},
      settingsBuilder: (context, settings, files) {
        final speed = settings.getDouble('speed', 1.0).clamp(0.5, 2.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            LabeledSlider(
              label: 'السرعة',
              valueText: '${speed.toStringAsFixed(2)}x',
              slider: Slider(
                value: speed.toDouble(),
                min: 0.5,
                max: 2,
                divisions: 30,
                label: '${speed.toStringAsFixed(2)}x',
                onChanged: (v) => settings.set('speed', v),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in [0.5, 0.75, 1.0, 1.5, 2.0])
                  ChoiceChip(
                    label: Text('${preset}x'),
                    selected: (speed - preset).abs() < 0.001,
                    onSelected: (_) => settings.set('speed', preset),
                  ),
              ],
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final speed = settings.getDouble('speed', 1.0).clamp(0.5, 2.0);
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'vid_speed',
          title: 'تغيير السرعة',
          kind: 'video',
          prefix: 'video_speed',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0
              ? info.durationSec / speed
              : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تطبيق السرعة',
          args: FfmpegArgs.speed(
            input: file.path,
            output: kOutputPlaceholder,
            factor: speed.toDouble(),
            hasAudio: info.hasAudio,
          ),
        );
      },
    );
  }
}

/// «vid_rotate»: rotate/flip options, exactly as v3.
class VideoRotateTool extends StatelessWidget {
  const VideoRotateTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  static const _options = <(RotateMode, String, IconData)>[
    (RotateMode.cw90, 'تدوير يمين 90°', Icons.rotate_right_rounded),
    (RotateMode.ccw90, 'تدوير شمال 90°', Icons.rotate_left_rounded),
    (RotateMode.rotate180, 'قلب 180°', Icons.flip_camera_android_rounded),
    (RotateMode.flipHorizontal, 'مرآة أفقية', Icons.flip_rounded),
    (RotateMode.flipVertical, 'مرآة رأسية', Icons.swap_vert_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_rotate')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تطبيق التدوير',
      runIcon: Icons.screen_rotation_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'mode': 'cw90'},
      settingsBuilder: (context, settings, files) {
        final mode = RotateMode.values.firstWhere(
          (m) => m.name == settings.getString('mode', 'cw90'),
          orElse: () => RotateMode.cw90,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            ChipsGroup<RotateMode>(
              title: 'اتجاه التدوير',
              options: [for (final o in _options) o.$1],
              selected: mode,
              labelOf: (m) => _options.firstWhere((o) => o.$1 == m).$2,
              iconOf: (m) => _options.firstWhere((o) => o.$1 == m).$3,
              onSelected: (m) => settings.set('mode', m.name),
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final mode = RotateMode.values.firstWhere(
          (m) => m.name == settings.getString('mode', 'cw90'),
          orElse: () => RotateMode.cw90,
        );
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'vid_rotate',
          title: 'تدوير الفيديو',
          kind: 'video',
          prefix: 'video_rotate',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تدوير الفيديو',
          args: FfmpegArgs.rotateFlip(
            input: file.path,
            output: kOutputPlaceholder,
            mode: mode,
          ),
        );
      },
    );
  }
}

/// «vid_fps»: 15/24/30/60 FPS, exactly as v3.
class VideoFpsTool extends StatelessWidget {
  const VideoFpsTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_fps')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تطبيق معدل الإطارات',
      runIcon: Icons.animation_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'fps': 30},
      settingsBuilder: (context, settings, files) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            ChipsGroup<int>(
              title: 'معدل الإطارات',
              options: const [15, 24, 30, 60],
              selected: settings.getInt('fps', 30),
              labelOf: (fps) => '$fps FPS',
              onSelected: (fps) => settings.set('fps', fps),
            ),
            const SizedBox(height: 10),
            Text(
              'إطارات أقل = حجم أصغر وحركة أقل نعومة. '
              'إطارات أكثر لا تضيف نعومة حقيقية لو الأصل أقل.',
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
          toolId: 'vid_fps',
          title: 'تغيير معدل الإطارات',
          kind: 'video',
          prefix: 'video_fps',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تغيير معدل الإطارات',
          args: FfmpegArgs.frameRate(
            input: file.path,
            output: kOutputPlaceholder,
            fps: settings.getInt('fps', 30),
            hasAudio: info.hasAudio,
          ),
        );
      },
    );
  }
}

/// «vid_loop»: repeat 2–10 times, exactly as v3.
class VideoLoopTool extends StatelessWidget {
  const VideoLoopTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_loop')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تكرار وحفظ',
      runIcon: Icons.loop_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'times': 3},
      settingsBuilder: (context, settings, files) {
        final times = settings.getInt('times', 3).clamp(2, 10);
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('عدد مرات التشغيل', style: theme.textTheme.titleSmall),
                IconButton(
                  tooltip: 'أقل',
                  onPressed: times > 2
                      ? () => settings.set('times', times - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text('$times', style: theme.textTheme.titleMedium),
                IconButton(
                  tooltip: 'أكثر',
                  onPressed: times < 10
                      ? () => settings.set('times', times + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            if (files.isNotEmpty)
              MediaProbe(
                path: files.first.path,
                builder: (context, info) {
                  if (info == null || info.durationSec <= 0) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    'المدة بعد التكرار: '
                    '${formatDuration(Duration(milliseconds: (info.durationSec * times * 1000).round()))}',
                    style: theme.textTheme.bodySmall,
                  );
                },
              ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final times = settings.getInt('times', 3).clamp(2, 10);
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'vid_loop',
          title: 'تكرار الفيديو',
          kind: 'video',
          prefix: 'video_loop',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0
              ? info.durationSec * times
              : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تكرار الفيديو',
          args: FfmpegArgs.loop(
            input: file.path,
            output: kOutputPlaceholder,
            times: times,
            hasAudio: info.hasAudio,
          ),
        );
      },
    );
  }
}
