import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' show PdfPageSize;

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../../scanner/crop_overlay.dart';
import '../tools/pdf_tool_common.dart';
import '../tools/pdf_tool_widgets.dart';
import 'smart_base.dart';
import 'smart_service.dart';

/// pdf_crop_pages — crop every page by the same handles on a live
/// preview, optionally re-paging onto A4 / Letter. Extends the
/// existing pdf_resize_pages (size only) with real cropping instead
/// of duplicating it.
class PdfCropPagesTool extends PdfToolWidget {
  const PdfCropPagesTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfCropPagesTool> createState() => _PdfCropPagesToolState();
}

class _PdfCropPagesToolState extends SmartToolState<PdfCropPagesTool> {
  CropRect _crop = (left: 0.06, top: 0.06, right: 0.94, bottom: 0.94);
  int _previewPage = 0;

  @override
  String get toolId => 'pdf_crop_pages';
  @override
  String get runLabel => 'اقتصاص كل الصفحات وحفظ';
  @override
  IconData get runIcon => Icons.crop_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'target': 'keep'};

  @override
  void onFileChanged(PickedFile? file) => _previewPage = 0;

  ui.Size? _targetSize(String target) => switch (target) {
    'a4' => PdfPageSize.a4,
    'letter' => PdfPageSize.letter,
    _ => null,
  };

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final target = settings.getString('target', 'keep');
    final total = pages ?? 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (file != null) ...[
          SmartPagePreview(
            path: file.path,
            pageIndex: _previewPage.clamp(0, total - 1),
            overlay: (context, size) => CropHandlesOverlay(
              rect: _crop,
              onChanged: (r) => setState(() => _crop = r),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'الصفحة السابقة',
                onPressed: _previewPage > 0
                    ? () => setState(() => _previewPage--)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              Text('معاينة صفحة ${_previewPage + 1} من $total'),
              IconButton(
                tooltip: 'الصفحة التالية',
                onPressed: _previewPage < total - 1
                    ? () => setState(() => _previewPage++)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _crop = kFullCrop),
                icon: const Icon(Icons.crop_free_rounded),
                label: const Text('بدون قص'),
              ),
            ],
          ),
          hintText(
            context,
            'اسحب المقابض لقص الحواف، واسحب من جوه المستطيل '
            'لتحريكه. نفس القص هيتطبق على كل الصفحات.',
          ),
          const SizedBox(height: 12),
        ],
        sectionLabel(context, 'مقاس الصفحات بعد الاقتصاص'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value) in const [
              ('نفس المقاس المقصوص', 'keep'),
              ('A4', 'a4'),
              ('Letter', 'letter'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: target == value,
                onSelected: (_) => settings.set('target', value),
              ),
          ],
        ),
        const SizedBox(height: 8),
        hintText(
          context,
          target == 'keep'
              ? 'الصفحة هتصغر على قد الجزء المقصوص بالظبط.'
              : 'الجزء المقصوص هيتمدد عشان يملأ مقاس '
                    '${target == 'a4' ? 'A4' : 'Letter'} بالكامل.',
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final isFull =
        _crop.left <= 0.001 &&
        _crop.top <= 0.001 &&
        _crop.right >= 0.999 &&
        _crop.bottom >= 0.999;
    final target = _targetSize(settings.getString('target', 'keep'));
    if (isFull && target == null) {
      snack('حرّك مقابض الاقتصاص أو اختر مقاسًا جديدًا الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'اقتصاص الصفحات',
      resultTitle: 'تم اقتصاص الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) => SmartPdfService.instance.cropPages(
        files.first.path,
        leftFrac: _crop.left,
        topFrac: _crop.top,
        rightFrac: _crop.right,
        bottomFrac: _crop.bottom,
        targetSize: target,
        password: password,
        onProgress: (p, stage) => ctx.reportProgress(p, stage: stage),
      ),
    );
  }
}
