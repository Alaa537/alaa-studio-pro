import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../core/app_state.dart';
import '../../../core/native_bridge.dart';
import '../pdf_service.dart';
import 'smart_logic.dart';

part 'smart_redact_part.dart';

/// Engine for the smart PDF tools (v5 part 4). Wraps PdfService /
/// Syncfusion / NativeBridge; the existing processing files are not
/// modified. Long loops report through callbacks and poll cancel.
class SmartPdfService {
  SmartPdfService._();
  static final SmartPdfService instance = SmartPdfService._();

  Future<File> _saveDoc(PdfDocument doc, String prefix) async {
    final bytes = await doc.save();
    doc.dispose();
    final file = await OutputDirs.newFile('pdf', prefix, 'pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  void _copyPage(PdfDocument source, PdfDocument target, int index) {
    final page = source.pages[index];
    final section = target.sections!.add();
    section.pageSettings = PdfPageSettings(page.size)..margins.all = 0;
    section.pages.add().graphics.drawPdfTemplate(
      page.createTemplate(),
      Offset.zero,
    );
  }

  Future<File> _buildFromPages(
    PdfDocument source,
    List<int> indices,
    String prefix,
  ) async {
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    for (final i in indices) {
      _copyPage(source, out, i);
    }
    return _saveDoc(out, prefix);
  }

  // ---------------------------------------------------------- smart naming

  /// First meaningful text line of the document, as a file-name
  /// suggestion. Empty when the PDF has no extractable text.
  Future<String> suggestName(String path, {String? password}) async {
    final doc = await PdfService.instance.open(path, password: password);
    try {
      final extractor = PdfTextExtractor(doc);
      final buffer = StringBuffer();
      final pages = math.min(doc.pages.count, 3);
      for (var i = 0; i < pages; i++) {
        buffer.writeln(
          extractor.extractText(startPageIndex: i, endPageIndex: i),
        );
      }
      final name = smartNameFromText(buffer.toString(), fallback: '');
      return name;
    } catch (_) {
      return '';
    } finally {
      doc.dispose();
    }
  }

  // ------------------------------------------------------------ blank pages

  /// Renders a small thumbnail of every page and measures how much
  /// content it carries (dark-pixel ratio). Thumbnails are returned
  /// for the confirmation UI.
  Future<List<PageBlankInfo>> analyzeBlankPages(
    String path, {
    void Function(double? progress, String stage)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final count = await NativeBridge.pdfPageCount(path);
    if (count <= 0) {
      throw const FormatException(
        'مش قادر أقرأ صفحات الملف ده. لو محمي بكلمة مرور، '
        'احفظ نسخة بدون حماية الأول.',
      );
    }
    final infos = <PageBlankInfo>[];
    for (var i = 0; i < count; i++) {
      if (isCancelled?.call() ?? false) {
        throw const FormatException('تم إلغاء العملية');
      }
      onProgress?.call(
        (i + 1) / count,
        'جارٍ فحص صفحة ${i + 1} من $count…',
      );
      final thumb = await NativeBridge.renderPdfPageBytes(
        pdfPath: path,
        pageIndex: i,
        widthPx: 360,
        format: 'jpeg',
      );
      var ratio = 1.0;
      if (thumb != null) {
        ratio = await compute(opBlankContentRatio, thumb);
      }
      infos.add(PageBlankInfo(index: i, ratio: ratio, thumbBytes: thumb));
    }
    return infos;
  }

  // ------------------------------------------------------------- splitting

  /// Splits so every part is at most [maxBytes] where possible:
  /// plan by estimated per-page size, build, then recursively halve
  /// any part that still exceeds the limit (a single oversize page
  /// stays alone). Returns the part files in order.
  Future<List<File>> splitByMaxSize(
    String path, {
    required int maxBytes,
    String? password,
    void Function(double? progress, String stage)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final doc = await PdfService.instance.open(path, password: password);
    try {
      final totalBytes = await File(path).length();
      final perPage = (totalBytes / math.max(1, doc.pages.count)).ceil();
      var groups = splitGroupsBySize(
        List.filled(doc.pages.count, perPage),
        maxBytes,
      );
      if (groups.length < 2) {
        throw const FormatException(
          'الملف أصلًا أصغر من الحد اللي اخترته، مفيش حاجة تتقسم.',
        );
      }
      final files = <File>[];
      var part = 0;
      while (groups.isNotEmpty) {
        if (isCancelled?.call() ?? false) {
          throw const FormatException('تم إلغاء العملية');
        }
        final group = groups.removeAt(0);
        part++;
        onProgress?.call(null, 'جارٍ حفظ الجزء $part…');
        final file = await _buildFromPages(
          doc,
          group,
          'pdf_split_smart_part_$part',
        );
        final size = await file.length();
        if (size > maxBytes && group.length > 1) {
          await file.delete();
          final half = group.length ~/ 2;
          groups = [
            group.sublist(0, half),
            group.sublist(half),
            ...groups,
          ];
          part--;
          continue;
        }
        files.add(file);
      }
      return files;
    } finally {
      doc.dispose();
    }
  }

  /// Splits at blank separator pages (dropped from the output).
  Future<List<File>> splitAtBlankPages(
    String path, {
    required Set<int> blankIndices,
    String? password,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final doc = await PdfService.instance.open(path, password: password);
    try {
      final groups = splitGroupsAtBlank(doc.pages.count, blankIndices);
      if (groups.length < 2) {
        throw const FormatException(
          'الصفحات الفاضية اللي لقيناها مش بتقسم الملف لأكتر من جزء.',
        );
      }
      final files = <File>[];
      for (var i = 0; i < groups.length; i++) {
        onProgress?.call(
          (i + 1) / groups.length,
          'جارٍ حفظ الجزء ${i + 1} من ${groups.length}…',
        );
        files.add(
          await _buildFromPages(
            doc,
            groups[i],
            'pdf_split_smart_part_${i + 1}',
          ),
        );
      }
      return files;
    } finally {
      doc.dispose();
    }
  }

  // ---------------------------------------------------------- crop / resize

  /// Crops every page to the same fractional rectangle (handles on
  /// the preview) and optionally re-pages onto A4 / Letter. This
  /// extends pdf_resize_pages (size only, no crop) without
  /// duplicating it: crop-only keeps the cropped size, crop+size
  /// scales the cropped area to fill the target page.
  Future<File> cropPages(
    String path, {
    required double leftFrac,
    required double topFrac,
    required double rightFrac,
    required double bottomFrac,
    Size? targetSize,
    String? password,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final doc = await PdfService.instance.open(path, password: password);
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    try {
      for (var i = 0; i < doc.pages.count; i++) {
        onProgress?.call(
          (i + 1) / doc.pages.count,
          'جارٍ اقتصاص صفحة ${i + 1} من ${doc.pages.count}…',
        );
        final page = doc.pages[i];
        final cropW = (rightFrac - leftFrac) * page.size.width;
        final cropH = (bottomFrac - topFrac) * page.size.height;
        final outSize = targetSize ?? Size(cropW, cropH);
        final section = out.sections!.add();
        section.pageSettings = PdfPageSettings(outSize)..margins.all = 0;
        final scaleX = outSize.width / cropW;
        final scaleY = outSize.height / cropH;
        section.pages.add().graphics.drawPdfTemplate(
          page.createTemplate(),
          Offset(
            -leftFrac * page.size.width * scaleX,
            -topFrac * page.size.height * scaleY,
          ),
          Size(page.size.width * scaleX, page.size.height * scaleY),
        );
      }
    } catch (_) {
      out.dispose();
      doc.dispose();
      rethrow;
    }
    doc.dispose();
    return _saveDoc(out, 'pdf_cropped_pages');
  }
}

/// One sensitive location found by [SmartPdfService.scanForRedaction].
class RedactHit {
  const RedactHit({
    required this.pageIndex,
    required this.kind,
    required this.text,
    required this.bounds,
  });

  final int pageIndex;
  final RedactPatternKind kind;
  final String text;

  /// PDF points, top-left origin.
  final Rect bounds;
}

class RedactScan {
  const RedactScan({required this.hits, required this.pageSizes});
  final List<RedactHit> hits;
  final List<Size> pageSizes;
  int get pageCount => pageSizes.length;
  Set<int> get affectedPages => {for (final h in hits) h.pageIndex};
}

/// Blank-page measurement for one page.
class PageBlankInfo {
  const PageBlankInfo({
    required this.index,
    required this.ratio,
    this.thumbBytes,
  });

  final int index;

  /// Dark-pixel fraction, 0 = perfectly white.
  final double ratio;
  final Uint8List? thumbBytes;
}

/// compute(): paints black boxes (PDF-point coords) into a rendered
/// page image and returns JPEG bytes.
Uint8List opPaintRedactBoxes(Map<String, Object?> a) {
  final bytes = a['bytes']! as Uint8List;
  final pageW = (a['pageWidthPt'] as num).toDouble();
  final pageH = (a['pageHeightPt'] as num).toDouble();
  final boxes = (a['boxes']! as List).cast<List>();
  final image = img.decodeImage(bytes);
  if (image == null) {
    throw const FormatException('تعذر تجهيز صفحة للتغطية الآمنة.');
  }
  final sx = image.width / pageW;
  final sy = image.height / pageH;
  for (final box in boxes) {
    final nums = box.cast<num>();
    final x1 = (nums[0] * sx).floor().clamp(0, image.width - 1);
    final y1 = (nums[1] * sy).floor().clamp(0, image.height - 1);
    final x2 = ((nums[0] + nums[2]) * sx).ceil().clamp(0, image.width - 1);
    final y2 = ((nums[1] + nums[3]) * sy).ceil().clamp(0, image.height - 1);
    img.fillRect(
      image,
      x1: x1,
      y1: y1,
      x2: x2,
      y2: y2,
      color: img.ColorRgb8(0, 0, 0),
    );
  }
  return img.encodeJpg(image, quality: 88);
}

/// compute(): dark-pixel ratio of a rendered page thumbnail.
double opBlankContentRatio(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return 1;
  final samples = <int>[];
  const step = 2;
  for (var y = 0; y < image.height; y += step) {
    for (var x = 0; x < image.width; x += step) {
      final p = image.getPixel(x, y);
      samples.add(
        (p.r * 0.299 + p.g * 0.587 + p.b * 0.114).round().clamp(0, 255),
      );
    }
  }
  return blankContentRatio(samples);
}
