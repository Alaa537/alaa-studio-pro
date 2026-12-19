import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../app/theme.dart';
import '../annotation/annotation_models.dart';
import '../pdf_service.dart';
import 'reader_state.dart';

/// Extracted text of a whole document, ready for searching.
class ExtractedText {
  const ExtractedText(this.pageTexts, this.lineRects);

  final List<String> pageTexts;

  /// Per page: (normalized line text, display-normalized rect) pairs used
  /// to highlight matches on the page.
  final List<List<(String, (double, double, double, double))>> lineRects;

  bool get isScanned => looksScanned(pageTexts);

  /// Runs [findHits] and attaches a highlight rect when a line matches.
  List<SearchHit> search(String query) {
    final hits = findHits(pageTexts, query);
    final needle = normalizeForSearch(query.trim());
    if (needle.isEmpty) return hits;
    final usedPerPage = <int, int>{};
    return [
      for (final hit in hits)
        () {
          final lines = hit.page < lineRects.length
              ? lineRects[hit.page]
              : const <(String, (double, double, double, double))>[];
          final matching = [
            for (final line in lines)
              if (line.$1.contains(needle)) line.$2,
          ];
          if (matching.isEmpty) return hit;
          final n = usedPerPage[hit.page] ?? 0;
          usedPerPage[hit.page] = n + 1;
          return SearchHit(
            page: hit.page,
            snippet: hit.snippet,
            rectNorm: matching[n.clamp(0, matching.length - 1)],
          );
        }(),
    ];
  }
}

/// Extracts text + line bounds in a background isolate so big files do not
/// jank the reader. Throws [PdfPasswordException] for protected files.
Future<ExtractedText> extractDocumentText(String path) async {
  final raw = await compute(_extractInIsolate, path);
  if (raw == null) throw const PdfPasswordException();
  final pageTexts = <String>[];
  final lineRects = <List<(String, (double, double, double, double))>>[];
  for (final page in raw) {
    pageTexts.add(page['text'] as String);
    lineRects.add([
      for (final line in page['lines'] as List<dynamic>)
        (
          (line as List<dynamic>)[0] as String,
          (
            (line[1] as num).toDouble(),
            (line[2] as num).toDouble(),
            (line[3] as num).toDouble(),
            (line[4] as num).toDouble(),
          ),
        ),
    ]);
  }
  return ExtractedText(pageTexts, lineRects);
}

/// Top-level for compute(). Returns null when the file needs a password.
/// Line bounds from PdfTextExtractor are in unrotated page points; they are
/// converted here to display-normalized rects via the page rotation.
List<Map<String, Object?>>? _extractInIsolate(String path) {
  final bytes = File(path).readAsBytesSync();
  PdfDocument doc;
  try {
    doc = PdfDocument(inputBytes: bytes);
  } catch (e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('password') || msg.contains('encrypt')) return null;
    rethrow;
  }
  try {
    final extractor = PdfTextExtractor(doc);
    final pages = <Map<String, Object?>>[];
    for (var i = 0; i < doc.pages.count; i++) {
      final page = doc.pages[i];
      final size = page.size;
      final rotation = page.rotation.index * 90;
      final lines = <List<Object?>>[];
      for (final line in extractor.extractTextLines(
        startPageIndex: i,
        endPageIndex: i,
      )) {
        final b = line.bounds;
        final a = pdfPointToNorm(b.left, b.top, size.width, size.height, rotation);
        final c = pdfPointToNorm(
          b.right,
          b.bottom,
          size.width,
          size.height,
          rotation,
        );
        lines.add([
          normalizeForSearch(line.text),
          a.x < c.x ? a.x : c.x,
          a.y < c.y ? a.y : c.y,
          a.x < c.x ? c.x : a.x,
          a.y < c.y ? c.y : a.y,
        ]);
      }
      pages.add({
        'text': extractor.extractText(startPageIndex: i, endPageIndex: i),
        'lines': lines,
      });
    }
    return pages;
  } finally {
    doc.dispose();
  }
}

/// Bottom sheet: query field + results. [onJump] receives the chosen hit;
/// the sheet stays open so the user can hop between matches, and the
/// reader highlights [ExtractedText.search] rects meanwhile.
class ReaderSearchSheet extends StatefulWidget {
  const ReaderSearchSheet({
    super.key,
    required this.extracted,
    required this.onJump,
    required this.onHitsChanged,
  });

  final ExtractedText extracted;
  final void Function(SearchHit hit) onJump;
  final void Function(List<SearchHit> hits) onHitsChanged;

  @override
  State<ReaderSearchSheet> createState() => _ReaderSearchSheetState();
}

class _ReaderSearchSheetState extends State<ReaderSearchSheet> {
  final _controller = TextEditingController();
  List<SearchHit> _hits = const [];
  bool _searched = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _run(String query) {
    final hits = widget.extracted.search(query);
    setState(() {
      _hits = hits;
      _searched = query.trim().isNotEmpty;
    });
    widget.onHitsChanged(hits);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 14,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'ابحث داخل الملف…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _hits.isEmpty
                  ? null
                  : Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          '${_hits.length} نتيجة',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onChanged: _run,
            onSubmitted: _run,
          ),
          const SizedBox(height: 10),
          if (widget.extracted.isScanned)
            const _Note(
              'الملف ده شكله ممسوح ضوئيًا (صور)، فمفيش نص قابل للبحث. '
              'البحث بيشتغل في الملفات اللي فيها نص حقيقي.',
            )
          else if (_searched && _hits.isEmpty)
            const _Note('مفيش نتائج للكلمة دي في الملف.')
          else if (_hits.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _hits.length,
                itemBuilder: (context, i) {
                  final hit = _hits[i];
                  return ListTile(
                    dense: true,
                    leading: Chip(label: Text('${hit.page + 1}')),
                    title: Text(
                      hit.snippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => widget.onJump(hit),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
