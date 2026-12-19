import 'package:material_ui/material_ui.dart';

import '../../core/file_service.dart';
import '../../core/widgets.dart';
import '../editor/edit_studio_screen.dart';
import '../pdf/pdf_viewer_screen.dart';
import '../scanner/scanner_screen.dart';
import 'drafts_models.dart';

/// v5 drafts-center resume routing: scanner drafts reopen the scanner,
/// video-edit projects reopen the edit studio, PDF annotation drafts
/// reopen the reader (which offers to continue the annotations).
Future<void> resumeDraft(BuildContext context, DraftEntry draft) async {
  switch (draft.kind) {
    case DraftKind.scanner:
      // .../Drafts/scanner/<draftId>/draft.json
      final parts = draft.storageKey.split('/');
      final id = parts.length >= 2 ? parts[parts.length - 2] : null;
      await Navigator.push(
        context,
        fadeThroughRoute(ScannerScreen(draftId: id)),
      );
    case DraftKind.videoEdit:
      final source = draft.sourcePath;
      if (source == null || source.isEmpty) {
        showSnack(
          context,
          'ملف الفيديو الأصلي مش معروف للمسودة دي.',
          error: true,
        );
        return;
      }
      await Navigator.push(context, fadeThroughRoute(EditStudioScreen(source)));
    case DraftKind.pdfAnnotations:
      final source = draft.sourcePath;
      if (source == null || source.isEmpty) {
        showSnack(
          context,
          'افتح ملف الـPDF الأصلي وهيعرض عليك تكمل التعليقات.',
          error: true,
        );
        return;
      }
      await Navigator.push(
        context,
        fadeThroughRoute(
          PdfViewerScreen(path: source, name: source.split('/').last),
        ),
      );
    case DraftKind.toolSettings:
    case DraftKind.generic:
      showSnack(context, 'المسودة دي ملهاش شاشة متابعة مباشرة.');
  }
}
