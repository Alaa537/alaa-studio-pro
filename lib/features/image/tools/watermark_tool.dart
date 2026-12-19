import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'tool_widgets.dart';

/// img_watermark — draggable logo snapped to the corners image_ops
/// supports (drag converts to the nearest corner parameter); multiple
/// photos run as one aggregated batch job («3 من 8»).

class WatermarkTool extends StatefulWidget {
  const WatermarkTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<WatermarkTool> createState() => _WatermarkToolState();
}

class _WatermarkToolState extends State<WatermarkTool> {
  PickedFile? _logoFile;
  double _logoAspect = 1;
  Offset? _dragCenter;

  ToolDef get _tool => toolById('img_watermark')!;

  static const _corners = <(String, String)>[
    ('تحت يمين', 'bottomRight'),
    ('تحت شمال', 'bottomLeft'),
    ('فوق يمين', 'topRight'),
    ('فوق شمال', 'topLeft'),
    ('في النص', 'center'),
  ];

  Future<void> _pickLogo() async {
    try {
      final file = await pickImage();
      if (file == null || !mounted) return;
      final size = await compute(opImageSize, {
        'bytes': await imageBytes(file.path),
      });
      if (!mounted) return;
      setState(() {
        _logoFile = file;
        final w = size['width']! as int;
        final h = size['height']! as int;
        _logoAspect = h == 0 ? 1 : w / h;
        _dragCenter = null;
      });
    } catch (e) {
      if (mounted) {
        showSnack(context, imageErrorText(e, 'اختيار اللوجو'), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: _tool,
      fileType: FileType.image,
      extensions: kImageExtensions,
      allowMultiple: true,
      initialFiles: widget.initialFiles,
      fileStepTitle: 'اختر صورة أو أكثر',
      pickLabel: 'اضغط لاختيار الصور',
      runLabel: 'تركيب العلامة المائية',
      runIcon: Icons.branding_watermark_rounded,
      defaultSettings: const {
        'corner': 'bottomRight',
        'sizePct': 22.0,
        'opacity': 0.85,
        ...kExportDefaults,
      },
      settingsBuilder: _settings,
      advancedBuilder: (context, s, files) {
        final opacity = s.getDouble('opacity', 0.85);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ImageSliderRow(
              label: 'الشفافية',
              value: opacity,
              min: 0.1,
              max: 1,
              display: '${(opacity * 100).round()}%',
              onChanged: (v) => s.set('opacity', v),
            ),
            const Divider(height: 28),
            ExportSettingsSection(settings: s),
          ],
        );
      },
      onRun: _run,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final corner = s.getString('corner', 'bottomRight');
    final sizePct = s.getDouble('sizePct', 22);
    final opacity = s.getDouble('opacity', 0.85);
    final logo = _logoFile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey: 'wm|${logo?.path}|$corner|$sizePct|$opacity|$_dragCenter',
          compare: PreviewCompare.longPress,
          viewerTitle: 'معاينة العلامة المائية',
          overlayBuilder: (context, rect, original) {
            if (logo == null) return const SizedBox.shrink();
            final photoAspect = original == null || original.height == 0
                ? 1.0
                : original.width / original.height;
            final center =
                _dragCenter ??
                watermarkCornerCenter(
                  corner,
                  sizePct: sizePct,
                  logoAspect: _logoAspect,
                  photoAspect: photoAspect,
                );
            final logoW = rect.width * sizePct / 100;
            return Positioned(
              left: rect.left + center.dx * rect.width - logoW / 2,
              top:
                  rect.top +
                  center.dy * rect.height -
                  (logoW / _logoAspect) / 2,
              width: logoW,
              child: Opacity(
                opacity: opacity,
                child: Image.file(
                  File(logo.path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
            );
          },
          onPanUpdateNormalized: logo == null
              ? null
              : (pos, delta) => setState(() {
                  final current =
                      _dragCenter ??
                      watermarkCornerCenter(
                        corner,
                        sizePct: sizePct,
                        logoAspect: _logoAspect,
                      );
                  _dragCenter = Offset(
                    (current.dx + delta.dx).clamp(0.0, 1.0),
                    (current.dy + delta.dy).clamp(0.0, 1.0),
                  );
                }),
          onPanEnd: logo == null
              ? null
              : () {
                  final center = _dragCenter;
                  if (center != null) {
                    // image_ops only supports corners/center: snap the
                    // dragged position to the nearest supported corner.
                    s.set(
                      'corner',
                      nearestWatermarkCorner(
                        center,
                        sizePct: sizePct,
                        logoAspect: _logoAspect,
                      ),
                    );
                  }
                  setState(() => _dragCenter = null);
                },
        ),
        const SizedBox(height: 8),
        Text(
          logo == null
              ? 'اختر صورة اللوجو الأول، وبعدين اسحبه لمكانه على الصورة.'
              : 'اسحب اللوجو لأي ركن أو للنص، وهيتثبت في أقرب مكان.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _pickLogo,
          icon: const Icon(Icons.branding_watermark_rounded),
          label: Text(
            logo == null ? 'اختيار صورة اللوجو' : 'تغيير اللوجو',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (logo != null) ...[
          const SizedBox(height: 8),
          Text(
            logo.name,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 12),
        const ToolSectionLabel('مكان العلامة'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value) in _corners)
              ChoiceChip(
                label: Text(label),
                selected: corner == value,
                onSelected: (_) => s.set('corner', value),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ImageSliderRow(
          label: 'حجم اللوجو',
          value: sizePct,
          min: 5,
          max: 60,
          display: '${sizePct.round()}%',
          onChanged: (v) => s.set('sizePct', v),
        ),
        if (files.length > 1) ...[
          const SizedBox(height: 8),
          Text(
            'العلامة هتتركب على ${files.length} صورة كلهم بنفس الإعدادات.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final logo = _logoFile;
    if (logo == null) {
      showSnack(context, 'اختر صورة اللوجو الأول', error: true);
      return;
    }
    final corner = s.getString('corner', 'bottomRight');
    final sizePct = s.getDouble('sizePct', 22);
    final opacity = s.getDouble('opacity', 0.85);
    final export = readExport(s);
    final totalSize = files.fold(0, (a, f) => a + f.sizeBytes);
    await runImageJob(
      context,
      toolId: 'img_watermark',
      title: 'علامة مائية بصورة',
      resultTitle: files.length > 1
          ? 'تم تركيب العلامة على ${files.length} صورة'
          : 'تم تركيب العلامة المائية',
      originalSizeBytes: totalSize,
      onCommit: files.length == 1 ? widget.onCommit : null,
      commitInputPath: files.first.path,
      runner: (ctx) async {
        final logoBytes = await imageBytes(logo.path);
        final result = await runBatchToFiles(
          ctx,
          files: files,
          prefix: 'image_watermarked',
          extFor: (_) => export.format,
          stageVerb: 'جارٍ تركيب العلامة',
          process: (file) async => compute(opWatermarkImage, {
            'bytes': await imageBytes(file.path),
            'logoBytes': logoBytes,
            'corner': corner,
            'sizePct': sizePct,
            'opacity': opacity,
            'format': export.format,
            'quality': export.quality,
          }),
        );
        if (result.failed > 0 && mounted) {
          showSnack(
            context,
            'تم تركيب العلامة على ${result.ok} صورة، '
            'وفشلت ${result.failed} صورة.',
            error: true,
          );
        }
        return result.lastPath;
      },
    );
  }
}
