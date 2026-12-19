import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_aspect»: social sizes with blurred-pad or crop fill, as v3.
/// [presetSize]/[presetMode] implement the «ريلز/تيك توك 9:16 بخلفية
/// ضبابية» preset: applied once over any saved settings.
class VideoAspectTool extends StatefulWidget {
  const VideoAspectTool({
    super.key,
    this.initialFile,
    this.presetSize,
    this.presetMode,
  });

  final PickedFile? initialFile;
  final AspectPreset? presetSize;
  final AspectMode? presetMode;

  @override
  State<VideoAspectTool> createState() => _VideoAspectToolState();
}

class _VideoAspectToolState extends State<VideoAspectTool> {
  final _preset = PresetApplier();

  @override
  void dispose() {
    _preset.dispose();
    super.dispose();
  }

  AspectPreset _size(ToolSettingsController s) =>
      AspectPreset.values.firstWhere(
        (p) => p.name == s.getString('preset', 'vertical9x16'),
        orElse: () => AspectPreset.vertical9x16,
      );

  AspectMode _mode(ToolSettingsController s) => AspectMode.values.firstWhere(
    (m) => m.name == s.getString('mode', 'padBlur'),
    orElse: () => AspectMode.padBlur,
  );

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_aspect')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تطبيق المقاس',
      runIcon: Icons.aspect_ratio_rounded,
      initialFiles: [?widget.initialFile],
      defaultSettings: const {'preset': 'vertical9x16', 'mode': 'padBlur'},
      settingsBuilder: (context, settings, files) {
        if (widget.presetSize != null || widget.presetMode != null) {
          _preset.apply(settings, {
            if (widget.presetSize != null) 'preset': widget.presetSize!.name,
            if (widget.presetMode != null) 'mode': widget.presetMode!.name,
          });
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            if (widget.presetSize == AspectPreset.vertical9x16 &&
                widget.presetMode == AspectMode.padBlur)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: WarningText(
                  'قالب ريلز/تيك توك جاهز: 9:16 بخلفية ضبابية من نفس الفيديو.',
                ),
              ),
            ChipsGroup<AspectPreset>(
              title: 'المقاس',
              options: AspectPreset.values,
              selected: _size(settings),
              labelOf: (p) => p.label,
              onSelected: (p) => settings.set('preset', p.name),
            ),
            const SizedBox(height: 14),
            ChipsGroup<AspectMode>(
              title: 'طريقة التعبئة',
              options: const [AspectMode.padBlur, AspectMode.crop],
              selected: _mode(settings),
              labelOf: (m) => m == AspectMode.padBlur
                  ? 'تعبئة ضبابية (بدون قص)'
                  : 'قص وملء الشاشة',
              onSelected: (m) => settings.set('mode', m.name),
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
          toolId: 'vid_aspect',
          title: 'تغيير مقاس الفيديو',
          kind: 'video',
          prefix: 'video_aspect',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم تطبيق المقاس',
          args: FfmpegArgs.aspectPreset(
            input: file.path,
            output: kOutputPlaceholder,
            preset: _size(settings),
            mode: _mode(settings),
          ),
        );
      },
    );
  }
}

/// «vid_watermark»: logo image + corner basic; opacity/size advanced.
/// Same options/defaults as v3.
class VideoWatermarkTool extends StatefulWidget {
  const VideoWatermarkTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  State<VideoWatermarkTool> createState() => _VideoWatermarkToolState();
}

class _VideoWatermarkToolState extends State<VideoWatermarkTool> {
  PickedFile? _logo;

  static const _corners = <(WatermarkCorner, String)>[
    (WatermarkCorner.topRight, 'أعلى يمين'),
    (WatermarkCorner.topLeft, 'أعلى يسار'),
    (WatermarkCorner.bottomRight, 'أسفل يمين'),
    (WatermarkCorner.bottomLeft, 'أسفل يسار'),
  ];

  WatermarkCorner _corner(ToolSettingsController s) =>
      WatermarkCorner.values.firstWhere(
        (c) => c.name == s.getString('corner', 'bottomRight'),
        orElse: () => WatermarkCorner.bottomRight,
      );

  Future<void> _pickLogo() async {
    try {
      final picked = await pickImage();
      if (picked == null || !mounted) return;
      setState(() => _logo = picked);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار صورة اللوجو');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ToolScaffold(
      tool: toolById('vid_watermark')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'وضع العلامة المائية',
      runIcon: Icons.branding_watermark_rounded,
      initialFiles: [?widget.initialFile],
      defaultSettings: const {
        'corner': 'bottomRight',
        'opacity': 0.85,
        'size': 20.0,
      },
      settingsBuilder: (context, settings, files) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: files.firstOrNull),
            OutlinedButton.icon(
              onPressed: _pickLogo,
              icon: const Icon(Icons.image_rounded),
              label: Text(
                _logo == null ? 'اختيار صورة اللوجو' : 'تغيير صورة اللوجو',
              ),
            ),
            if (_logo != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(_logo!.path),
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
                      _logo!.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: WarningText('اختر صورة اللوجو الأول عشان نقدر ننفذ.'),
              ),
            const SizedBox(height: 16),
            ChipsGroup<WatermarkCorner>(
              title: 'مكان اللوجو',
              options: [for (final c in _corners) c.$1],
              selected: _corner(settings),
              labelOf: (c) => _corners.firstWhere((x) => x.$1 == c).$2,
              onSelected: (c) => settings.set('corner', c.name),
            ),
          ],
        );
      },
      advancedBuilder: (context, settings, files) {
        final opacity = settings
            .getDouble('opacity', 0.85)
            .clamp(0.1, 1.0)
            .toDouble();
        final size = settings.getDouble('size', 20).clamp(5.0, 50.0).toDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledSlider(
              label: 'وضوح اللوجو',
              valueText: '${(opacity * 100).round()}%',
              slider: Slider(
                value: opacity,
                min: 0.1,
                max: 1,
                divisions: 18,
                onChanged: (v) => settings.set('opacity', v),
              ),
            ),
            LabeledSlider(
              label: 'حجم اللوجو من عرض الفيديو',
              valueText: '${size.round()}%',
              slider: Slider(
                value: size,
                min: 5,
                max: 50,
                divisions: 45,
                onChanged: (v) => settings.set('size', v),
              ),
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final logo = _logo;
        if (logo == null) {
          showSnack(context, 'اختر صورة اللوجو الأول.', error: true);
          return;
        }
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'vid_watermark',
          title: 'وضع العلامة المائية',
          kind: 'video',
          prefix: 'video_watermark',
          ext: 'mp4',
          expectedDurationSec: info.durationSec > 0 ? info.durationSec : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم وضع العلامة المائية',
          args: FfmpegArgs.watermarkOverlay(
            input: file.path,
            imageInput: logo.path,
            output: kOutputPlaceholder,
            corner: _corner(settings),
            opacity: settings
                .getDouble('opacity', 0.85)
                .clamp(0.1, 1.0)
                .toDouble(),
            sizePercent: settings
                .getDouble('size', 20)
                .clamp(5.0, 50.0)
                .toDouble(),
          ),
        );
      },
    );
  }
}
