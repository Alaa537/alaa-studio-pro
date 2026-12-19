import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'filter_preview.dart';
import 'timeline_logic.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_cinema»: cinematic filters with a filtered frame preview.
/// The preview reuses the exact `-vf` chain from `FfmpegArgs`.
class VideoCinemaTool extends StatelessWidget {
  const VideoCinemaTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  CinemaFilter _filter(ToolSettingsController settings) =>
      CinemaFilter.values.firstWhere(
        (f) => f.name == settings.getString('filter', 'bw'),
        orElse: () => CinemaFilter.bw,
      );

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_cinema')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تطبيق الفلتر السينمائي',
      runIcon: Icons.movie_filter_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {'filter': 'bw'},
      settingsBuilder: (context, settings, files) {
        final filter = _filter(settings);
        final file = files.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (file == null)
              const Text('اختر فيديو الأول، وبعدين جرّب الفلاتر على المعاينة.')
            else
              MediaProbe(
                path: file.path,
                builder: (context, info) => FilterPreview(
                  path: file.path,
                  atSec: (info?.durationSec ?? 0) / 2,
                  vf: vfFromArgs(
                    FfmpegArgs.cinemaFilter(
                      input: file.path,
                      output: kOutputPlaceholder,
                      filter: filter,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            ChipsGroup<CinemaFilter>(
              title: 'الفلتر',
              options: CinemaFilter.values,
              selected: filter,
              labelOf: (f) => f.label,
              onSelected: (f) => settings.set('filter', f.name),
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
          toolId: 'vid_cinema',
          title: 'تطبيق الفلتر',
          kind: 'video',
          prefix: 'video_cinema',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تطبيق الفلتر السينمائي',
          args: FfmpegArgs.cinemaFilter(
            input: file.path,
            output: kOutputPlaceholder,
            filter: _filter(settings),
            hasAudio: info.hasAudio,
          ),
        );
      },
    );
  }
}

/// «vid_enhance»: brightness/contrast/saturation basic, sharpen/denoise
/// advanced, filtered frame preview. Same options/defaults as v3.
class VideoEnhanceTool extends StatelessWidget {
  const VideoEnhanceTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  List<String> _args(String input, ToolSettingsController s, bool hasAudio) {
    return FfmpegArgs.enhance(
      input: input,
      output: kOutputPlaceholder,
      brightness: s.getDouble('brightness', 0).clamp(-0.4, 0.4).toDouble(),
      contrast: s.getDouble('contrast', 1).clamp(0.6, 1.4).toDouble(),
      saturation: s.getDouble('saturation', 1.15).clamp(0.0, 2.0).toDouble(),
      sharpen: s.getBool('sharpen', false),
      denoise: s.getBool('denoise', false),
      hasAudio: hasAudio,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_enhance')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تحسين وحفظ',
      runIcon: Icons.auto_fix_high_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {
        'brightness': 0.0,
        'contrast': 1.0,
        'saturation': 1.15,
        'sharpen': false,
        'denoise': false,
      },
      settingsBuilder: (context, settings, files) {
        final file = files.firstOrNull;
        final brightness = settings
            .getDouble('brightness', 0)
            .clamp(-0.4, 0.4)
            .toDouble();
        final contrast = settings
            .getDouble('contrast', 1)
            .clamp(0.6, 1.4)
            .toDouble();
        final saturation = settings
            .getDouble('saturation', 1.15)
            .clamp(0.0, 2.0)
            .toDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (file == null)
              const Text('اختر فيديو الأول، وبعدين ظبط الصورة على المعاينة.')
            else
              MediaProbe(
                path: file.path,
                builder: (context, info) => FilterPreview(
                  path: file.path,
                  atSec: (info?.durationSec ?? 0) / 2,
                  vf: vfFromArgs(_args(file.path, settings, true)),
                ),
              ),
            const SizedBox(height: 16),
            LabeledSlider(
              label: 'السطوع',
              valueText: '${(brightness * 100).round()}',
              slider: Slider(
                value: brightness,
                min: -0.4,
                max: 0.4,
                divisions: 40,
                onChanged: (v) => settings.set('brightness', v),
              ),
            ),
            LabeledSlider(
              label: 'التباين',
              valueText: contrast.toStringAsFixed(2),
              slider: Slider(
                value: contrast,
                min: 0.6,
                max: 1.4,
                divisions: 40,
                onChanged: (v) => settings.set('contrast', v),
              ),
            ),
            LabeledSlider(
              label: 'تشبع الألوان',
              valueText: saturation.toStringAsFixed(2),
              slider: Slider(
                value: saturation,
                min: 0,
                max: 2,
                divisions: 40,
                onChanged: (v) => settings.set('saturation', v),
              ),
            ),
          ],
        );
      },
      advancedBuilder: (context, settings, files) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('حدة إضافية (Sharpen)'),
              value: settings.getBool('sharpen', false),
              onChanged: (v) => settings.set('sharpen', v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تقليل التشويش (Denoise)'),
              subtitle: const Text('مفيد للتصوير الليلي، وبياخد وقت أطول'),
              value: settings.getBool('denoise', false),
              onChanged: (v) => settings.set('denoise', v),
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
          toolId: 'vid_enhance',
          title: 'تحسين الصورة',
          kind: 'video',
          prefix: 'video_enhanced',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تحسين الصورة',
          args: _args(file.path, settings, info.hasAudio),
        );
      },
    );
  }
}

/// «vid_crop»: per-side percentage crop with presets and a cropped
/// frame preview. Same options/defaults as v3.
class VideoCropTool extends StatelessWidget {
  const VideoCropTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  double _side(ToolSettingsController s, String key) =>
      s.getDouble(key, 0).clamp(0.0, 40.0).toDouble();

  List<String> _args(String input, ToolSettingsController s, bool hasAudio) {
    return FfmpegArgs.crop(
      input: input,
      output: kOutputPlaceholder,
      leftPct: _side(s, 'left'),
      rightPct: _side(s, 'right'),
      topPct: _side(s, 'top'),
      bottomPct: _side(s, 'bottom'),
      hasAudio: hasAudio,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_crop')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'اقتصاص وحفظ',
      runIcon: Icons.crop_rounded,
      initialFiles: [?initialFile],
      defaultSettings: const {
        'left': 0.0,
        'right': 0.0,
        'top': 0.0,
        'bottom': 0.0,
      },
      settingsBuilder: (context, settings, files) {
        final file = files.firstOrNull;
        Widget side(String label, String key) => LabeledSlider(
          label: label,
          valueText: '${_side(settings, key).round()}%',
          slider: Slider(
            value: _side(settings, key),
            min: 0,
            max: 40,
            divisions: 40,
            onChanged: (v) => settings.set(key, v),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (file == null)
              const Text('اختر فيديو الأول، وبعدين حدّد نسب القص من كل جهة.')
            else
              MediaProbe(
                path: file.path,
                builder: (context, info) {
                  final outW = info == null
                      ? null
                      : (info.width *
                                (1 -
                                    (_side(settings, 'left') +
                                            _side(settings, 'right')) /
                                        100))
                            .round();
                  final outH = info == null
                      ? null
                      : (info.height *
                                (1 -
                                    (_side(settings, 'top') +
                                            _side(settings, 'bottom')) /
                                        100))
                            .round();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilterPreview(
                        path: file.path,
                        atSec: (info?.durationSec ?? 0) / 2,
                        vf: vfFromArgs(_args(file.path, settings, true)),
                      ),
                      if (outW != null && outH != null && outW > 0 && outH > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'المقاس بعد القص تقريبًا: $outW×$outH',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 16),
            side('قص من الشمال', 'left'),
            side('قص من اليمين', 'right'),
            side('قص من فوق', 'top'),
            side('قص من تحت', 'bottom'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('تقريب 10% من كل جهة'),
                  selected: false,
                  onSelected: (_) {
                    for (final k in ['left', 'right', 'top', 'bottom']) {
                      settings.set(k, 10.0);
                    }
                  },
                ),
                ChoiceChip(
                  label: const Text('إزالة شريط أسود فوق وتحت'),
                  selected: false,
                  onSelected: (_) {
                    settings.set('top', 12.0);
                    settings.set('bottom', 12.0);
                    settings.set('left', 0.0);
                    settings.set('right', 0.0);
                  },
                ),
                ChoiceChip(
                  label: const Text('تصفير'),
                  selected: false,
                  onSelected: (_) {
                    for (final k in ['left', 'right', 'top', 'bottom']) {
                      settings.set(k, 0.0);
                    }
                  },
                ),
              ],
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
          toolId: 'vid_crop',
          title: 'اقتصاص الفيديو',
          kind: 'video',
          prefix: 'video_crop',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم اقتصاص الفيديو',
          args: _args(file.path, settings, info.hasAudio),
        );
      },
    );
  }
}
