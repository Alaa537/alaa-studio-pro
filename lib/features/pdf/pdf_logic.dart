import 'dart:math' as math;

/// Pure helpers for the v2 PDF tools — no IO, fully unit-testable.

/// Page indices in reverse order: last page first.
List<int> reversePageOrder(int pageCount) {
  if (pageCount < 0) {
    throw ArgumentError.value(pageCount, 'pageCount', 'لا يكون سالبًا');
  }
  return [for (var i = pageCount - 1; i >= 0; i--) i];
}

/// How pages repeat in the duplicate tool.
enum DuplicateMode {
  /// Each page repeated in place: 1,1,2,2,3,3
  eachPage,

  /// Whole document repeated: 1,2,3,1,2,3
  wholeDocument,
}

/// Final page order when every page (or the whole document) is repeated
/// [times] times in total (times >= 1; 1 = unchanged).
List<int> duplicatePageOrder(int pageCount, int times, DuplicateMode mode) {
  if (pageCount < 0) {
    throw ArgumentError.value(pageCount, 'pageCount', 'لا يكون سالبًا');
  }
  if (times < 1 || times > 20) {
    throw ArgumentError.value(times, 'times', 'من 1 إلى 20');
  }
  return switch (mode) {
    DuplicateMode.eachPage => [
      for (var i = 0; i < pageCount; i++)
        for (var t = 0; t < times; t++) i,
    ],
    DuplicateMode.wholeDocument => [
      for (var t = 0; t < times; t++)
        for (var i = 0; i < pageCount; i++) i,
    ],
  };
}

/// Bates-style stamp label, e.g. `DOC-0007` or with a date
/// `DOC-0007 • 2026-12-19`. [index] is 0-based within the document.
String batesLabel({
  required String prefix,
  required int startNumber,
  required int index,
  int digits = 4,
  DateTime? date,
}) {
  if (startNumber < 0) {
    throw ArgumentError.value(startNumber, 'startNumber', 'لا يكون سالبًا');
  }
  if (index < 0) {
    throw ArgumentError.value(index, 'index', 'لا يكون سالبًا');
  }
  final d = digits.clamp(1, 10);
  final number = (startNumber + index).toString().padLeft(d, '0');
  final cleanPrefix = prefix.trim();
  final base = cleanPrefix.isEmpty ? number : '$cleanPrefix-$number';
  if (date == null) return base;
  String two(int v) => v.toString().padLeft(2, '0');
  return '$base • ${date.year}-${two(date.month)}-${two(date.day)}';
}

/// Expands `{page}` and `{total}` placeholders in header/footer text.
/// [page] is 1-based.
String expandPagePlaceholders(
  String text, {
  required int page,
  required int total,
}) {
  return text
      .replaceAll('{page}', '$page')
      .replaceAll('{total}', '$total')
      .replaceAll('{صفحة}', '$page')
      .replaceAll('{الكل}', '$total');
}

/// Fit-without-cropping geometry: scales a [srcW]x[srcH] page into a
/// [dstW]x[dstH] page leaving [margin] points on every side, centered.
/// Returns the drawn size and top-left offset (PDF points).
({double width, double height, double dx, double dy}) fitPageRect({
  required double srcW,
  required double srcH,
  required double dstW,
  required double dstH,
  double margin = 0,
}) {
  if (srcW <= 0 || srcH <= 0 || dstW <= 0 || dstH <= 0) {
    throw ArgumentError('أبعاد الصفحة لازم تكون أكبر من صفر');
  }
  final m = margin.clamp(0, math.min(dstW, dstH) / 2 - 1).toDouble();
  final availW = dstW - m * 2;
  final availH = dstH - m * 2;
  final scale = math.min(availW / srcW, availH / srcH);
  final w = srcW * scale;
  final h = srcH * scale;
  return (width: w, height: h, dx: (dstW - w) / 2, dy: (dstH - h) / 2);
}

// ------------------------------------------------------------------ v3

/// Splits [pageCount] pages into consecutive chunks of [chunkSize] pages.
/// Returns a list of 0-based index lists, e.g. 7 pages / 3 ->
/// [[0,1,2],[3,4,5],[6]].
List<List<int>> chunkPageOrder(int pageCount, int chunkSize) {
  if (pageCount < 0) {
    throw ArgumentError.value(pageCount, 'pageCount', 'لا يكون سالبًا');
  }
  if (chunkSize < 1 || chunkSize > 500) {
    throw ArgumentError.value(chunkSize, 'chunkSize', 'من 1 إلى 500');
  }
  return [
    for (var start = 0; start < pageCount; start += chunkSize)
      [for (var i = start; i < start + chunkSize && i < pageCount; i++) i],
  ];
}

/// 0-based indices of odd pages (1st, 3rd, ...) or even pages (2nd, 4th).
List<int> oddEvenPageOrder(int pageCount, {required bool odd}) {
  if (pageCount < 0) {
    throw ArgumentError.value(pageCount, 'pageCount', 'لا يكون سالبًا');
  }
  return [
    for (var i = 0; i < pageCount; i++)
      if ((i % 2 == 0) == odd) i,
  ];
}

/// Final sequence when a document of [insertCount] pages is inserted into a
/// document of [baseCount] pages after page [afterPage] (1-based; 0 means
/// at the very beginning, [baseCount] means at the end).
/// Each entry is (isInsert, 0-based index within its document).
List<(bool, int)> insertPageOrder({
  required int baseCount,
  required int insertCount,
  required int afterPage,
}) {
  if (baseCount < 0 || insertCount < 1) {
    throw ArgumentError('عدد الصفحات غير صحيح');
  }
  final at = afterPage.clamp(0, baseCount);
  return [
    for (var i = 0; i < at; i++) (false, i),
    for (var i = 0; i < insertCount; i++) (true, i),
    for (var i = at; i < baseCount; i++) (false, i),
  ];
}

/// Facts about one PDF used by the compare tool.
typedef PdfFacts = ({
  String name,
  int pages,
  int sizeBytes,
  String title,
  String author,
  int textChars,
});

/// Builds a readable Arabic comparison report for two PDFs.
String pdfCompareReport(PdfFacts a, PdfFacts b) {
  String size(int bytes) {
    if (bytes < 1024) return '$bytes بايت';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} ك.ب';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} م.ب';
  }

  String row(String label, String va, String vb) =>
      '$label\n  • الأول: $va\n  • التاني: $vb';
  String orDash(String s) => s.trim().isEmpty ? '—' : s.trim();

  final pageDiff = (a.pages - b.pages).abs();
  final sizeDiff = (a.sizeBytes - b.sizeBytes).abs();
  final samePages = a.pages == b.pages;
  final sameSize = sizeDiff == 0;
  final verdict = (samePages && sameSize && a.textChars == b.textChars)
      ? 'الملفان متطابقان في الصفحات والحجم وكمية النص ✅ غالبًا نفس الملف.'
      : 'الملفان مختلفان: فرق $pageDiff صفحة و${size(sizeDiff)} في الحجم.';

  return [
    '📊 تقرير مقارنة ملفي PDF',
    '',
    row('الاسم', a.name, b.name),
    row('عدد الصفحات', '${a.pages}', '${b.pages}'),
    row('الحجم', size(a.sizeBytes), size(b.sizeBytes)),
    row('العنوان', orDash(a.title), orDash(b.title)),
    row('المؤلف', orDash(a.author), orDash(b.author)),
    row('حروف النص المستخرج', '${a.textChars}', '${b.textChars}'),
    '',
    'الخلاصة: $verdict',
  ].join('\n');
}
