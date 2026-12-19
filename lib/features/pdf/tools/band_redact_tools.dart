import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_logic.dart';
import '../pdf_service.dart';
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';
import 'placement_editor.dart';

/// pdf_page_numbers — numbers at the bottom center of every page
/// (the service's fixed position), previewed live.
class PdfPageNumbersTool extends PdfToolWidget {
  const PdfPageNumbersTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfPageNumbersTool> createState() => _PdfPageNumbersToolState();
}

class _PdfPageNumbersToolState extends PdfToolState<PdfPageNumbersTool> {
  @override
  String get toolId => 'pdf_page_numbers';
  @override
  String get runLabel => 'ترقيم كل الصفحات';
  @override
  IconData get runIcon => Icons.format_list_numbered_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'withTotal': true};

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final withTotal = settings.getBool('withTotal', true);
    final total = pages ?? 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إظهار العدد الكلي (مثال: 3 / 10)'),
          value: withTotal,
          onChanged: (v) => settings.set('withTotal', v),
        ),
        const SizedBox(height: 10),
        if (file != null)
          PlacementEditor(
            path: file.path,
            page: 0,
            placement: pageNumberPlacement,
            elementAspect: 5,
            allowMove: false,
            allowScale: false,
            hint: 'الرقم بيتحط أسفل منتصف كل صفحة، زي المعاينة بالظبط.',
            elementBuilder: (context, size) => Center(
              child: Text(
                withTotal ? '1 / $total' : '1',
                style: TextStyle(
                  color: const Color(0xFF5A5A6E),
                  fontSize: (size.height * 0.7).clamp(9.0, 26.0),
                ),
              ),
            ),
            onChanged: (_) {},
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
      title: 'ترقيم الصفحات',
      resultTitle: 'تم ترقيم الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ ترقيم الصفحات…');
        return PdfService.instance.addPageNumbers(
          files.first.path,
          password: password,
          withTotal: settings.getBool('withTotal', true),
        );
      },
    );
  }
}

/// pdf_header_footer — fixed top/bottom bands, previewed live with
/// {page}/{total} expanded for the first page.
class PdfHeaderFooterTool extends PdfToolWidget {
  const PdfHeaderFooterTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfHeaderFooterTool> createState() => _PdfHeaderFooterToolState();
}

class _PdfHeaderFooterToolState extends PdfToolState<PdfHeaderFooterTool> {
  @override
  String get toolId => 'pdf_header_footer';
  @override
  String get runLabel => 'تطبيق على كل الصفحات';
  @override
  IconData get runIcon => Icons.view_day_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {'fontSize': 12.0};

  Widget _band(
    BuildContext context,
    PickedFile file,
    String text,
    double centerY,
    double fontSize,
  ) {
    final shown = expandPagePlaceholders(
      text.trim().isEmpty ? 'النص هنا' : text.trim(),
      page: 1,
      total: pages ?? 1,
    );
    return PlacementEditor(
      path: file.path,
      page: 0,
      placement: Placement(
        centerX: 0.5,
        centerY: centerY,
        widthFrac: widthFracForFontSize(fontSize * 2),
      ),
      elementAspect: 10,
      allowMove: false,
      maxHeight: 300,
      hint: 'معاينة حية لمكان النص على الصفحة الأولى.',
      elementBuilder: (context, size) => Center(
        child: Text(
          shown,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: const Color(0xFF505069),
            fontSize: (size.height * 0.66).clamp(8.0, 30.0),
          ),
        ),
      ),
      onChanged: (_) {},
    );
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final fontSize = settings.getDouble('fontSize', 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl('header'),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'الترويسة (أعلى كل صفحة)',
            hintText: 'مثال: شركة الأمل — تقرير شهري',
            prefixIcon: Icon(Icons.vertical_align_top_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: ctrl('footer'),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'التذييل (أسفل كل صفحة)',
            hintText: 'مثال: صفحة {page} من {total}',
            prefixIcon: Icon(Icons.vertical_align_bottom_rounded),
          ),
        ),
        const SizedBox(height: 10),
        hintText(
          context,
          'تقدر تستخدم {page} لرقم الصفحة و{total} لعدد الصفحات الكلي.',
        ),
        if (file != null) ...[
          const SizedBox(height: 14),
          if (ctrl('header').text.trim().isNotEmpty)
            _band(
              context,
              file,
              ctrl('header').text,
              headerBandCenterY(fontSize),
              fontSize,
            )
          else if (ctrl('footer').text.trim().isNotEmpty)
            _band(
              context,
              file,
              ctrl('footer').text,
              footerBandCenterY(fontSize),
              fontSize,
            ),
        ],
      ],
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final fontSize = settings.getDouble('fontSize', 12);
    return sliderRow(
      context: context,
      label: 'حجم الخط',
      value: fontSize,
      min: 9,
      max: 22,
      display: '${fontSize.round()}',
      divisions: 13,
      onChanged: (v) => settings.set('fontSize', v),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    if (ctrl('header').text.trim().isEmpty &&
        ctrl('footer').text.trim().isEmpty) {
      snack('اكتب نص الترويسة أو التذييل الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'الترويسة والتذييل',
      resultTitle: 'تم تطبيق الترويسة والتذييل',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تطبيق الترويسة والتذييل…');
        return PdfService.instance.headerFooter(
          files.first.path,
          header: ctrl('header').text,
          footer: ctrl('footer').text,
          fontSize: settings.getDouble('fontSize', 12),
          password: password,
        );
      },
    );
  }
}
