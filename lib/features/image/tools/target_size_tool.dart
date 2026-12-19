import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'tool_widgets.dart';

/// img_target_size — compress to a target size, multiple images as one
/// aggregated batch job. Optionally opened with the «للإيميل (حجم صغير)»
/// preset (ImageToolPreset.emailSmall): 200KB pre-applied, overriding
/// the remembered setting until the user picks another size. A
/// single-image run adopts into the studio session (v3 committed it).

/// img_target_size, optionally opened with the «للإيميل (حجم صغير)»
/// preset (see ImageToolPreset.emailSmall): target 200KB pre-applied,
/// overriding the remembered setting until the user picks another size.
class TargetSizeTool extends StatefulWidget {
  const TargetSizeTool({
    super.key,
    this.initialFiles = const [],
    this.onCommit,
    this.preset,
  });

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;
  final ImageToolPreset? preset;

  @override
  State<TargetSizeTool> createState() => _TargetSizeToolState();
}

class _TargetSizeToolState extends State<TargetSizeTool> {
  int? _presetKb;

  @override
  void initState() {
    super.initState();
    _presetKb = widget.preset?.targetKb;
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('img_target_size')!,
      fileType: FileType.image,
      extensions: kImageExtensions,
      allowMultiple: true,
      initialFiles: widget.initialFiles,
      fileStepTitle: 'اختر صورة أو أكثر',
      pickLabel: 'اضغط لاختيار الصور',
      runLabel: 'ضغط للحجم المطلوب',
      runIcon: Icons.data_usage_rounded,
      defaultSettings: const {'targetKb': 200},
      settingsBuilder: _settings,
      advancedBuilder: _advanced,
      onRun: _run,
    );
  }

  int _effectiveKb(ToolSettingsController s) =>
      _presetKb ?? s.getInt('targetKb', 200);

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final targetKb = _effectiveKb(s);
    final currentKb = files.isEmpty
        ? 0
        : (files.first.sizeBytes / 1024).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.preset != null && _presetKb != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: context.palette.gold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: context.palette.gold.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.mark_email_read_rounded,
                  color: context.palette.gold,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'قالب «${widget.preset!.label}» جاهز: ضغط لأقل من '
                    '${_presetKb}KB. اختر صورة واضغط تنفيذ.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (files.isNotEmpty)
          ToolPreview(
            filePath: files.first.path,
            cacheKey: 'target|$targetKb',
            viewerTitle: 'معاينة الضغط',
            render: (proxy) => compute(opCompressToTarget, {
              'bytes': proxy.bytes,
              'targetKb': targetKb,
            }),
          ),
        const SizedBox(height: 14),
        const ToolSectionLabel('الحجم المستهدف'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kb in const [50, 100, 200, 500, 1024])
              ChoiceChip(
                label: Text(kb >= 1024 ? '1MB' : '${kb}KB'),
                selected: targetKb == kb,
                onSelected: (_) => setState(() {
                  _presetKb = null;
                  s.set('targetKb', kb);
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          files.isEmpty
              ? 'هنقلل الجودة الأول، ولو لسه كبيرة هنصغّر الأبعاد شوية. '
                    'النتيجة JPG.'
              : 'حجم أول صورة حاليًا تقريبًا: ${currentKb}KB. '
                    'هنقلل الجودة الأول، ولو لسه كبيرة هنصغّر الأبعاد '
                    'شوية. النتيجة JPG'
                    '${files.length > 1 ? ' لكل ${files.length} صورة' : ''}.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _advanced(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final targetKb = _effectiveKb(s);
    return ImageSliderRow(
      label: 'حجم مخصص',
      value: targetKb.toDouble(),
      min: 20,
      max: 2048,
      display: '${targetKb}KB',
      onChanged: (v) => setState(() {
        _presetKb = null;
        s.set('targetKb', v.round());
      }),
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) {
    final targetKb = _effectiveKb(s);
    return runBatchImageJob(
      context,
      toolId: 'img_target_size',
      title: 'ضغط الصور لحجم معين',
      files: files,
      prefix: 'image_compressed',
      extFor: (_) => 'jpg',
      resultTitle: 'تم الضغط للحجم المطلوب',
      stageVerb: 'جارٍ ضغط الصور',
      onCommit: widget.onCommit,
      process: (file) async => compute(opCompressToTarget, {
        'bytes': await imageBytes(file.path),
        'targetKb': targetKb,
      }),
    );
  }
}
