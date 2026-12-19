import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../core/app_state.dart';
import 'page_range.dart';
import 'pdf_logic.dart';

/// All PDF operations, fully on-device via Syncfusion Flutter PDF.
/// Arabic text uses the bundled Tajawal TrueType font (embedded in output),
/// because standard PDF fonts cannot render Arabic.
class PdfService {
  PdfService._();
  static final PdfService instance = PdfService._();

  Uint8List? _fontRegular;
  Uint8List? _fontBold;

  Future<Uint8List> _regular() async {
    _fontRegular ??= (await rootBundle.load('assets/fonts/Tajawal-Regular.ttf'))
        .buffer
        .asUint8List();
    return _fontRegular!;
  }

  Future<Uint8List> _bold() async {
    _fontBold ??= (await rootBundle.load('assets/fonts/Tajawal-Bold.ttf'))
        .buffer
        .asUint8List();
    return _fontBold!;
  }

  Future<PdfTrueTypeFont> font(double size, {bool bold = false}) async =>
      PdfTrueTypeFont(bold ? await _bold() : await _regular(), size);

  PdfStringFormat rtlFormat({
    PdfTextAlignment alignment = PdfTextAlignment.right,
  }) => PdfStringFormat(
    alignment: alignment,
    textDirection: PdfTextDirection.rightToLeft,
    wordWrap: PdfWordWrapType.word,
    lineSpacing: 6,
  );

  /// Opens a document; throws [PdfPasswordException] when a password is
  /// required or wrong.
  Future<PdfDocument> open(String path, {String? password}) async {
    final bytes = await File(path).readAsBytes();
    try {
      return PdfDocument(inputBytes: bytes, password: password);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') || msg.contains('encrypt')) {
        throw const PdfPasswordException();
      }
      rethrow;
    }
  }

  Future<({int pages, int sizeBytes})> info(
    String path, {
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final pages = doc.pages.count;
    doc.dispose();
    return (pages: pages, sizeBytes: await File(path).length());
  }

  Future<File> _save(
    PdfDocument doc,
    String prefix, {
    PdfCompressionLevel compression = PdfCompressionLevel.normal,
  }) async {
    doc.compressionLevel = compression;
    final bytes = await doc.save();
    doc.dispose();
    final file = await OutputDirs.newFile('pdf', prefix, 'pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Copies [pageIndices] of [source] into [target], preserving page sizes.
  void _copyPages(PdfDocument source, PdfDocument target, List<int> indices) {
    for (final i in indices) {
      final page = source.pages[i];
      final section = target.sections!.add();
      section.pageSettings = PdfPageSettings(page.size)..margins.all = 0;
      final newPage = section.pages.add();
      newPage.graphics.drawPdfTemplate(page.createTemplate(), Offset.zero);
    }
  }

  // ---------------------------------------------------------------- merge
  Future<File> merge(List<String> paths, {String? password}) async {
    if (paths.length < 2) {
      throw const FormatException('اختر ملفين على الأقل للدمج.');
    }
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    for (final path in paths) {
      final doc = await open(path, password: password);
      _copyPages(doc, out, List.generate(doc.pages.count, (i) => i));
      doc.dispose();
    }
    return _save(out, 'pdf_merged');
  }

  // ---------------------------------------------------------------- split
  Future<File> extractPages(
    String path,
    String rangeText, {
    String? password,
    PdfCompressionLevel compression = PdfCompressionLevel.normal,
  }) async {
    final doc = await open(path, password: password);
    final indices = parsePageRange(rangeText, doc.pages.count);
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    _copyPages(doc, out, indices);
    doc.dispose();
    return _save(out, 'pdf_pages', compression: compression);
  }

  // ------------------------------------------------- delete/rotate/reorder
  /// [order] is the final 0-based page order (deleted pages omitted).
  /// [rotations] maps original 0-based index -> extra quarter turns (0-3).
  Future<File> organize(
    String path, {
    required List<int> order,
    required Map<int, int> rotations,
    String? password,
    PdfCompressionLevel compression = PdfCompressionLevel.normal,
  }) async {
    if (order.isEmpty) {
      throw const FormatException('لازم تسيب صفحة واحدة على الأقل.');
    }
    final doc = await open(path, password: password);
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    for (final i in order) {
      final page = doc.pages[i];
      final turns = (rotations[i] ?? 0) % 4;
      final size = (turns == 1 || turns == 3)
          ? Size(page.size.height, page.size.width)
          : page.size;
      final section = out.sections!.add();
      section.pageSettings = PdfPageSettings(size)..margins.all = 0;
      final newPage = section.pages.add();
      final g = newPage.graphics;
      if (turns != 0) {
        g.save();
        switch (turns) {
          case 1:
            g.translateTransform(size.width, 0);
            g.rotateTransform(90);
          case 2:
            g.translateTransform(size.width, size.height);
            g.rotateTransform(180);
          case 3:
            g.translateTransform(0, size.height);
            g.rotateTransform(270);
        }
        g.drawPdfTemplate(page.createTemplate(), Offset.zero);
        g.restore();
      } else {
        g.drawPdfTemplate(page.createTemplate(), Offset.zero);
      }
    }
    doc.dispose();
    return _save(out, 'pdf_organized', compression: compression);
  }

  // ------------------------------------------------------------- add text
  /// Position presets: top / center / bottom.
  Future<File> addText(
    String path, {
    required String text,
    required int pageNumber, // 1-based
    required double fontSize,
    required Color color,
    required String position, // top|center|bottom
    String? password,
  }) async {
    final doc = await open(path, password: password);
    _checkPageNumber(pageNumber, doc.pages.count);
    final page = doc.pages[pageNumber - 1];
    final size = page.size;
    final y = switch (position) {
      'top' => 36.0,
      'bottom' => size.height - 36 - fontSize * 2.2,
      _ => size.height / 2 - fontSize,
    };
    page.graphics.drawString(
      text,
      await font(fontSize, bold: true),
      brush: PdfSolidBrush(PdfColor(color.r8, color.g8, color.b8)),
      bounds: Rect.fromLTWH(36, y, size.width - 72, fontSize * 2.4),
      format: rtlFormat(alignment: PdfTextAlignment.center),
    );
    return _save(doc, 'pdf_text_added');
  }

  // ------------------------------------------------------------ watermark
  Future<File> watermark(
    String path, {
    required String text,
    required double fontSize,
    required double opacity, // 0..1
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final f = await font(fontSize, bold: true);
    for (var i = 0; i < doc.pages.count; i++) {
      final page = doc.pages[i];
      final size = page.size;
      final g = page.graphics;
      g.save();
      g.setTransparency(opacity.clamp(0.05, 0.9));
      g.translateTransform(size.width / 2, size.height / 2);
      g.rotateTransform(-35);
      g.drawString(
        text,
        f,
        brush: PdfSolidBrush(PdfColor(120, 120, 140)),
        bounds: Rect.fromLTWH(
          -size.width / 2,
          -fontSize / 2,
          size.width,
          fontSize * 1.6,
        ),
        format: rtlFormat(alignment: PdfTextAlignment.center),
      );
      g.restore();
    }
    return _save(doc, 'pdf_watermark');
  }

  // ----------------------------------------------------------- stamp image
  /// Stamps an image (logo/signature PNG or JPG bytes) on one page.
  /// [corner]: bottomRight | bottomLeft | topRight | topLeft | center
  Future<File> stampImage(
    String path, {
    required Uint8List imageBytes,
    required int pageNumber,
    required double widthPt,
    required String corner,
    String? password,
    String prefix = 'pdf_stamped',
  }) async {
    final doc = await open(path, password: password);
    _checkPageNumber(pageNumber, doc.pages.count);
    final page = doc.pages[pageNumber - 1];
    final size = page.size;
    final bitmap = PdfBitmap(imageBytes);
    final ratio = bitmap.height / bitmap.width;
    final w = widthPt.clamp(40, size.width - 48).toDouble();
    final h = w * ratio;
    const margin = 36.0;
    final (x, y) = switch (corner) {
      'topRight' => (size.width - margin - w, margin),
      'topLeft' => (margin, margin),
      'bottomLeft' => (margin, size.height - margin - h),
      'center' => ((size.width - w) / 2, (size.height - h) / 2),
      _ => (size.width - margin - w, size.height - margin - h),
    };
    page.graphics.drawImage(bitmap, Rect.fromLTWH(x, y, w, h));
    return _save(doc, prefix);
  }

  // ---------------------------------------------------------- page numbers
  Future<File> addPageNumbers(
    String path, {
    String? password,
    bool withTotal = true,
  }) async {
    final doc = await open(path, password: password);
    final f = await font(12);
    final total = doc.pages.count;
    for (var i = 0; i < total; i++) {
      final page = doc.pages[i];
      final size = page.size;
      page.graphics.drawString(
        withTotal ? '${i + 1} / $total' : '${i + 1}',
        f,
        brush: PdfSolidBrush(PdfColor(90, 90, 110)),
        bounds: Rect.fromLTWH(0, size.height - 34, size.width, 20),
        format: PdfStringFormat(alignment: PdfTextAlignment.center),
      );
    }
    return _save(doc, 'pdf_numbered');
  }

  // ------------------------------------------------------------ blank page
  Future<File> addBlankPage(
    String path, {
    required bool atStart,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final count = doc.pages.count;
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    final refSize = count > 0 ? doc.pages[0].size : PdfPageSize.a4;
    void blank() {
      final section = out.sections!.add();
      section.pageSettings = PdfPageSettings(refSize)..margins.all = 0;
      section.pages.add();
    }

    if (atStart) blank();
    _copyPages(doc, out, List.generate(count, (i) => i));
    if (!atStart) blank();
    doc.dispose();
    return _save(out, 'pdf_blank_page');
  }

  // ---------------------------------------------------------- images -> pdf
  Future<File> imagesToPdf(List<String> imagePaths) async {
    if (imagePaths.isEmpty) {
      throw const FormatException('اختر صورة واحدة على الأقل.');
    }
    final doc = PdfDocument();
    doc.pageSettings = PdfPageSettings(PdfPageSize.a4)..margins.all = 24;
    for (final p in imagePaths) {
      final bytes = await File(p).readAsBytes();
      final bitmap = PdfBitmap(bytes);
      final page = doc.pages.add();
      final client = page.getClientSize();
      final scaleW = client.width / bitmap.width;
      final scaleH = client.height / bitmap.height;
      final scale = scaleW < scaleH ? scaleW : scaleH;
      final w = bitmap.width * scale;
      final h = bitmap.height * scale;
      page.graphics.drawImage(
        bitmap,
        Rect.fromLTWH((client.width - w) / 2, (client.height - h) / 2, w, h),
      );
    }
    return _save(doc, 'images_to_pdf');
  }

  // ------------------------------------------------------------ text -> pdf
  Future<File> textToPdf({
    required String title,
    required String body,
    required double fontSize,
  }) async {
    if (body.trim().isEmpty && title.trim().isEmpty) {
      throw const FormatException('اكتب نص الأول.');
    }
    final doc = PdfDocument();
    doc.pageSettings = PdfPageSettings(PdfPageSize.a4)..margins.all = 42;
    var page = doc.pages.add();
    final width = page.getClientSize().width;
    var y = 0.0;
    if (title.trim().isNotEmpty) {
      final titleElement = PdfTextElement(
        text: title.trim(),
        font: await font(fontSize + 9, bold: true),
        brush: PdfSolidBrush(PdfColor(30, 30, 60)),
        format: rtlFormat(alignment: PdfTextAlignment.center),
      );
      final result = titleElement.draw(
        page: page,
        bounds: Rect.fromLTWH(0, y, width, 0),
        format: PdfLayoutFormat(layoutType: PdfLayoutType.paginate),
      );
      if (result != null) {
        page = result.page;
        y = result.bounds.bottom + 18;
      }
    }
    final bodyElement = PdfTextElement(
      text: body.trim(),
      font: await font(fontSize),
      brush: PdfSolidBrush(PdfColor(25, 25, 35)),
      format: rtlFormat(),
    );
    bodyElement.draw(
      page: page,
      bounds: Rect.fromLTWH(0, y, width, 0),
      format: PdfLayoutFormat(layoutType: PdfLayoutType.paginate),
    );
    return _save(doc, 'text_to_pdf');
  }

  // ---------------------------------------------------------- extract text
  Future<File> extractText(String path, {String? password}) async {
    final doc = await open(path, password: password);
    final extractor = PdfTextExtractor(doc);
    final buffer = StringBuffer();
    for (var i = 0; i < doc.pages.count; i++) {
      final text = extractor.extractText(startPageIndex: i, endPageIndex: i);
      buffer
        ..writeln('----- صفحة ${i + 1} -----')
        ..writeln(text.trim())
        ..writeln();
    }
    doc.dispose();
    final file = await OutputDirs.newFile('text', 'pdf_text', 'txt');
    await file.writeAsString(buffer.toString(), flush: true);
    return file;
  }

  // --------------------------------------------------------------- password
  /// Protects with [newPassword] (AES-256). If the file is already
  /// protected, pass [currentPassword] to open it first.
  Future<File> protect(
    String path, {
    required String newPassword,
    String? currentPassword,
  }) async {
    if (newPassword.trim().length < 4) {
      throw const FormatException('كلمة المرور لازم تكون 4 حروف على الأقل.');
    }
    final doc = await open(path, password: currentPassword);
    doc.security.algorithm = PdfEncryptionAlgorithm.aesx256Bit;
    doc.security.userPassword = newPassword;
    doc.security.ownerPassword = newPassword;
    return _save(doc, 'pdf_protected');
  }

  /// Opens a protected file and saves an unprotected copy.
  Future<File> removePassword(String path, {required String password}) async {
    final doc = await open(path, password: password);
    doc.security.userPassword = '';
    doc.security.ownerPassword = '';
    return _save(doc, 'pdf_unlocked');
  }

  /// Re-saves with a chosen compression level (also used as "compress PDF").
  Future<File> recompress(
    String path, {
    required PdfCompressionLevel level,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    return _save(doc, 'pdf_compressed', compression: level);
  }

  // ------------------------------------------------------- reverse pages
  Future<File> reversePages(String path, {String? password}) async {
    final doc = await open(path, password: password);
    if (doc.pages.count < 2) {
      doc.dispose();
      throw const FormatException('الملف فيه صفحة واحدة بس، مفيش ترتيب ينعكس.');
    }
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    _copyPages(doc, out, reversePageOrder(doc.pages.count));
    doc.dispose();
    return _save(out, 'pdf_reversed');
  }

  // ----------------------------------------------------- duplicate pages
  Future<File> duplicatePages(
    String path, {
    required int times,
    required DuplicateMode mode,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final order = duplicatePageOrder(doc.pages.count, times, mode);
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    _copyPages(doc, out, order);
    doc.dispose();
    return _save(out, 'pdf_duplicated');
  }

  // ------------------------------------------------------------ metadata
  /// Reads title/author/subject/keywords without modifying the file.
  Future<PdfMetadata> readMetadata(String path, {String? password}) async {
    final doc = await open(path, password: password);
    final info = doc.documentInformation;
    final meta = PdfMetadata(
      title: info.title,
      author: info.author,
      subject: info.subject,
      keywords: info.keywords,
    );
    doc.dispose();
    return meta;
  }

  /// Writes new metadata and saves a copy. Empty strings clear a field.
  Future<File> writeMetadata(
    String path, {
    required PdfMetadata metadata,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final info = doc.documentInformation;
    info.title = metadata.title.trim();
    info.author = metadata.author.trim();
    info.subject = metadata.subject.trim();
    info.keywords = metadata.keywords.trim();
    info.modificationDate = DateTime.now();
    return _save(doc, 'pdf_metadata');
  }

  // ------------------------------------------------- bates / date stamp
  /// Stamps a sequential label (and optionally today's date) in a corner
  /// of every page. [corner]: bottomRight | bottomLeft | topRight | topLeft.
  Future<File> batesStamp(
    String path, {
    required String prefix,
    required int startNumber,
    int digits = 4,
    bool withDate = false,
    String corner = 'bottomRight',
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final f = await font(11, bold: true);
    final today = withDate ? DateTime.now() : null;
    for (var i = 0; i < doc.pages.count; i++) {
      final page = doc.pages[i];
      final size = page.size;
      final label = batesLabel(
        prefix: prefix,
        startNumber: startNumber,
        index: i,
        digits: digits,
        date: today,
      );
      final top = corner.startsWith('top');
      final left = corner.endsWith('Left');
      page.graphics.drawString(
        label,
        f,
        brush: PdfSolidBrush(PdfColor(70, 70, 95)),
        bounds: Rect.fromLTWH(
          left ? 28 : size.width - 28 - 240,
          top ? 18 : size.height - 38,
          240,
          20,
        ),
        format: PdfStringFormat(
          alignment: left ? PdfTextAlignment.left : PdfTextAlignment.right,
        ),
      );
    }
    return _save(doc, 'pdf_bates');
  }

  // ------------------------------------------------- resize pages/margin
  /// Re-pages the whole document onto [targetSize] (e.g. PdfPageSize.a4),
  /// scaling each page to fit inside [marginPt] without cropping.
  Future<File> resizePages(
    String path, {
    required Size targetSize,
    double marginPt = 24,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    for (var i = 0; i < doc.pages.count; i++) {
      final page = doc.pages[i];
      final section = out.sections!.add();
      section.pageSettings = PdfPageSettings(targetSize)..margins.all = 0;
      final newPage = section.pages.add();
      final fit = fitPageRect(
        srcW: page.size.width,
        srcH: page.size.height,
        dstW: targetSize.width,
        dstH: targetSize.height,
        margin: marginPt,
      );
      newPage.graphics.drawPdfTemplate(
        page.createTemplate(),
        Offset(fit.dx, fit.dy),
        Size(fit.width, fit.height),
      );
    }
    doc.dispose();
    return _save(out, 'pdf_resized_pages');
  }

  // ------------------------------------------------------ header/footer
  /// Draws [header] at the top and/or [footer] at the bottom of every
  /// page. `{page}` and `{total}` placeholders are expanded per page.
  Future<File> headerFooter(
    String path, {
    String header = '',
    String footer = '',
    double fontSize = 12,
    String? password,
  }) async {
    if (header.trim().isEmpty && footer.trim().isEmpty) {
      throw const FormatException('اكتب نص الترويسة أو التذييل الأول.');
    }
    final doc = await open(path, password: password);
    final f = await font(fontSize);
    final total = doc.pages.count;
    for (var i = 0; i < total; i++) {
      final page = doc.pages[i];
      final size = page.size;
      void draw(String text, double y) {
        if (text.trim().isEmpty) return;
        page.graphics.drawString(
          expandPagePlaceholders(text.trim(), page: i + 1, total: total),
          f,
          brush: PdfSolidBrush(PdfColor(80, 80, 105)),
          bounds: Rect.fromLTWH(36, y, size.width - 72, fontSize * 1.8),
          format: rtlFormat(alignment: PdfTextAlignment.center),
        );
      }

      draw(header, 20);
      draw(footer, size.height - 20 - fontSize * 1.8);
    }
    return _save(doc, 'pdf_header_footer');
  }

  // ------------------------------------------------------------- v3 tools

  /// Removes annotations/links from every page and/or flattens form
  /// fields so they can no longer be edited. Returns the saved copy.
  Future<File> cleanAndFlatten(
    String path, {
    bool removeAnnotations = true,
    bool flattenForms = true,
    String? password,
  }) async {
    if (!removeAnnotations && !flattenForms) {
      throw const FormatException('فعّل خيارًا واحدًا على الأقل.');
    }
    final doc = await open(path, password: password);
    if (removeAnnotations) {
      for (var i = 0; i < doc.pages.count; i++) {
        final annotations = doc.pages[i].annotations;
        // Removing shifts indices, so always remove the first remaining.
        var guard = 0;
        while (annotations.count > 0 && guard < 10000) {
          annotations.remove(annotations[0]);
          guard++;
        }
      }
    }
    if (flattenForms) {
      try {
        doc.form.flattenAllFields();
      } catch (_) {
        // Documents without an AcroForm simply have nothing to flatten.
      }
    }
    return _save(doc, 'pdf_cleaned');
  }

  /// Splits the document into chunk files of [chunkSize] pages each.
  /// [onProgress] reports (doneChunks, totalChunks).
  Future<List<File>> splitChunks(
    String path, {
    required int chunkSize,
    String? password,
    void Function(int done, int total)? onProgress,
  }) async {
    final doc = await open(path, password: password);
    final chunks = chunkPageOrder(doc.pages.count, chunkSize);
    if (chunks.length < 2) {
      doc.dispose();
      throw const FormatException(
        'الملف أصغر من حجم الجزء، مفيش حاجة تتقسم. قلّل عدد صفحات الجزء.',
      );
    }
    final files = <File>[];
    for (var c = 0; c < chunks.length; c++) {
      final out = PdfDocument();
      out.pageSettings.margins.all = 0;
      _copyPages(doc, out, chunks[c]);
      files.add(await _save(out, 'pdf_part_${c + 1}'));
      onProgress?.call(c + 1, chunks.length);
    }
    doc.dispose();
    return files;
  }

  /// Extracts only odd (1,3,5…) or only even (2,4,6…) pages.
  Future<File> extractOddEven(
    String path, {
    required bool odd,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    final indices = oddEvenPageOrder(doc.pages.count, odd: odd);
    if (indices.isEmpty) {
      doc.dispose();
      throw FormatException(
        odd
            ? 'مفيش صفحات فردية في الملف.'
            : 'الملف صفحة واحدة، مفيش صفحات زوجية.',
      );
    }
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    _copyPages(doc, out, indices);
    doc.dispose();
    return _save(out, odd ? 'pdf_odd_pages' : 'pdf_even_pages');
  }

  /// Inserts every page of [insertPath] into [basePath] after page
  /// [afterPage] (1-based; 0 = beginning).
  Future<File> insertPdf(
    String basePath, {
    required String insertPath,
    required int afterPage,
    String? password,
  }) async {
    final base = await open(basePath, password: password);
    final insert = await open(insertPath);
    final order = insertPageOrder(
      baseCount: base.pages.count,
      insertCount: insert.pages.count,
      afterPage: afterPage,
    );
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    for (final (isInsert, index) in order) {
      _copyPages(isInsert ? insert : base, out, [index]);
    }
    base.dispose();
    insert.dispose();
    return _save(out, 'pdf_inserted');
  }

  /// Facts for the compare tool (pages, size, metadata, text length).
  Future<PdfFacts> facts(String path, {String? password}) async {
    final doc = await open(path, password: password);
    final info = doc.documentInformation;
    var textChars = 0;
    try {
      final extractor = PdfTextExtractor(doc);
      for (var i = 0; i < doc.pages.count; i++) {
        textChars += extractor
            .extractText(startPageIndex: i, endPageIndex: i)
            .trim()
            .length;
      }
    } catch (_) {
      textChars = 0;
    }
    final result = (
      name: path.split('/').last,
      pages: doc.pages.count,
      sizeBytes: await File(path).length(),
      title: info.title,
      author: info.author,
      textChars: textChars,
    );
    doc.dispose();
    return result;
  }

  /// Covers a rectangle of one page with a solid black box.
  /// Coordinates are fractions of the page (0..1) from the top-left.
  /// Note: this is a visual cover; the print-mode tool (page re-render)
  /// is the stronger option when the hidden text must be unrecoverable.
  Future<File> redactArea(
    String path, {
    required int pageNumber,
    required double xFrac,
    required double yFrac,
    required double wFrac,
    required double hFrac,
    String? password,
  }) async {
    final doc = await open(path, password: password);
    _checkPageNumber(pageNumber, doc.pages.count);
    final page = doc.pages[pageNumber - 1];
    final size = page.size;
    final x = (xFrac.clamp(0.0, 0.98)) * size.width;
    final y = (yFrac.clamp(0.0, 0.98)) * size.height;
    final w = (wFrac.clamp(0.02, 1.0)) * size.width;
    final h = (hFrac.clamp(0.01, 1.0)) * size.height;
    page.graphics.drawRectangle(
      brush: PdfSolidBrush(PdfColor(0, 0, 0)),
      bounds: Rect.fromLTWH(
        x,
        y,
        w.clamp(1, size.width - x).toDouble(),
        h.clamp(1, size.height - y).toDouble(),
      ),
    );
    return _save(doc, 'pdf_redacted');
  }

  /// Builds a PDF whose pages are exactly the given page images
  /// (used by print mode after re-rendering + transforming each page).
  /// Page width is normalized to A4 width, aspect preserved.
  Future<File> pdfFromPageImages(List<String> imagePaths) async {
    if (imagePaths.isEmpty) {
      throw const FormatException('مفيش صفحات تتحول.');
    }
    final out = PdfDocument();
    out.pageSettings.margins.all = 0;
    for (final p in imagePaths) {
      final bytes = await File(p).readAsBytes();
      final bitmap = PdfBitmap(bytes);
      const pageW = 595.0; // A4 width in points
      final pageH = pageW * bitmap.height / bitmap.width;
      final section = out.sections!.add();
      section.pageSettings = PdfPageSettings(Size(pageW, pageH))
        ..margins.all = 0;
      final page = section.pages.add();
      page.graphics.drawImage(bitmap, Rect.fromLTWH(0, 0, pageW, pageH));
    }
    return _save(out, 'pdf_print_mode');
  }

  void _checkPageNumber(int pageNumber, int count) {
    if (pageNumber < 1 || pageNumber > count) {
      throw FormatException('رقم الصفحة غير صحيح. الملف فيه $count صفحة.');
    }
  }
}

class PdfPasswordException implements Exception {
  const PdfPasswordException();
  @override
  String toString() => 'الملف محمي بكلمة مرور أو كلمة المرور غير صحيحة.';
}

extension on Color {
  int get r8 => (r * 255).round().clamp(0, 255);
  int get g8 => (g * 255).round().clamp(0, 255);
  int get b8 => (b * 255).round().clamp(0, 255);
}

/// Document information fields edited by the metadata tool.
class PdfMetadata {
  const PdfMetadata({
    this.title = '',
    this.author = '',
    this.subject = '',
    this.keywords = '',
  });

  final String title;
  final String author;
  final String subject;
  final String keywords;
}
