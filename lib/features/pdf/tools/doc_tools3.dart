import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_logic.dart';
import '../pdf_service.dart';
import 'pdf_tool_common.dart';

/// pdf_clean — remove annotations/links and flatten form fields.
class PdfCleanTool extends PdfToolWidget {
  const PdfCleanTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfCleanTool> createState() => _PdfCleanToolState();
}

class _PdfCleanToolState extends PdfToolState<PdfCleanTool> {
  @override
  String get toolId => 'pdf_clean';
  @override
  String get runLabel => 'تنظيف وحفظ نسخة';
  @override
  IconData get runIcon => Icons.cleaning_services_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {
    'annotations': true,
    'flatten': true,
  };

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('مسح التعليقات والروابط'),
          subtitle: const Text('يشيل كل التعليقات والروابط القابلة للضغط'),
          value: settings.getBool('annotations', true),
          onChanged: (v) => settings.set('annotations', v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تسطيح حقول النماذج'),
          subtitle: const Text('يثبّت البيانات المكتوبة فمحدش يعدّلها'),
          value: settings.getBool('flatten', true),
          onChanged: (v) => settings.set('flatten', v),
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    if (!settings.getBool('annotations', true) &&
        !settings.getBool('flatten', true)) {
      snack('فعّل خيارًا واحدًا على الأقل.', error: true);
      return;
    }
    await runPdfJob(
      title: 'تنظيف الملف',
      resultTitle: 'تم تنظيف الملف',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تنظيف الملف…');
        return PdfService.instance.cleanAndFlatten(
          files.first.path,
          removeAnnotations: settings.getBool('annotations', true),
          flattenForms: settings.getBool('flatten', true),
          password: password,
        );
      },
    );
  }
}

/// pdf_compare — compare two PDFs, report inline + saved as TXT.
class PdfCompareTool extends PdfToolWidget {
  const PdfCompareTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfCompareTool> createState() => _PdfCompareToolState();
}

class _PdfCompareToolState extends PdfToolState<PdfCompareTool> {
  PickedFile? _secondFile;
  String? _report;

  @override
  String get toolId => 'pdf_compare';
  @override
  String get runLabel => 'مقارنة الملفين';
  @override
  IconData get runIcon => Icons.compare_rounded;

  Future<void> _pickSecond() async {
    try {
      final picked = await pickOne(
        extensions: ['pdf'],
        title: 'اختر الملف التاني للمقارنة',
      );
      if (picked != null && mounted) {
        setState(() {
          _secondFile = picked;
          _report = null;
        });
      }
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الملف');
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.stroke),
          ),
          child: Row(
            children: [
              const Icon(Icons.picture_as_pdf_rounded, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _secondFile?.name ?? 'لسه مخترتش الملف التاني',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_secondFile != null)
                Text(
                  formatBytes(_secondFile!.sizeBytes),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _pickSecond,
          icon: const Icon(Icons.compare_rounded),
          label: const Text('اختيار الملف التاني للمقارنة'),
        ),
        if (_report != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.stroke),
            ),
            child: SelectableText(
              _report!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final second = _secondFile;
    if (second == null) {
      snack('اختر الملف التاني للمقارنة الأول.', error: true);
      return;
    }
    final result = await runJob(
      title: 'مقارنة الملفين',
      outputKind: 'text',
      resultOf: (r) => r.$1,
      resultTitle: 'تمت المقارنة',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ مقارنة الملفين…');
        final factsA = await PdfService.instance.facts(
          files.first.path,
          password: password,
        );
        final factsB = await PdfService.instance.facts(second.path);
        final report = pdfCompareReport(factsA, factsB);
        final out = await OutputDirs.newFile('text', 'pdf_compare', 'txt');
        await out.writeAsString(report, flush: true);
        return (out, report);
      },
    );
    if (result != null && mounted) {
      setState(() => _report = result.$2);
      snack('تمت المقارنة، والتقرير اتحفظ في مكتبتي.');
    }
  }
}
