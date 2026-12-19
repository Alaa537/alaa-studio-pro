import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'tool_widgets.dart';

/// img_batch, img_convert, img_target_size — all three accept multiple
/// images and run as ONE JobManager job with aggregated progress
/// («3 من 8»); cancelling deletes the outputs created so far.
/// Single-image runs of target-size still adopt into the studio session
/// (v3 committed it); convert/batch saved separately in v3 and still do.

class BatchTool extends StatelessWidget {
  const BatchTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('img_batch')!,
      fileType: FileType.image,
      extensions: kImageExtensions,
      allowMultiple: true,
      initialFiles: initialFiles,
      fileStepTitle: 'اختر مجموعة الصور',
      pickLabel: 'اضغط لاختيار مجموعة صور',
      runLabel: 'معالجة وحفظ الكل',
      runIcon: Icons.burst_mode_rounded,
      defaultSettings: const {'percent': 50.0, 'quality': 85, 'format': 'jpg'},
      settingsBuilder: (context, s, files) {
        final percent = s.getDouble('percent', 50);
        final quality = s.getInt('quality', 85);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (files.isNotEmpty)
              ToolPreview(
                filePath: files.first.path,
                cacheKey: 'batch|$percent|$quality',
                viewerTitle: 'معاينة أول صورة',
                render: (proxy) => compute(opResize, {
                  'bytes': proxy.bytes,
                  'scalePercent': percent.clamp(5, 100),
                  'format': 'jpg',
                  'quality': quality,
                }),
              ),
            const SizedBox(height: 12),
            ImageSliderRow(
              label: 'تصغير الحجم إلى',
              value: percent,
              min: 10,
              max: 100,
              display: '${percent.round()}%',
              onChanged: (v) => s.set('percent', v),
            ),
            ImageSliderRow(
              label: 'جودة الحفظ',
              value: quality.toDouble(),
              min: 40,
              max: 100,
              display: '$quality',
              onChanged: (v) => s.set('quality', v.round()),
            ),
            const SizedBox(height: 8),
            Text(
              files.length > 1
                  ? 'المعاينة لأول صورة بس، والإعدادات هتتطبق على '
                        '${files.length} صورة كلهم.'
                  : 'كل صورة هتتحفظ في مكتبتي بعد المعالجة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
      advancedBuilder: (context, s, files) {
        final format = s.getString('format', 'jpg');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ToolSectionLabel('صيغة الحفظ'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in const ['jpg', 'png', 'webp'])
                  ChoiceChip(
                    label: Text(f.toUpperCase()),
                    selected: format == f,
                    onSelected: (_) => s.set('format', f),
                  ),
              ],
            ),
          ],
        );
      },
      onRun: (files, s) {
        final percent = s.getDouble('percent', 50);
        final quality = s.getInt('quality', 85);
        final format = s.getString('format', 'jpg');
        return runBatchImageJob(
          context,
          toolId: 'img_batch',
          title: 'معالجة مجموعة صور',
          files: files,
          prefix: 'batch',
          extFor: (_) => format,
          resultTitle: 'تمت معالجة المجموعة',
          stageVerb: 'جارٍ معالجة الصور',
          process: (file) async => compute(opResize, {
            'bytes': await imageBytes(file.path),
            'scalePercent': percent,
            'format': format,
            'quality': quality,
          }),
        );
      },
    );
  }
}

class ConvertTool extends StatelessWidget {
  const ConvertTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  static const _formats = <(String, String)>[
    ('jpg', 'JPG — حجم صغير'),
    ('png', 'PNG — جودة كاملة'),
    ('webp', 'WebP — أصغر بجودة عالية'),
    ('bmp', 'BMP — بدون ضغط'),
  ];

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('img_convert')!,
      fileType: FileType.image,
      extensions: kImageExtensions,
      allowMultiple: true,
      initialFiles: initialFiles,
      fileStepTitle: 'اختر صورة أو أكثر',
      pickLabel: 'اضغط لاختيار الصور',
      runLabel: 'تحويل ومسح البيانات وحفظ',
      runIcon: Icons.swap_horiz_rounded,
      defaultSettings: const {'targetFormat': 'webp', 'quality': 92},
      settingsBuilder: (context, s, files) {
        final format = s.getString('targetFormat', 'webp');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (files.isNotEmpty)
              ToolPreview(
                filePath: files.first.path,
                cacheKey: 'convert|$format',
                viewerTitle: 'معاينة الصورة',
              ),
            const SizedBox(height: 14),
            const ToolSectionLabel('الصيغة الجديدة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in _formats)
                  ChoiceChip(
                    label: Text(label),
                    selected: format == value,
                    onSelected: (_) => s.set('targetFormat', value),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'التحويل بيمسح بيانات EXIF المخفية (الموقع، نوع الكاميرا، '
              'وقت التصوير) — خصوصيتك محفوظة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (files.length > 1) ...[
              const SizedBox(height: 8),
              Text(
                'هيتم تحويل ${files.length} صورة كلهم لنفس الصيغة.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        );
      },
      advancedBuilder: (context, s, files) {
        final quality = s.getInt('quality', 92);
        return ImageSliderRow(
          label: 'الجودة',
          value: quality.toDouble(),
          min: 40,
          max: 100,
          display: '$quality',
          onChanged: (v) => s.set('quality', v.round()),
        );
      },
      onRun: (files, s) {
        final format = s.getString('targetFormat', 'webp');
        final quality = s.getInt('quality', 92);
        return runBatchImageJob(
          context,
          toolId: 'img_convert',
          title: 'تحويل صيغة الصور',
          files: files,
          prefix: 'image_converted',
          extFor: (_) => format,
          resultTitle: 'تم التحويل ومسح البيانات',
          stageVerb: 'جارٍ تحويل الصور',
          process: (file) async => compute(opConvertFormat, {
            'bytes': await imageBytes(file.path),
            'targetFormat': format,
            'quality': quality,
          }),
        );
      },
    );
  }
}
