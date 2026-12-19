import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../scanner/scanner_screen.dart';
import 'blank_pages_tool.dart';
import 'crop_pages_tool.dart';
import 'form_fill_tool.dart';
import 'redact_auto_tool.dart';
import 'smart_defs.dart';
import 'split_smart_tool.dart';

export 'smart_defs.dart';
export 'smart_name.dart';

/// Registry for v5 part 3 (scanner) + part 4 (smart PDF tools).
///
/// Coordinator wiring (catalog / home / assistant — not done here):
/// 1. Merge [kSmartToolDefs] into kTools (6 new ids: scan_document,
///    pdf_redact_auto, pdf_blank_pages, pdf_split_smart,
///    pdf_form_fill, pdf_crop_pages). The existing 81 are untouched.
/// 2. Route tool ids through [buildSmartTool] (returns null for
///    non-smart ids, so it can sit in front of the existing router).
/// 3. Drafts center: scanner drafts live at
///    `<appDocuments>/AlaaStudioPro/Drafts/scanner/<draftId>/draft.json`
///    (+ `pages/*.jpg`); resume with `ScannerScreen(draftId: id)`.
///    Full schema in scanner/scan_models.dart + scan_draft_store.dart.
/// 4. ResultScreen: drop `SmartNameSuggestion(pdfPath: ...)` for
///    kind == pdf (see smart_name.dart contract).
///
/// Hidden: pdf_extract_images is intentionally not registered —
/// syncfusion_flutter_pdf 36.1.28 has no image-extraction API
/// (no PdfImageExtractor / extractImages in the package).
const Set<String> kSmartToolIds = {
  'scan_document',
  'pdf_redact_auto',
  'pdf_blank_pages',
  'pdf_split_smart',
  'pdf_form_fill',
  'pdf_crop_pages',
};

bool isSmartToolId(String id) => kSmartToolIds.contains(id);

/// Builds the screen for a smart/scanner tool id, or null when the
/// id belongs to another family. [initialFiles] / [presetSettings]
/// follow the same contract as the migrated PDF tools.
Widget? buildSmartTool(
  String id, {
  List<PickedFile> initialFiles = const [],
  Map<String, Object?> presetSettings = const {},
}) {
  return switch (id) {
    'scan_document' => const ScannerScreen(),
    'pdf_redact_auto' => PdfRedactAutoTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_blank_pages' => PdfBlankPagesTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_split_smart' => PdfSplitSmartTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_form_fill' => PdfFormFillTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_crop_pages' => PdfCropPagesTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    _ => null,
  };
}

/// Convenience for catalog merging: defs keyed by id.
Map<String, ToolDef> get smartToolDefsById => {
  for (final def in kSmartToolDefs) def.id: def,
};
