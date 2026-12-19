import 'dart:math' as math;

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'filter_preview.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_frame»: capture one moment as JPG, with a live frame preview.
class VideoFrameTool extends StatelessWidget {
  const VideoFrameTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_frame')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'التقاط الصورة',
      runIcon: Icons.photo_camera_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'atSec': 0.0},
      settingsBuilder: (context, settings, files) {
        final file = files.firstOrNull;
        if (file == null) {
          return const Text('اختر فيديو الأول، وبعدين حدّد لحظة الالتقاط.');
        }
        return MediaProbe(
          path: file.path,
          builder: (context, info) {
            final dur = info?.durationSec ?? 0;
            final t = settings
                .getDouble('atSec', 0)
                .clamp(0.0, math.max(dur, 0.0))
                .toDouble();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilterPreview(
                  path: file.path,
                  atSec: t,
                  vf: null,
                  label: 'اللحظة المختارة',
                ),
                const SizedBox(height: 14),
                LabeledSlider(
                  label: 'لحظة الالتقاط',
                  valueText: formatDuration(
                    Duration(milliseconds: (t * 1000).round()),
                  ),
                  slider: Slider(
                    value: dur > 0 ? t : 0,
                    min: 0,
                    max: dur > 0 ? dur : 1,
                    onChanged: dur > 0 ? (v) => settings.set('atSec', v) : null,
                  ),
                ),
              ],
            );
          },
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        final t = settings
            .getDouble('atSec', 0)
            .clamp(0.0, math.max(info.durationSec, 0.0))
            .toDouble();
        await runVideoJob(
          context,
          toolId: 'vid_frame',
          title: 'التقاط صورة من الفيديو',
          kind: 'image',
          prefix: 'video_frame',
          ext: 'jpg',
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم التقاط الصورة',
          args: FfmpegArgs.extractFrame(
            input: file.path,
            output: kOutputPlaceholder,
            atSec: t,
          ),
        );
      },
    );
  }
}

/// «vid_gif»: start + duration basic; fps/width advanced. As v3.
class VideoGifTool extends StatelessWidget {
  const VideoGifTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_gif')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'إنشاء GIF',
      runIcon: Icons.gif_box_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {
        'startSec': 0.0,
        'durationSec': 3.0,
        'fps': 12,
        'width': 480,
      },
      settingsBuilder: (context, settings, files) {
        final file = files.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: file),
            if (file == null)
              const Text('اختر فيديو الأول، وبعدين حدّد بداية المقطع ومدته.')
            else
              MediaProbe(
                path: file.path,
                builder: (context, info) {
                  final dur = info?.durationSec ?? 0;
                  final start = settings
                      .getDouble('startSec', 0)
                      .clamp(0.0, math.max(dur, 0.0))
                      .toDouble();
                  final gifDur = settings
                      .getDouble('durationSec', 3)
                      .clamp(1.0, 10.0)
                      .toDouble();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledSlider(
                        label: 'بداية المقطع',
                        valueText: formatDuration(
                          Duration(milliseconds: (start * 1000).round()),
                        ),
                        slider: Slider(
                          value: dur > 0 ? start : 0,
                          min: 0,
                          max: dur > 0 ? dur : 1,
                          onChanged: dur > 0
                              ? (v) => settings.set('startSec', v)
                              : null,
                        ),
                      ),
                      LabeledSlider(
                        label: 'مدة الـ GIF',
                        valueText: '${gifDur.toStringAsFixed(0)} ثواني',
                        slider: Slider(
                          value: gifDur,
                          min: 1,
                          max: 10,
                          divisions: 9,
                          onChanged: (v) => settings.set('durationSec', v),
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        );
      },
      advancedBuilder: (context, settings, files) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ChipsGroup<int>(
              title: 'السلاسة',
              options: const [10, 12, 15],
              selected: settings.getInt('fps', 12),
              labelOf: (fps) => '$fps إطار/ث',
              onSelected: (fps) => settings.set('fps', fps),
            ),
            const SizedBox(height: 14),
            ChipsGroup<int>(
              title: 'العرض',
              options: const [360, 480, 640],
              selected: settings.getInt('width', 480),
              labelOf: (w) => 'عرض $w',
              onSelected: (w) => settings.set('width', w),
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        final dur = info.durationSec;
        final start = settings
            .getDouble('startSec', 0)
            .clamp(0.0, math.max(dur, 0.0))
            .toDouble();
        final gifDur = settings
            .getDouble('durationSec', 3)
            .clamp(1.0, 10.0)
            .toDouble();
        final effective = dur > 0 ? math.min(gifDur, dur - start) : gifDur;
        if (effective < 0.3) {
          showSnack(
            context,
            'بداية المقطع قريبة من نهاية الفيديو، حرّكها شوية',
            error: true,
          );
          return;
        }
        await runVideoJob(
          context,
          toolId: 'vid_gif',
          title: 'إنشاء GIF',
          kind: 'video',
          prefix: 'video_gif',
          ext: 'gif',
          expectedDurationSec: effective,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم إنشاء الـ GIF',
          args: FfmpegArgs.gif(
            input: file.path,
            output: kOutputPlaceholder,
            startSec: start,
            durationSec: effective,
            fps: settings.getInt('fps', 12),
            width: settings.getInt('width', 480),
          ),
        );
      },
    );
  }
}

/// «vid_contact_sheet»: 3×3 / 4×3 / 4×4 grid, exactly as v3.
class VideoContactSheetTool extends StatelessWidget {
  const VideoContactSheetTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  static const _grids = <(String, int, int)>[
    ('3×3 — 9 لقطات', 3, 3),
    ('4×3 — 12 لقطة', 4, 3),
    ('4×4 — 16 لقطة', 4, 4),
  ];

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_contact_sheet')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'إنشاء لوحة اللقطات',
      runIcon: Icons.grid_on_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'cols': 3, 'rows': 3},
      settingsBuilder: (context, settings, files) {
        final cols = settings.getInt('cols', 3);
        final rows = settings.getInt('rows', 3);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            const Text(
              'صورة واحدة فيها شبكة لقطات متوزعة على كل الفيديو — ملخص بصري سريع.',
            ),
            const SizedBox(height: 14),
            ChipsGroup<(int, int)>(
              title: 'مقاس الشبكة',
              options: [for (final g in _grids) (g.$2, g.$3)],
              selected: (cols, rows),
              labelOf: (g) =>
                  _grids.firstWhere((x) => x.$2 == g.$1 && x.$3 == g.$2).$1,
              onSelected: (g) {
                settings.set('cols', g.$1);
                settings.set('rows', g.$2);
              },
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        if (info.durationSec <= 0) {
          showSnack(context, 'مش قادر أحدد مدة الفيديو ده.', error: true);
          return;
        }
        await runVideoJob(
          context,
          toolId: 'vid_contact_sheet',
          title: 'إنشاء لوحة اللقطات',
          kind: 'image',
          prefix: 'contact_sheet',
          ext: 'jpg',
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم إنشاء لوحة اللقطات',
          args: FfmpegArgs.contactSheet(
            input: file.path,
            output: kOutputPlaceholder,
            durationSec: info.durationSec,
            cols: settings.getInt('cols', 3),
            rows: settings.getInt('rows', 3),
          ),
        );
      },
    );
  }
}

/// «vid_convert»: MP4/MKV/MOV, exactly as v3.
class VideoConvertTool extends StatelessWidget {
  const VideoConvertTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_convert')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تحويل الفيديو',
      runIcon: Icons.swap_horizontal_circle_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'format': 'mp4'},
      settingsBuilder: (context, settings, files) {
        final format = VideoContainer.values.firstWhere(
          (f) => f.ext == settings.getString('format', 'mp4'),
          orElse: () => VideoContainer.mp4,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            ChipsGroup<VideoContainer>(
              title: 'الصيغة الجديدة',
              options: VideoContainer.values,
              selected: format,
              labelOf: (f) => f.label,
              onSelected: (f) => settings.set('format', f.ext),
            ),
            const SizedBox(height: 10),
            Text(
              'التحويل بيتم بجودة عالية H.264 + AAC عشان يشتغل في أي مشغّل.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final format = VideoContainer.values.firstWhere(
          (f) => f.ext == settings.getString('format', 'mp4'),
          orElse: () => VideoContainer.mp4,
        );
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'vid_convert',
          title: 'تحويل الفيديو',
          kind: 'video',
          prefix: 'video_convert',
          ext: format.ext,
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تحويل الفيديو إلى ${format.ext.toUpperCase()}',
          args: FfmpegArgs.convertVideo(
            input: file.path,
            output: kOutputPlaceholder,
            format: format,
            hasAudio: info.hasAudio,
          ),
        );
      },
    );
  }
}
