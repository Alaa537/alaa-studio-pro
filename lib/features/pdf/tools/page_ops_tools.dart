import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../page_picker.dart';
import '../pdf_service.dart';
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// Button that opens the visual page picker for the current file.
Widget pickerButton({
  required BuildContext context,
  required String label,
  required VoidCallback? onPressed,
}) {
  return OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.grid_view_rounded),
    label: Text(label),
  );
}

/// pdf_split — extract chosen pages (visual picker; manual range in
/// advanced options).
class PdfSplitTool extends PdfToolWidget {
  const PdfSplitTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfSplitTool> createState() => _PdfSplitToolState();
}

class _PdfSplitToolState extends PdfToolState<PdfSplitTool> {
  List<int> _selected = [];
  bool _manualDirty = false;

  @override
  String get toolId => 'pdf_split';
  @override
  String get runLabel => 'استخراج الصفحات';
  @override
  IconData get runIcon => Icons.call_split_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {'compression': 'normal'};

  @override
  void onFileChanged(PickedFile? file) {
    _selected = [];
    _manualDirty = false;
  }

  Future<void> _pick(PickedFile file) async {
    final result = await openPagePicker(
      context,
      path: file.path,
      initialSelected: _selected,
      title: 'اختيار الصفحات للاستخراج',
    );
    if (result != null && mounted) {
      setState(() => _selected = result.selected);
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (file != null) ...[
          fileInfoLine(context, file, pages: pages, unlocked: password != null),
          const SizedBox(height: 12),
        ],
        pickerButton(
          context: context,
          label: 'اختيار الصفحات بصريًا',
          onPressed: file == null ? null : () => _pick(file),
        ),
        const SizedBox(height: 10),
        selectionSummary(context, _selected),
      ],
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl('range', '1-2'),
          onChanged: (_) => _manualDirty = true,
          keyboardType: TextInputType.text,
          decoration: InputDecoration(
            labelText: 'أو اكتب الصفحات يدويًا',
            hintText: 'مثال: 1-3, 5, 8',
            helperText: pages == null
                ? 'لو كتبت هنا، هنستخدم الكتابة بدل التحديد البصري'
                : 'الملف فيه $pages صفحة — الكتابة هنا تتغلب على التحديد البصري',
            prefixIcon: const Icon(Icons.content_cut_rounded),
          ),
        ),
        const SizedBox(height: 16),
        sectionLabel(context, 'مستوى الضغط عند الحفظ'),
        const SizedBox(height: 8),
        compressionChips(settings),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final manual = ctrl('range').text.trim();
    // Manual text wins only when the user actually typed it;
    // otherwise the visual selection is the choice.
    final range = _manualDirty && manual.isNotEmpty
        ? manual
        : _selected.isNotEmpty
        ? indicesToRangeText(_selected)
        : manual;
    if (range.isEmpty) {
      snack('اختر الصفحات الأول، بصريًا أو بالكتابة زي: 1-3,5', error: true);
      return;
    }
    await runPdfJob(
      title: 'استخراج الصفحات',
      resultTitle: 'تم استخراج الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ استخراج الصفحات…');
        return PdfService.instance.extractPages(
          files.first.path,
          range,
          password: password,
          compression: compressionLevel(settings),
        );
      },
    );
  }
}

/// pdf_pages — reorder / delete / rotate pages in the visual picker.
class PdfPagesTool extends PdfToolWidget {
  const PdfPagesTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfPagesTool> createState() => _PdfPagesToolState();
}

class _PdfPagesToolState extends PdfToolState<PdfPagesTool> {
  PagePickerResult? _result;

  @override
  String get toolId => 'pdf_pages';
  @override
  String get runLabel => 'حفظ الترتيب الجديد';
  @override
  IconData get runIcon => Icons.save_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {'compression': 'normal'};

  @override
  void onFileChanged(PickedFile? file) => _result = null;

  List<int> get _initialOrder =>
      _result?.selected ??
      (pages == null ? const [] : List.generate(pages!, (i) => i));

  Future<void> _pick(PickedFile file) async {
    final result = await openPagePicker(
      context,
      path: file.path,
      initialSelected: _initialOrder,
      initialRotations: _result?.rotations ?? const {},
      initialDeleted: _result?.deleted ?? const {},
      showPageActions: true,
      title: 'ترتيب وحذف وتدوير الصفحات',
    );
    if (result != null && mounted) setState(() => _result = result);
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final r = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hintText(
          context,
          'افتح الصفحات بصريًا: اسحب للترتيب، ودوّر أو احذف من '
          'الأزرار اللي فوق كل صفحة، وبعدين احفظ.',
        ),
        const SizedBox(height: 12),
        pickerButton(
          context: context,
          label: 'فتح الصفحات بصريًا',
          onPressed: file == null ? null : () => _pick(file),
        ),
        const SizedBox(height: 10),
        hintText(
          context,
          r == null
              ? (pages == null
                    ? 'جارٍ قراءة الملف…'
                    : 'الترتيب الحالي زي الأصل: $pages صفحة.')
              : 'النتيجة: ${r.selected.length} صفحة'
                    '${r.deleted.isEmpty ? '' : ' • محذوف ${r.deleted.length}'}'
                    '${r.rotations.isEmpty ? '' : ' • مدوّر ${r.rotations.length}'}.',
        ),
      ],
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionLabel(context, 'مستوى الضغط عند الحفظ'),
        const SizedBox(height: 8),
        compressionChips(settings),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final order = _initialOrder;
    if (order.isEmpty) {
      snack('لازم تسيب صفحة واحدة على الأقل.', error: true);
      return;
    }
    await runPdfJob(
      title: 'تنظيم الصفحات',
      resultTitle: 'تم حفظ الترتيب الجديد',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تنظيم الصفحات…');
        return PdfService.instance.organize(
          files.first.path,
          order: order,
          rotations: _result?.rotations ?? const {},
          password: password,
          compression: compressionLevel(settings),
        );
      },
    );
  }
}
