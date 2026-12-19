import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'tool_widgets.dart';

/// img_collage — 2–4 images on one canvas (same layouts as v3).
/// Live preview renders the collage from proxies; the job re-renders at
/// full resolution. Picking more than 4 keeps the first 4 (v3 behavior)
/// and says so.
class CollageTool extends StatefulWidget {
  const CollageTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<CollageTool> createState() => _CollageToolState();
}

class _CollageToolState extends State<CollageTool> {
  ToolDef get _tool => toolById('img_collage')!;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: _tool,
      fileType: FileType.image,
      extensions: kImageExtensions,
      allowMultiple: true,
      minFiles: 2,
      initialFiles: widget.initialFiles,
      fileStepTitle: 'اختر من صورتين لأربع صور',
      pickLabel: 'اضغط لاختيار صور الكولاج',
      runLabel: 'إنشاء الكولاج',
      runIcon: Icons.grid_view_rounded,
      defaultSettings: const {
        'gap': 12.0,
        'bgArgb': 0xFF0B0E1A,
        ...kExportDefaults,
      },
      settingsBuilder: _settings,
      advancedBuilder: _advanced,
      onRun: _run,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final gap = s.getDouble('gap', 12);
    final bg = Color(s.getInt('bgArgb', 0xFF0B0E1A));
    final used = files.take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (used.length >= 2)
          LivePreview(
            cacheKey:
                'collage|${used.map((f) => f.path).join(',')}|$gap|'
                '${bg.toARGB32()}',
            originalKey: used.first.path,
            loadOriginal: () => imageProxy(used.first.path),
            compare: PreviewCompare.none,
            viewerTitle: 'معاينة الكولاج',
            render: (_) async {
              final proxies = <Uint8List>[];
              for (final f in used) {
                proxies.add((await imageProxy(f.path)).bytes);
              }
              return compute(opMakeCollage, {
                'images': proxies,
                'gap': gap.round(),
                'bgArgb': bg.toARGB32(),
                'format': 'jpg',
                'quality': 85,
              });
            },
          )
        else
          Text(
            'اختار صورتين على الأقل وهتظهر معاينة الكولاج هنا. '
            'الكولاج بياخد 4 صور بالكتير.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        if (files.length > 4) ...[
          const SizedBox(height: 8),
          Text(
            'اخترت ${files.length} صورة — هنستخدم أول 4 بس في الكولاج.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 12),
        ImageSliderRow(
          label: 'المسافة بين الصور',
          value: gap,
          min: 0,
          max: 48,
          display: '${gap.round()}px',
          onChanged: (v) => s.set('gap', v),
        ),
      ],
    );
  }

  Widget _advanced(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final bg = Color(s.getInt('bgArgb', 0xFF0B0E1A));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToolSectionLabel('لون خلفية الكولاج'),
        ImageColorRow(
          selected: bg,
          onPick: (c) => s.set('bgArgb', c.toARGB32()),
        ),
        const Divider(height: 28),
        ExportSettingsSection(settings: s),
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final used = files.take(4).toList();
    if (files.length > 4) {
      showSnack(context, 'الكولاج بياخد 4 صور بالكتير، خدنا أول 4.');
    }
    final gap = s.getDouble('gap', 12).round();
    final bgArgb = s.getInt('bgArgb', 0xFF0B0E1A);
    final export = readExport(s);
    final totalSize = used.fold(0, (a, f) => a + f.sizeBytes);
    await runImageJob(
      context,
      toolId: 'img_collage',
      title: 'كولاج صور',
      resultTitle: 'تم إنشاء الكولاج',
      originalSizeBytes: totalSize,
      onCommit: widget.onCommit,
      commitInputPath: used.first.path,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تجهيز صور الكولاج…');
        final images = <Uint8List>[];
        for (final f in used) {
          if (ctx.isCancelled) throw const JobCancelledException();
          images.add(await imageBytes(f.path));
        }
        return runOpToFile(
          ctx,
          op: opMakeCollage,
          args: {
            'images': images,
            'gap': gap,
            'bgArgb': bgArgb,
            'format': export.format,
            'quality': export.quality,
          },
          prefix: 'image_collage',
          ext: export.format,
          stage: 'جارٍ إنشاء الكولاج…',
        );
      },
    );
  }
}
