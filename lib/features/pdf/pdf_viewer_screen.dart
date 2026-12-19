import 'package:material_ui/material_ui.dart';

import 'reader/pdf_reader_pro.dart';

/// Backwards-compatible entry point used by Home/Library/PDF studio.
/// The actual reader is [PdfReaderPro] (layouts, themes, search,
/// bookmarks, annotations); this wrapper keeps the original signature.
class PdfViewerScreen extends StatelessWidget {
  const PdfViewerScreen({super.key, required this.path, required this.name});

  final String path;
  final String name;

  @override
  Widget build(BuildContext context) => PdfReaderPro(path: path, name: name);
}
