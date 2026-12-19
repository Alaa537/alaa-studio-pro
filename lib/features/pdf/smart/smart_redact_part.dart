part of 'smart_service.dart';

/// Auto-redaction half of [SmartPdfService] (v5 part 4, tool 1).
extension SmartRedactService on SmartPdfService {
// -------------------------------------------------------- auto redaction

/// Searches every page's text layer for sensitive matches and
/// returns their locations (PDF points, top-left origin) so the UI
/// can preview them for confirmation before anything is changed.
Future<RedactScan> scanForRedaction(
  String path, {
  List<String> words = const [],
  bool emails = true,
  bool phones = true,
  bool longNumbers = true,
  String? password,
}) async {
  final doc = await PdfService.instance.open(path, password: password);
  try {
    final extractor = PdfTextExtractor(doc);
    final hits = <RedactHit>[];
    final pageSizes = <Size>[];
    for (var i = 0; i < doc.pages.count; i++) {
      pageSizes.add(doc.pages[i].size);
      final lines = extractor.extractTextLines(
        startPageIndex: i,
        endPageIndex: i,
      );
      for (final line in lines) {
        final matches = findRedactMatches(
          line.text,
          words: words,
          emails: emails,
          phones: phones,
          longNumbers: longNumbers,
        );
        for (final m in matches) {
          hits.add(
            RedactHit(
              pageIndex: i,
              kind: m.kind,
              text: m.text,
              bounds: _matchBounds(line, m),
            ),
          );
        }
      }
    }
    return RedactScan(hits: hits, pageSizes: pageSizes);
  } finally {
    doc.dispose();
  }
}

/// Approximate bounds of a match inside its line: proportional to
/// the character offset (measured from the right for Arabic lines),
/// padded generously — over-covering is the safe direction here.
Rect _matchBounds(TextLine line, RedactMatch m) {
  final b = line.bounds;
  final len = math.max(1, line.text.length);
  final arabic = line.text.runes
      .where((r) => r >= 0x620 && r <= 0x64A)
      .length;
  final rtl = arabic * 2 > line.text.length;
  final startFrac = m.start / len;
  final widthFrac = math.max(0.04, (m.end - m.start) / len);
  final leftFrac = rtl ? 1 - startFrac - widthFrac : startFrac;
  final padX = b.width * 0.03 + 2;
  final padY = math.max(1.5, b.height * 0.18);
  return Rect.fromLTWH(
    b.left + leftFrac * b.width - padX,
    b.top - padY,
    widthFrac * b.width + padX * 2,
    b.height + padY * 2,
  );
}

/// Secure redaction. The existing pdf_redact tool only draws a
/// black rectangle over live text (the text stays copyable), so
/// this tool instead re-renders every affected page to an image
/// (NativeBridge PdfRenderer), paints the boxes into the pixels and
/// rebuilds the document: affected pages become images with no
/// text layer at all, untouched pages are copied as-is. The
/// sensitive text is removed, not merely hidden.
Future<File> applySecureRedaction(
  String path, {
  required List<RedactHit> hits,
  String? password,
  void Function(double? progress, String stage)? onProgress,
  bool Function()? isCancelled,
}) async {
  if (hits.isEmpty) {
    throw const FormatException('مفيش حاجة تتغطى. ابحث الأول واختار النتائج.');
  }
  final byPage = <int, List<RedactHit>>{};
  for (final h in hits) {
    byPage.putIfAbsent(h.pageIndex, () => []).add(h);
  }
  final source = await PdfService.instance.open(path, password: password);
  final out = PdfDocument();
  out.pageSettings.margins.all = 0;
  try {
    final total = source.pages.count;
    for (var i = 0; i < total; i++) {
      if (isCancelled?.call() ?? false) {
        throw const FormatException('تم إلغاء العملية');
      }
      onProgress?.call(
        (i + 1) / total,
        'جارٍ معالجة صفحة ${i + 1} من $total…',
      );
      final pageHits = byPage[i];
      if (pageHits == null) {
        _copyPage(source, out, i);
        continue;
      }
      final size = source.pages[i].size;
      final rendered = await NativeBridge.renderPdfPageBytes(
        pdfPath: path,
        pageIndex: i,
        widthPx: 2000,
        format: 'png',
      );
      if (rendered == null) {
        throw const FormatException(
          'تعذر رسم صفحة للتغطية الآمنة. لو الملف محمي بكلمة مرور، '
          'احفظ نسخة بدون حماية الأول.',
        );
      }
      final painted = await compute(opPaintRedactBoxes, {
        'bytes': rendered,
        'pageWidthPt': size.width,
        'pageHeightPt': size.height,
        'boxes': [
          for (final h in pageHits)
            [h.bounds.left, h.bounds.top, h.bounds.width, h.bounds.height],
        ],
      });
      final section = out.sections!.add();
      section.pageSettings = PdfPageSettings(size)..margins.all = 0;
      section.pages.add().graphics.drawImage(
        PdfBitmap(painted),
        Rect.fromLTWH(0, 0, size.width, size.height),
      );
    }
  } catch (_) {
    out.dispose();
    source.dispose();
    rethrow;
  }
  source.dispose();
  return _saveDoc(out, 'pdf_redacted_secure');
}

}
