import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import '../tools/pdf_tool_common.dart';
import '../tools/pdf_tool_widgets.dart';
import 'smart_base.dart';
import 'smart_logic.dart';
import 'smart_service.dart';

/// pdf_split_smart — two automatic modes: every part at most X MB
/// (for sending limits), or split at every blank separator page
/// (several scanned documents in one file). Multi-output: all parts
/// land in the library, ResultScreen shows the last part.
class PdfSplitSmartTool extends PdfToolWidget {
  const PdfSplitSmartTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfSplitSmartTool> createState() => _PdfSplitSmartToolState();
}

class _PdfSplitSmartToolState extends SmartToolState<PdfSplitSmartTool> {
  @override
  String get toolId => 'pdf_split_smart';
  @override
  String get runLabel => 'تقسيم وحفظ الأجزاء';
  @override
  IconData get runIcon => Icons.call_split_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {
    'mode': 'size',
    'maxMb': 5.0,
    'sensitivity': 0.4,
  };

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final mode = settings.getString('mode', 'size');
    final maxMb = settings.getDouble('maxMb', 5);
    final sensitivity = settings.getDouble('sensitivity', 0.4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('كل جزء بحجم أقصى'),
              selected: mode == 'size',
              onSelected: (_) => settings.set('mode', 'size'),
            ),
            ChoiceChip(
              label: const Text('عند كل صفحة فاضية'),
              selected: mode == 'blank',
              onSelected: (_) => settings.set('mode', 'blank'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (mode == 'size') ...[
          sliderRow(
            context: context,
            label: 'الحجم الأقصى',
            value: maxMb,
            min: 0.5,
            max: 25,
            display: '${maxMb.toStringAsFixed(maxMb % 1 == 0 ? 0 : 1)} ميجا',
            divisions: 49,
            onChanged: (v) => settings.set('maxMb', v),
          ),
          hintText(
            context,
            'كل جزء هيبقى في حدود الحجم ده على قد ما يقدر. صفحة '
            'واحدة أكبر من الحد هتفضل لوحدها في جزء.',
          ),
        ] else ...[
          sliderRow(
            context: context,
            label: 'الحساسية',
            value: sensitivity,
            min: 0,
            max: 1,
            display: '${(sensitivity * 100).round()}%',
            onChanged: (v) => settings.set('sensitivity', v),
          ),
          hintText(
            context,
            'الصفحات الفاضية هتعتبر فواصل بين المستندات وتتشال '
            'من النتيجة، وكل مجموعة صفحات تبقى ملف لوحدها.',
          ),
        ],
        if (files.isNotEmpty) ...[
          const SizedBox(height: 10),
          hintText(
            context,
            'حجم الملف الحالي: ${formatBytes(files.first.sizeBytes)}'
            '${pages != null ? ' • $pages صفحة' : ''}',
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
    final mode = settings.getString('mode', 'size');
    final result = await runJob<List<File>>(
      title: 'التقسيم الذكي',
      resultOf: (fs) => fs.isEmpty ? null : fs.last,
      resultTitle: 'تم التقسيم الذكي',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        final List<File> parts;
        if (mode == 'size') {
          final maxBytes =
              (settings.getDouble('maxMb', 5) * 1024 * 1024).round();
          parts = await SmartPdfService.instance.splitByMaxSize(
            files.first.path,
            maxBytes: maxBytes,
            password: password,
            onProgress: (p, stage) => ctx.reportProgress(p, stage: stage),
            isCancelled: () => ctx.isCancelled,
          );
        } else {
          final infos = await SmartPdfService.instance.analyzeBlankPages(
            files.first.path,
            onProgress: (p, stage) =>
                ctx.reportProgress((p ?? 0) * 0.7, stage: stage),
            isCancelled: () => ctx.isCancelled,
          );
          final sensitivity = settings.getDouble('sensitivity', 0.4);
          final blanks = {
            for (final info in infos)
              if (isBlankRatio(info.ratio, sensitivity)) info.index,
          };
          if (blanks.isEmpty) {
            throw const FormatException(
              'ملقيناش صفحات فاضية نفصل عندها. زوّد الحساسية أو '
              'استخدم التقسيم بالحجم.',
            );
          }
          parts = await SmartPdfService.instance.splitAtBlankPages(
            files.first.path,
            blankIndices: blanks,
            password: password,
            onProgress: (p, stage) =>
                ctx.reportProgress(0.7 + (p ?? 0) * 0.3, stage: stage),
          );
        }
        if (ctx.isCancelled) {
          for (final f in parts) {
            await PdfToolState.deleteQuietly(f);
          }
          throw const JobCancelledException();
        }
        for (final f in parts.take(parts.length - 1)) {
          await AppState.instance.registerOutput(f, 'pdf');
        }
        return parts;
      },
    );
    if (result != null && mounted) {
      snack('تم تقسيم الملف إلى ${result.length} جزء، كلهم في مكتبتي.');
    }
  }
}
