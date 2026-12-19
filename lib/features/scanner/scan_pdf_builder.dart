import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../core/app_state.dart';
import '../pdf/smart/smart_logic.dart';
import 'scan_draft_store.dart';
import 'scan_image_ops.dart';
import 'scan_models.dart';

/// Turns a scanner draft into a PDF (v5 part 3): each page is
/// processed (rotate → crop → enhance → JPEG) in a compute isolate,
/// then laid out on A4 (orientation follows the page) inside the
/// chosen margin, or on a fit-to-image page. The output file carries
/// the draft title as its real file name.
Future<File> buildScanPdf(
  ScanDraft draft, {
  void Function(double? progress, String stage)? onProgress,
  bool Function()? isCancelled,
}) async {
  if (draft.pages.isEmpty) {
    throw const FormatException('المسودة فاضية. صوّر صفحة واحدة على الأقل.');
  }
  final tier = kScanQualityTiers[draft.qualityIndex.clamp(
    0,
    kScanQualityTiers.length - 1,
  )];
  final doc = PdfDocument();
  doc.pageSettings.margins.all = 0;
  doc.documentInformation.title = draft.title;
  try {
    for (var i = 0; i < draft.pages.length; i++) {
      if (isCancelled?.call() ?? false) {
        throw const FormatException('تم إلغاء العملية');
      }
      onProgress?.call(
        (i + 1) / (draft.pages.length + 1),
        'جارٍ معالجة صفحة ${i + 1} من ${draft.pages.length}…',
      );
      final page = draft.pages[i];
      final source = await ScanDraftStore.instance.pageFile(draft.id, page);
      final processed = await compute(opProcessScanPage, {
        'bytes': await source.readAsBytes(),
        'page': page.toJson(),
        'maxWidth': tier.$2,
        'jpegQuality': tier.$3,
      });
      final bitmap = PdfBitmap(processed);
      final aspect = bitmap.width / bitmap.height;
      final Size pageSize;
      final Rect drawRect;
      if (draft.pageSize == ScanPageSize.a4) {
        // A4 in points, landscape when the page is landscape.
        pageSize = aspect >= 1
            ? const Size(841.89, 595.28)
            : const Size(595.28, 841.89);
        final margin = draft.marginPt.clamp(0, 72).toDouble();
        final availW = pageSize.width - margin * 2;
        final availH = pageSize.height - margin * 2;
        final scale = math.min(availW / bitmap.width, availH / bitmap.height);
        final w = bitmap.width * scale;
        final h = bitmap.height * scale;
        drawRect = Rect.fromLTWH(
          (pageSize.width - w) / 2,
          (pageSize.height - h) / 2,
          w,
          h,
        );
      } else {
        const pageW = 595.28;
        pageSize = Size(pageW, pageW / aspect);
        drawRect = Rect.fromLTWH(0, 0, pageSize.width, pageSize.height);
      }
      final section = doc.sections!.add();
      section.pageSettings = PdfPageSettings(pageSize)..margins.all = 0;
      section.pages.add().graphics.drawImage(bitmap, drawRect);
    }
    onProgress?.call(1, 'جارٍ حفظ ملف PDF…');
    final bytes = await doc.save();
    final dir = await OutputDirs.forKind('pdf');
    final base = sanitizeFileName(draft.title);
    var file = File('${dir.path}/${base.isEmpty ? 'مستند ممسوح' : base}.pdf');
    var suffix = 1;
    while (await file.exists()) {
      file = File('${dir.path}/$base ($suffix).pdf');
      suffix++;
    }
    await file.writeAsBytes(bytes, flush: true);
    return file;
  } finally {
    doc.dispose();
  }
}
