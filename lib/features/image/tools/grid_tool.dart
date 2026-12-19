import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'tool_widgets.dart';

/// img_grid_split (multi-tile output, registered tile by tile) and
/// img_watermark (draggable logo snapped to the corners image_ops
/// supports; multiple photos run as one aggregated batch job).

class GridSplitTool extends StatelessWidget {
  const GridSplitTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  static const _presets = <(String, int, int)>[
    ('3×1 — بانوراما', 3, 1),
    ('3×2 — 6 مربعات', 3, 2),
    ('3×3 — شبكة كاملة', 3, 3),
  ];

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('img_grid_split')!,
      fileType: FileType.image,
      extensions: kImageExtensions,
      initialFiles: initialFiles,
      fileStepTitle: 'اختر الصورة',
      pickLabel: 'اضغط لاختيار صورة',
      runLabel: 'تقسيم وحفظ المربعات',
      runIcon: Icons.grid_view_rounded,
      defaultSettings: const {'cols': 3, 'rows': 3, ...kExportDefaults},
      settingsBuilder: (context, s, files) {
        final cols = s.getInt('cols', 3);
        final rows = s.getInt('rows', 3);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'grid|$cols|$rows',
              compare: PreviewCompare.none,
              viewerTitle: 'معاينة التقسيم',
              overlayBuilder: (context, rect, _) => Positioned.fromRect(
                rect: rect,
                child: CustomPaint(
                  painter: _GridLinesPainter(cols: cols, rows: rows),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const ToolSectionLabel('شكل الشبكة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, c, r) in _presets)
                  ChoiceChip(
                    label: Text(label),
                    selected: cols == c && rows == r,
                    onSelected: (_) {
                      s.set('cols', c);
                      s.set('rows', r);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'المربعات هتتحفظ في مكتبتي بالترتيب. عند النشر في '
              'إنستجرام، انشر من آخر مربع لأول مربع عشان الشبكة تظهر صح.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
      advancedBuilder: (context, s, files) {
        final cols = s.getInt('cols', 3);
        final rows = s.getInt('rows', 3);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ImageSliderRow(
              label: 'الأعمدة',
              value: cols.toDouble(),
              min: 1,
              max: 4,
              display: '$cols',
              onChanged: (v) => s.set('cols', v.round()),
            ),
            ImageSliderRow(
              label: 'الصفوف',
              value: rows.toDouble(),
              min: 1,
              max: 4,
              display: '$rows',
              onChanged: (v) => s.set('rows', v.round()),
            ),
            const Divider(height: 28),
            ExportSettingsSection(settings: s),
          ],
        );
      },
      onRun: (files, s) => _run(context, files, s),
    );
  }

  Future<void> _run(
    BuildContext context,
    List<PickedFile> files,
    ToolSettingsController s,
  ) async {
    final input = files.first;
    final cols = s.getInt('cols', 3);
    final rows = s.getInt('rows', 3);
    if (cols * rows < 2) {
      showSnack(context, 'الشبكة لازم تكون من قطعتين على الأقل', error: true);
      return;
    }
    final export = readExport(s);
    await runImageJob(
      context,
      toolId: 'img_grid_split',
      title: 'تقسيم شبكة إنستجرام',
      resultTitle: 'تم إنشاء ${cols * rows} مربع',
      originalSizeBytes: input.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تقسيم الصورة…');
        final tiles = await compute(opGridSplit, {
          'bytes': await imageBytes(input.path),
          'cols': cols,
          'rows': rows,
          'format': export.format,
          'quality': export.quality,
        });
        final created = <OutputRecord>[];
        try {
          for (var i = 0; i < tiles.length; i++) {
            if (ctx.isCancelled) throw const JobCancelledException();
            ctx.reportProgress(
              (i + 1) / tiles.length,
              stage:
                  'جارٍ حفظ المربعات… ${batchStageLabel(i + 1, tiles.length)}',
            );
            final file = await writeImageOutput(
              tiles[i],
              'grid_${i + 1}_of_${tiles.length}',
              export.format,
            );
            created.add(await AppState.instance.registerOutput(file, 'image'));
            ctx.setOutputPath(file.path);
          }
        } on JobCancelledException {
          for (final rec in created) {
            await AppState.instance.removeOutput(rec, deleteFile: true);
          }
          rethrow;
        }
        return created.last.path;
      },
    );
  }
}

class _GridLinesPainter extends CustomPainter {
  const _GridLinesPainter({required this.cols, required this.rows});

  final int cols;
  final int rows;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 2;
    for (var c = 1; c < cols; c++) {
      final x = size.width * c / cols;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var r = 1; r < rows; r++) {
      final y = size.height * r / rows;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridLinesPainter old) =>
      old.cols != cols || old.rows != rows;
}
