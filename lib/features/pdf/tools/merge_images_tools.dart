import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import '../reader/page_renderer.dart';
import 'page_picker_cell.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// Drag-to-reorder file list with first-page thumbnails, page
/// counts and names (merge / images-to-PDF). The local order is the
/// output order; ToolScaffold still owns picking/removing.
class ReorderFileList extends StatefulWidget {
  const ReorderFileList({
    super.key,
    required this.files,
    required this.order,
    required this.onOrderChanged,
    required this.isPdf,
  });

  final List<PickedFile> files;

  /// Paths in output order (subset/permutation of [files]).
  final List<String> order;
  final ValueChanged<List<String>> onOrderChanged;
  final bool isPdf;

  @override
  State<ReorderFileList> createState() => _ReorderFileListState();
}

class _ReorderFileListState extends State<ReorderFileList> {
  final Map<String, PageRenderer> _renderers = {};
  final Map<String, int?> _pageCounts = {};

  List<PickedFile> get _ordered {
    final byPath = {for (final f in widget.files) f.path: f};
    return [
      for (final p in widget.order)
        if (byPath[p] != null) byPath[p]!,
      for (final f in widget.files)
        if (!widget.order.contains(f.path)) f,
    ];
  }

  @override
  void dispose() {
    for (final r in _renderers.values) {
      r.dispose();
    }
    super.dispose();
  }

  PageRenderer _rendererFor(String path) => _renderers.putIfAbsent(path, () {
    final r = PageRenderer(path, widthPx: 200, cacheSize: 2);
    unawaited(
      PdfService.instance
          .info(path)
          .then((info) {
            if (mounted) setState(() => _pageCounts[path] = info.pages);
          })
          .catchError((Object _) {
            if (mounted) setState(() => _pageCounts[path] = null);
          }),
    );
    return r;
  });

  @override
  Widget build(BuildContext context) {
    final files = _ordered;
    if (files.isEmpty) {
      return hintText(context, 'لسه مخترتش ملفات.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hintText(
          context,
          'اسحب أي ملف من علامة السحب عشان تغيّر ترتيبه في النتيجة.',
        ),
        const SizedBox(height: 10),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: files.length,
          onReorderItem: (oldIndex, newIndex) {
            final paths = files.map((f) => f.path).toList();
            final item = paths.removeAt(oldIndex);
            paths.insert(newIndex, item);
            widget.onOrderChanged(paths);
          },
          itemBuilder: (context, i) => _row(context, files[i], i),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, PickedFile file, int index) {
    final theme = Theme.of(context);
    final pageCount = widget.isPdf ? _pageCounts[file.path] : null;
    return Padding(
      key: ValueKey(file.path),
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.stroke),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 42,
                height: 54,
                child: widget.isPdf
                    ? PageThumb(renderer: _rendererFor(file.path), page: 0)
                    : Image.file(
                        File(file.path),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: AppColors.card,
                          child: Icon(
                            Icons.broken_image_rounded,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${index + 1}. ${file.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${pageCount == null ? '' : '$pageCount صفحة • '}'
                    '${formatBytes(file.sizeBytes)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.drag_handle_rounded, color: AppColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// pdf_merge — merge several PDFs in a chosen order.
class PdfMergeTool extends PdfToolWidget {
  const PdfMergeTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfMergeTool> createState() => _PdfMergeToolState();
}

class _PdfMergeToolState extends PdfToolState<PdfMergeTool> {
  List<String> _order = [];

  @override
  String get toolId => 'pdf_merge';
  @override
  String get runLabel => 'دمج الملفات';
  @override
  IconData get runIcon => Icons.merge_type_rounded;
  @override
  bool get allowMultiple => true;
  @override
  int get minFiles => 2;
  @override
  String get fileStepTitle => 'اختر ملفات PDF للدمج';
  @override
  String get pickLabel => 'اضغط لاختيار ملفات PDF';

  List<PickedFile> _orderedFiles(List<PickedFile> files) {
    final byPath = {for (final f in files) f.path: f};
    return [
      for (final p in _order)
        if (byPath[p] != null) byPath[p]!,
      for (final f in files)
        if (!_order.contains(f.path)) f,
    ];
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return ReorderFileList(
      files: files,
      order: _order,
      isPdf: true,
      onOrderChanged: (o) => setState(() => _order = o),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final ordered = _orderedFiles(files);
    if (ordered.length < 2) {
      snack('اختر ملفين على الأقل للدمج.', error: true);
      return;
    }
    await runPdfJob(
      title: 'دمج ${ordered.length} ملف',
      resultTitle: 'تم دمج الملفات',
      originalSizeBytes: ordered.fold<int>(0, (a, f) => a + f.sizeBytes),
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ دمج الملفات…');
        return PdfService.instance.merge(
          ordered.map((f) => f.path).toList(),
          password: password,
        );
      },
    );
  }
}

/// pdf_images_to_pdf — images into one PDF, in a chosen order.
class PdfImagesToPdfTool extends PdfToolWidget {
  const PdfImagesToPdfTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfImagesToPdfTool> createState() => _PdfImagesToPdfToolState();
}

class _PdfImagesToPdfToolState extends PdfToolState<PdfImagesToPdfTool> {
  List<String> _order = [];

  @override
  String get toolId => 'pdf_images_to_pdf';
  @override
  String get runLabel => 'إنشاء PDF من الصور';
  @override
  IconData get runIcon => Icons.picture_as_pdf_rounded;
  @override
  bool get allowMultiple => true;
  @override
  FileType get fileType => FileType.image;
  @override
  List<String>? get extensions => null;
  @override
  String get fileStepTitle => 'اختر الصور';
  @override
  String get pickLabel => 'اضغط لاختيار الصور';

  @override
  void probe(List<PickedFile> files) {
    // No PDF to probe in this tool.
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return ReorderFileList(
      files: files,
      order: _order,
      isPdf: false,
      onOrderChanged: (o) => setState(() => _order = o),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final byPath = {for (final f in files) f.path: f};
    final ordered = [
      for (final p in _order)
        if (byPath[p] != null) byPath[p]!,
      for (final f in files)
        if (!_order.contains(f.path)) f,
    ];
    if (ordered.isEmpty) {
      snack('اختر صورة واحدة على الأقل.', error: true);
      return;
    }
    await runPdfJob(
      title: 'إنشاء PDF من ${ordered.length} صورة',
      resultTitle: 'تم إنشاء ملف PDF',
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إنشاء ملف PDF…');
        return PdfService.instance.imagesToPdf(
          ordered.map((f) => f.path).toList(),
        );
      },
    );
  }
}
