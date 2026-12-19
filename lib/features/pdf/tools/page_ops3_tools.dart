import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import 'page_ops_tools.dart' show pickerButton;
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_split_chunks — split into equal parts (multi-output job).
class PdfSplitChunksTool extends PdfToolWidget {
  const PdfSplitChunksTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfSplitChunksTool> createState() => _PdfSplitChunksToolState();
}

class _PdfSplitChunksToolState extends PdfToolState<PdfSplitChunksTool> {
  @override
  String get toolId => 'pdf_split_chunks';
  @override
  String get runLabel => 'تقسيم الملف';
  @override
  IconData get runIcon => Icons.content_copy_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'chunkSize': 5};

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final chunk = settings.getInt('chunkSize', 5);
    final total = pages ?? 0;
    final parts = total == 0 ? 0 : (total + chunk - 1) ~/ chunk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hintText(context, 'كل جزء هيبقى ملف PDF مستقل في مكتبتي.'),
        const SizedBox(height: 8),
        sliderRow(
          context: context,
          label: 'صفحات الجزء',
          value: chunk.toDouble(),
          min: 1,
          max: 50,
          display: '$chunk',
          divisions: 49,
          onChanged: (v) => settings.set('chunkSize', v.round()),
        ),
        if (total > 0)
          hintText(context, 'الملف $total صفحة ← هيتقسم $parts جزء.'),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final result = await runJob<List<File>>(
      title: 'تقسيم الملف لأجزاء',
      resultOf: (fs) => fs.isEmpty ? null : fs.last,
      resultTitle: 'تم تقسيم الملف',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        final parts = await PdfService.instance.splitChunks(
          files.first.path,
          chunkSize: settings.getInt('chunkSize', 5),
          password: password,
          onProgress: (done, total) => ctx.reportProgress(
            total == 0 ? null : done / total,
            stage: 'جارٍ حفظ الجزء $done من $total…',
          ),
        );
        if (ctx.isCancelled) {
          for (final f in parts) {
            await PdfToolState.deleteQuietly(f);
          }
          throw const JobCancelledException();
        }
        // JobManager registers the returned (last) file; register
        // the rest here so every part lands in the library.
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

/// pdf_insert — insert another PDF after a chosen page (visual
/// insertion point; manual number in advanced options).
class PdfInsertTool extends PdfToolWidget {
  const PdfInsertTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfInsertTool> createState() => _PdfInsertToolState();
}

class _PdfInsertToolState extends PdfToolState<PdfInsertTool> {
  PickedFile? _insertFile;
  int? _afterPage; // null = not chosen visually yet

  @override
  String get toolId => 'pdf_insert';
  @override
  String get runLabel => 'إدراج وحفظ';
  @override
  IconData get runIcon => Icons.post_add_rounded;
  @override
  bool get hasAdvanced => true;

  @override
  void onFileChanged(PickedFile? file) => _afterPage = null;

  Future<void> _pickInsert() async {
    try {
      final picked = await pickOne(
        extensions: ['pdf'],
        title: 'اختر الملف اللي هيتدرج',
      );
      if (picked != null && mounted) setState(() => _insertFile = picked);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الملف');
    }
  }

  Future<void> _pickPoint(PickedFile file) async {
    final result = await openPagePicker(
      context,
      path: file.path,
      initialSelected: _afterPage == null || _afterPage == 0
          ? const []
          : [_afterPage! - 1],
      singleSelect: true,
      title: 'يتدرج بعد أي صفحة؟',
    );
    if (result != null && mounted) {
      setState(
        () => _afterPage = result.selected.isEmpty
            ? 0
            : result.selected.first + 1,
      );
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
                  _insertFile?.name ?? 'لسه مخترتش الملف اللي هيتدرج',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_insertFile != null)
                Text(
                  formatBytes(_insertFile!.sizeBytes),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _pickInsert,
          icon: const Icon(Icons.post_add_rounded),
          label: const Text('اختيار الملف اللي هيتدرج'),
        ),
        const SizedBox(height: 12),
        pickerButton(
          context: context,
          label: 'اختيار مكان الإدراج بصريًا',
          onPressed: file == null ? null : () => _pickPoint(file),
        ),
        const SizedBox(height: 10),
        hintText(
          context,
          _afterPage == null
              ? 'مكان الإدراج الافتراضي: بعد الصفحة الأولى.'
              : _afterPage == 0
              ? 'هيتدرج في أول الملف، قبل أي صفحة.'
              : 'هيتدرج بعد الصفحة رقم $_afterPage.',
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
    return TextField(
      controller: ctrl('after', '1'),
      keyboardType: TextInputType.number,
      onChanged: (v) => _afterPage = int.tryParse(v.trim()),
      decoration: InputDecoration(
        labelText: 'يتدرج بعد صفحة رقم',
        helperText: pages == null
            ? '0 يعني في أول الملف'
            : 'من 0 (الأول) إلى $pages (الآخر)',
        prefixIcon: const Icon(Icons.vertical_align_center_rounded),
      ),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final insert = _insertFile;
    if (insert == null) {
      snack('اختر الملف اللي هيتدرج الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'إدراج ملف داخل ملف',
      resultTitle: 'تم إدراج الملف',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إدراج الملف…');
        return PdfService.instance.insertPdf(
          files.first.path,
          insertPath: insert.path,
          afterPage: _afterPage ?? 1,
          password: password,
        );
      },
    );
  }
}
