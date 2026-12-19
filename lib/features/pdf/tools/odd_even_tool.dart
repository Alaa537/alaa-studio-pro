import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_logic.dart';
import '../pdf_service.dart';
import 'page_ops_tools.dart' show pickerButton;
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_odd_even — extract odd or even pages; the picker shows the
/// preselected set and lets the user adjust it.
class PdfOddEvenTool extends PdfToolWidget {
  const PdfOddEvenTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfOddEvenTool> createState() => _PdfOddEvenToolState();
}

class _PdfOddEvenToolState extends PdfToolState<PdfOddEvenTool> {
  List<int>? _customSelection;

  @override
  String get toolId => 'pdf_odd_even';
  @override
  String get runLabel => 'استخراج الصفحات';
  @override
  IconData get runIcon => Icons.format_list_numbered_rtl_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'odd': true};

  @override
  void onFileChanged(PickedFile? file) => _customSelection = null;

  List<int> _defaultSelection(bool odd) =>
      pages == null ? const [] : oddEvenPageOrder(pages!, odd: odd);

  Future<void> _pick(PickedFile file, bool odd) async {
    final result = await openPagePicker(
      context,
      path: file.path,
      initialSelected: _customSelection ?? _defaultSelection(odd),
      title: 'مراجعة الصفحات المحددة',
    );
    if (result != null && mounted) {
      setState(() => _customSelection = result.selected);
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final odd = settings.getBool('odd', true);
    final file = files.firstOrNull;
    final selected = _customSelection ?? _defaultSelection(odd);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('الصفحات الفردية (1، 3، 5…)'),
              selected: odd,
              onSelected: (_) => setState(() {
                settings.set('odd', true);
                _customSelection = null;
              }),
            ),
            ChoiceChip(
              label: const Text('الصفحات الزوجية (2، 4، 6…)'),
              selected: !odd,
              onSelected: (_) => setState(() {
                settings.set('odd', false);
                _customSelection = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        pickerButton(
          context: context,
          label: 'مراجعة التحديد بصريًا',
          onPressed: file == null ? null : () => _pick(file, odd),
        ),
        const SizedBox(height: 10),
        selectionSummary(context, selected),
        const SizedBox(height: 8),
        hintText(
          context,
          'للطباعة على وجهين: اطبع الفردي، اقلب الورق، وبعدين اطبع الزوجي.',
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final odd = settings.getBool('odd', true);
    final custom = _customSelection;
    if (custom != null && custom.isEmpty) {
      snack('اختر صفحة واحدة على الأقل.', error: true);
      return;
    }
    await runPdfJob(
      title: 'استخراج الصفحات ${odd ? 'الفردية' : 'الزوجية'}',
      resultTitle: 'تم استخراج الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ استخراج الصفحات…');
        if (custom == null) {
          return PdfService.instance.extractOddEven(
            files.first.path,
            odd: odd,
            password: password,
          );
        }
        return PdfService.instance.extractPages(
          files.first.path,
          indicesToRangeText(custom),
          password: password,
        );
      },
    );
  }
}
