import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../../../core/widgets.dart';
import '../pdf_service.dart';
import '../pdf_viewer_screen.dart';
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_view — open the professional reader; the run button keeps
/// the old panel's «حفظ نسخة مضغوطة» action.
class PdfViewTool extends PdfToolWidget {
  const PdfViewTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfViewTool> createState() => _PdfViewToolState();
}

class _PdfViewToolState extends PdfToolState<PdfViewTool> {
  @override
  String get toolId => 'pdf_view';
  @override
  String get runLabel => 'حفظ نسخة مضغوطة';
  @override
  IconData get runIcon => Icons.compress_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {'compression': 'normal'};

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
          const SizedBox(height: 14),
        ],
        PrimaryButton(
          label: 'فتح وعرض الصفحات في القارئ',
          icon: Icons.visibility_rounded,
          colors: colors,
          onPressed: file == null
              ? null
              : () => Navigator.push(
                  context,
                  fadeThroughRoute(
                    PdfViewerScreen(path: file.path, name: file.name),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        hintText(
          context,
          'القارئ فيه بحث وعلامات مرجعية ووضع رسم وتعليق. '
          'وزر التنفيذ تحت بيحفظ نسخة مضغوطة بالمستوى المختار '
          'من الخيارات المتقدمة.',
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
    await runPdfJob(
      title: 'حفظ نسخة مضغوطة',
      resultTitle: 'تم حفظ النسخة المضغوطة',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ ضغط الملف…');
        return PdfService.instance.recompress(
          files.first.path,
          level: compressionLevel(settings),
          password: password,
        );
      },
    );
  }
}

/// pdf_compress — recompress with current size + labelled estimate.
class PdfCompressTool extends PdfToolWidget {
  const PdfCompressTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfCompressTool> createState() => _PdfCompressToolState();
}

class _PdfCompressToolState extends PdfToolState<PdfCompressTool> {
  @override
  String get toolId => 'pdf_compress';
  @override
  String get runLabel => 'ضغط وحفظ نسخة أصغر';
  @override
  IconData get runIcon => Icons.compress_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'compression': 'best'};

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final level = settings.getString('compression', 'best');
    final estimate = compressEstimateFrac(level);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (file != null) ...[
          hintText(
            context,
            'الحجم الحالي: ${formatBytes(file.sizeBytes)}'
            '${pages == null ? '' : ' • $pages صفحة'}. '
            'الحجم المتوقع بعد الضغط تقريبًا: '
            '${formatBytes((file.sizeBytes * estimate.minFrac).round())} – '
            '${formatBytes((file.sizeBytes * estimate.maxFrac).round())} '
            '(تقدير تقريبي، بيختلف حسب محتوى الملف؛ الصور المضغوطة '
            'أصلًا ممكن ما تصغرش كتير).',
          ),
          const SizedBox(height: 14),
        ],
        sectionLabel(context, 'مستوى الضغط'),
        const SizedBox(height: 8),
        compressionChips(settings),
        const SizedBox(height: 10),
        hintText(context, 'الضغط الأقصى بيصغّر الملف أكتر، خصوصًا لو فيه صور.'),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    await runPdfJob(
      title: 'ضغط الملف',
      resultTitle: 'تم ضغط الملف',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ ضغط الملف…');
        return PdfService.instance.recompress(
          files.first.path,
          level: compressionLevel(settings),
          password: password,
        );
      },
    );
  }
}
