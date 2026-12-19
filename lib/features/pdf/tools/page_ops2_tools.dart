import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_logic.dart';
import '../pdf_service.dart';
import 'page_ops_tools.dart' show pickerButton;
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_reverse — reverse page order.
class PdfReverseTool extends PdfToolWidget {
  const PdfReverseTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfReverseTool> createState() => _PdfReverseToolState();
}

class _PdfReverseToolState extends PdfToolState<PdfReverseTool> {
  @override
  String get toolId => 'pdf_reverse';
  @override
  String get runLabel => 'عكس ترتيب الصفحات';
  @override
  IconData get runIcon => Icons.swap_vert_circle_rounded;

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return hintText(
      context,
      'هنعكس ترتيب الصفحات كلها: آخر صفحة هتبقى الأولى. '
      'مفيد لو الملف اتمسح ضوئيًا بالمقلوب.'
      '${pages == null ? '' : ' الملف فيه $pages صفحة.'}',
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    await runPdfJob(
      title: 'عكس ترتيب الصفحات',
      resultTitle: 'تم عكس الترتيب',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ عكس الترتيب…');
        return PdfService.instance.reversePages(
          files.first.path,
          password: password,
        );
      },
    );
  }
}

/// pdf_blank_page — add a blank page at start or end.
class PdfBlankPageTool extends PdfToolWidget {
  const PdfBlankPageTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfBlankPageTool> createState() => _PdfBlankPageToolState();
}

class _PdfBlankPageToolState extends PdfToolState<PdfBlankPageTool> {
  @override
  String get toolId => 'pdf_blank_page';
  @override
  String get runLabel => 'إضافة الصفحة الفاضية';
  @override
  IconData get runIcon => Icons.note_add_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'atStart': false};

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final atStart = settings.getBool('atStart', false);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text('في بداية الملف'),
          selected: atStart,
          onSelected: (_) => settings.set('atStart', true),
        ),
        ChoiceChip(
          label: const Text('في نهاية الملف'),
          selected: !atStart,
          onSelected: (_) => settings.set('atStart', false),
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    await runPdfJob(
      title: 'إضافة صفحة فاضية',
      resultTitle: 'تمت إضافة الصفحة',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إضافة الصفحة…');
        return PdfService.instance.addBlankPage(
          files.first.path,
          atStart: settings.getBool('atStart', false),
          password: password,
        );
      },
    );
  }
}

/// pdf_duplicate — repeat pages; the picker can limit duplication
/// to a chosen subset (composed from extract + duplicate services).
class PdfDuplicateTool extends PdfToolWidget {
  const PdfDuplicateTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfDuplicateTool> createState() => _PdfDuplicateToolState();
}

class _PdfDuplicateToolState extends PdfToolState<PdfDuplicateTool> {
  List<int>? _subset;

  @override
  String get toolId => 'pdf_duplicate';
  @override
  String get runLabel => 'تكرار وحفظ';
  @override
  IconData get runIcon => Icons.content_copy_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {
    'times': 2,
    'mode': 'eachPage',
  };

  @override
  void onFileChanged(PickedFile? file) => _subset = null;

  Future<void> _pick(PickedFile file) async {
    final all = pages == null ? const <int>[] : List.generate(pages!, (i) => i);
    final result = await openPagePicker(
      context,
      path: file.path,
      initialSelected: _subset ?? all,
      title: 'الصفحات اللي هتتكرر',
    );
    if (result != null && mounted) {
      setState(
        () => _subset = (pages != null && result.selected.length == pages)
            ? null
            : result.selected,
      );
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final times = settings.getInt('times', 2);
    final mode = settings.getString('mode', 'eachPage');
    final file = files.firstOrNull;
    final basePages = _subset?.length ?? pages ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('عدد مرات التكرار')),
            IconButton(
              tooltip: 'أقل',
              onPressed: times > 2
                  ? () => settings.set('times', times - 1)
                  : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            Text('$times', style: Theme.of(context).textTheme.titleMedium),
            IconButton(
              tooltip: 'أكثر',
              onPressed: times < 10
                  ? () => settings.set('times', times + 1)
                  : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('كل صفحة ورا نفسها (1,1,2,2)'),
              selected: mode == 'eachPage',
              onSelected: (_) => settings.set('mode', 'eachPage'),
            ),
            ChoiceChip(
              label: const Text('الملف كله ورا بعضه (1,2,1,2)'),
              selected: mode == 'wholeDocument',
              onSelected: (_) => settings.set('mode', 'wholeDocument'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        pickerButton(
          context: context,
          label: 'اختيار صفحات معينة للتكرار',
          onPressed: file == null ? null : () => _pick(file),
        ),
        const SizedBox(height: 10),
        hintText(
          context,
          _subset == null
              ? 'هيتكرر الملف كله${pages == null ? '' : ' ($pages صفحة)'}'
                    '${basePages == 0 ? '' : ' ← النتيجة ${basePages * times} صفحة'}.'
              : 'هيتكرر ${_subset!.length} صفحة محددة: '
                    '${indicesToRangeText(_subset!)} '
                    '← النتيجة ${basePages * times} صفحة.',
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final subset = _subset;
    if (subset != null && subset.isEmpty) {
      snack('اختر صفحة واحدة على الأقل للتكرار.', error: true);
      return;
    }
    final mode = settings.getString('mode', 'eachPage') == 'wholeDocument'
        ? DuplicateMode.wholeDocument
        : DuplicateMode.eachPage;
    await runPdfJob(
      title: 'تكرار الصفحات',
      resultTitle: 'تم تكرار الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تكرار الصفحات…');
        if (subset == null) {
          return PdfService.instance.duplicatePages(
            files.first.path,
            times: settings.getInt('times', 2),
            mode: mode,
            password: password,
          );
        }
        // Subset: extract the chosen pages, duplicate that, then
        // remove the intermediate file (never registered).
        final extracted = await PdfService.instance.extractPages(
          files.first.path,
          indicesToRangeText(subset),
          password: password,
        );
        try {
          if (ctx.isCancelled) throw const JobCancelledException();
          return await PdfService.instance.duplicatePages(
            extracted.path,
            times: settings.getInt('times', 2),
            mode: mode,
          );
        } finally {
          await PdfToolState.deleteQuietly(extracted);
        }
      },
    );
  }
}
