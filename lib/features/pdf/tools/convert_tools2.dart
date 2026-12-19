import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/native_bridge.dart';
import '../../../core/tool_scaffold.dart';
import '../../image/image_ops.dart' show opPagePrintMode;
import '../pdf_service.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_to_images — every page as a PNG in the library.
class PdfToImagesTool extends PdfToolWidget {
  const PdfToImagesTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfToImagesTool> createState() => _PdfToImagesToolState();
}

class _PdfToImagesToolState extends PdfToolState<PdfToImagesTool> {
  @override
  String get toolId => 'pdf_to_images';
  @override
  String get runLabel => 'تحويل كل الصفحات لصور';
  @override
  IconData get runIcon => Icons.collections_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {'width': 1600};

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return hintText(
      context,
      'هيتم تحويل كل صفحة لصورة PNG وحفظها في مكتبتي.'
      '${pages == null ? '' : ' الملف فيه $pages صفحة.'}',
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final width = settings.getInt('width', 1600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionLabel(context, 'جودة الصور'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, w) in const [
              ('جودة متوسطة', 1200),
              ('جودة عالية', 1600),
              ('جودة قصوى', 2200),
            ])
              ChoiceChip(
                label: Text(label),
                selected: width == w,
                onSelected: (_) => settings.set('width', w),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final result = await runJob<List<File>>(
      title: 'تحويل الصفحات لصور',
      outputKind: 'image',
      resultOf: (fs) => fs.isEmpty ? null : fs.last,
      resultTitle: 'تم تحويل الصفحات لصور',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        final created = <File>[];
        try {
          final count = await NativeBridge.pdfPageCount(files.first.path);
          if (count <= 0) {
            throw const FormatException('مش قادر أقرأ صفحات الملف ده.');
          }
          for (var i = 0; i < count; i++) {
            if (ctx.isCancelled) throw const JobCancelledException();
            ctx.reportProgress(
              (i + 1) / count,
              stage: 'جارٍ تحويل صفحة ${i + 1} من $count…',
            );
            final out = await OutputDirs.newFile(
              'image',
              'pdf_page_${i + 1}',
              'png',
            );
            created.add(out);
            await NativeBridge.renderPdfPage(
              pdfPath: files.first.path,
              pageIndex: i,
              outPath: out.path,
              widthPx: settings.getInt('width', 1600),
            );
          }
          if (ctx.isCancelled) throw const JobCancelledException();
          for (final f in created.take(created.length - 1)) {
            await AppState.instance.registerOutput(f, 'image');
          }
          return created;
        } catch (e) {
          // Cancel/error: no incomplete page images stay behind.
          for (final f in created) {
            await PdfToolState.deleteQuietly(f);
          }
          if (e is JobCancelledException || e is FormatException) rethrow;
          throw const FormatException(
            'تعذر التحويل. لو الملف محمي بكلمة مرور، احفظ نسخة '
            'بدون حماية الأول.',
          );
        }
      },
    );
    if (result != null && mounted) {
      snack('تم تحويل ${result.length} صفحة لصور، كلهم في مكتبتي.');
    }
  }
}

/// pdf_print_mode — re-render pages gray / B&W / inverted for print.
class PdfPrintModeTool extends PdfToolWidget {
  const PdfPrintModeTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfPrintModeTool> createState() => _PdfPrintModeToolState();
}

class _PdfPrintModeToolState extends PdfToolState<PdfPrintModeTool> {
  @override
  String get toolId => 'pdf_print_mode';
  @override
  String get runLabel => 'تحويل وحفظ PDF جديد';
  @override
  IconData get runIcon => Icons.print_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'mode': 'gray',
    'width': 1600,
  };

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final mode = settings.getString('mode', 'gray');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value) in const [
              ('رمادي — توفير حبر', 'gray'),
              ('أبيض وأسود — أقصى توفير', 'bw'),
              ('عكس ألوان — وضع ليلي', 'invert'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: mode == value,
                onSelected: (_) => settings.set('mode', value),
              ),
          ],
        ),
        const SizedBox(height: 12),
        hintText(
          context,
          'الصفحات هتتعاد رسمها كصور بالوضع المختار. النص مش هيبقى '
          'قابل للتحديد بعد التحويل، لكن الشكل هيبقى زي الأصل بالظبط.',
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
    final width = settings.getInt('width', 1600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionLabel(context, 'جودة إعادة الرسم'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, w) in const [
              ('جودة متوسطة', 1200),
              ('جودة عالية', 1600),
              ('جودة قصوى', 2200),
            ])
              ChoiceChip(
                label: Text(label),
                selected: width == w,
                onSelected: (_) => settings.set('width', w),
              ),
          ],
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
      title: 'وضع الطباعة الذكي',
      resultTitle: 'تم إنشاء نسخة الطباعة',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        final tempFiles = <File>[];
        try {
          final count = await NativeBridge.pdfPageCount(files.first.path);
          if (count <= 0) {
            throw const FormatException('مش قادر أقرأ صفحات الملف ده.');
          }
          final tmp = await getTemporaryDirectory();
          final pageImages = <String>[];
          for (var i = 0; i < count; i++) {
            if (ctx.isCancelled) throw const JobCancelledException();
            ctx.reportProgress(
              (i + 1) / (count + 1),
              stage: 'جارٍ معالجة صفحة ${i + 1} من $count…',
            );
            final rendered = File(
              '${tmp.path}/print_${DateTime.now().millisecondsSinceEpoch}_$i.png',
            );
            tempFiles.add(rendered);
            await NativeBridge.renderPdfPage(
              pdfPath: files.first.path,
              pageIndex: i,
              outPath: rendered.path,
              widthPx: settings.getInt('width', 1600),
            );
            final bytes = await rendered.readAsBytes();
            final transformed = await compute(opPagePrintMode, {
              'bytes': bytes,
              'mode': settings.getString('mode', 'gray'),
            });
            await rendered.writeAsBytes(transformed, flush: true);
            pageImages.add(rendered.path);
          }
          if (ctx.isCancelled) throw const JobCancelledException();
          ctx.reportProgress(1, stage: 'جارٍ حفظ ملف PDF…');
          return await PdfService.instance.pdfFromPageImages(pageImages);
        } on JobCancelledException {
          rethrow;
        } on FormatException {
          rethrow;
        } catch (_) {
          throw const FormatException(
            'تعذر التحويل. لو الملف محمي بكلمة مرور، احفظ نسخة '
            'بدون حماية الأول.',
          );
        } finally {
          for (final f in tempFiles) {
            await PdfToolState.deleteQuietly(f);
          }
        }
      },
    );
  }
}
