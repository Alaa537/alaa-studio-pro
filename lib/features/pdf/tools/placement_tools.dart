import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';
import 'placement_editor.dart';

/// pdf_add_text — Arabic text on a page. Dragging moves the band
/// (top / center / bottom — the positions PdfService supports),
/// pinch changes the font size; the preview shows the real band.
class PdfAddTextTool extends PdfToolWidget {
  const PdfAddTextTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfAddTextTool> createState() => _PdfAddTextToolState();
}

class _PdfAddTextToolState extends PdfToolState<PdfAddTextTool> {
  @override
  String get toolId => 'pdf_add_text';
  @override
  String get runLabel => 'إضافة النص وحفظ';
  @override
  IconData get runIcon => Icons.text_fields_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'fontSize': 22.0,
    'position': 'bottom',
    'color': 0xFF1E1E3C,
  };

  Placement _placement(ToolSettingsController settings) {
    final fontSize = settings.getDouble('fontSize', 22);
    return Placement(
      centerX: 0.5,
      centerY: textBandCenterY(
        settings.getString('position', 'bottom'),
        fontSize,
      ),
      widthFrac: widthFracForFontSize(fontSize),
    );
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final text = ctrl('text').text.trim();
    final color = colorSetting(settings);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl('text'),
          maxLines: 2,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'النص اللي عاوز تكتبه',
            hintText: 'مثال: تمت المراجعة',
            prefixIcon: Icon(Icons.text_fields_rounded),
          ),
        ),
        const SizedBox(height: 14),
        if (file != null)
          PlacementEditor(
            path: file.path,
            page: (pageNumberOf('page') - 1).clamp(0, 1 << 30),
            placement: _placement(settings),
            elementAspect: 6,
            allowRotate: false,
            hint:
                'اسحب النص لفوق أو لتحت عشان تختار مكانه '
                '(أعلى / منتصف / أسفل)، وكبّره بإصبعين. '
                'النص بيتحط أفقيًا في منتصف العرض.',
            elementBuilder: (context, size) => Center(
              child: Text(
                text.isEmpty ? 'النص هنا' : text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: (size.height * 0.52).clamp(9.0, 44.0),
                ),
              ),
            ),
            onChanged: (p) {
              settings.set('position', textBandForY(p.centerY));
              settings.set('fontSize', fontSizeForWidthFrac(p.widthFrac));
            },
          ),
        const SizedBox(height: 14),
        sectionLabel(context, 'لون النص'),
        const SizedBox(height: 8),
        colorRow(settings),
      ],
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final fontSize = settings.getDouble('fontSize', 22);
    final position = settings.getString('position', 'bottom');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pageNumberField(ctrl('page', '1'), pages: pages),
        const SizedBox(height: 14),
        sliderRow(
          context: context,
          label: 'حجم الخط',
          value: fontSize,
          min: 10,
          max: 64,
          display: '${fontSize.round()}',
          divisions: 27,
          onChanged: (v) => settings.set('fontSize', v),
        ),
        const SizedBox(height: 8),
        sectionLabel(context, 'مكان النص'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value) in const [
              ('أعلى الصفحة', 'top'),
              ('المنتصف', 'center'),
              ('أسفل الصفحة', 'bottom'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: position == value,
                onSelected: (_) => settings.set('position', value),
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
    final text = ctrl('text').text.trim();
    if (text.isEmpty) {
      snack('اكتب النص الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'إضافة نص على صفحة',
      resultTitle: 'تمت إضافة النص',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إضافة النص…');
        return PdfService.instance.addText(
          files.first.path,
          text: text,
          pageNumber: pageNumberOf('page'),
          fontSize: settings.getDouble('fontSize', 22),
          color: colorSetting(settings),
          position: settings.getString('position', 'bottom'),
          password: password,
        );
      },
    );
  }
}

/// pdf_watermark — transparent text stamp on every page. The
/// service always centers it rotated -35 degrees; pinch changes the
/// size and the preview is the real result.
class PdfWatermarkTool extends PdfToolWidget {
  const PdfWatermarkTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfWatermarkTool> createState() => _PdfWatermarkToolState();
}

class _PdfWatermarkToolState extends PdfToolState<PdfWatermarkTool> {
  @override
  String get toolId => 'pdf_watermark';
  @override
  String get runLabel => 'تطبيق على كل الصفحات';
  @override
  IconData get runIcon => Icons.water_drop_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'fontSize': 54.0,
    'opacity': 0.28,
  };

  @override
  void initState() {
    super.initState();
    ctrl('text', 'سري');
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final fontSize = settings.getDouble('fontSize', 54);
    final opacity = settings.getDouble('opacity', 0.28);
    final text = ctrl('text').text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl('text'),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'نص العلامة المائية',
            hintText: 'مثال: سري / اسمك',
            prefixIcon: Icon(Icons.water_drop_rounded),
          ),
        ),
        const SizedBox(height: 14),
        if (file != null)
          PlacementEditor(
            path: file.path,
            page: 0,
            placement: watermarkPlacement(fontSize),
            elementAspect: 5,
            allowMove: false,
            allowRotate: false,
            hint:
                'العلامة بتتحط في منتصف كل صفحة مائلة، زي المعاينة '
                'بالظبط. كبّرها أو صغّرها بإصبعين.',
            elementBuilder: (context, size) => Center(
              child: Text(
                text.isEmpty ? 'سري' : text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xFF78788C).withValues(alpha: opacity),
                  fontWeight: FontWeight.w800,
                  fontSize: (size.height * 0.62).clamp(10.0, 64.0),
                ),
              ),
            ),
            onChanged: (p) => settings.set(
              'fontSize',
              (p.widthFrac * 110).clamp(24.0, 110.0).toDouble(),
            ),
          ),
        const SizedBox(height: 14),
        sliderRow(
          context: context,
          label: 'الشفافية',
          value: opacity,
          min: 0.08,
          max: 0.8,
          display: '${(opacity * 100).round()}%',
          divisions: 36,
          onChanged: (v) => settings.set('opacity', v),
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
    final fontSize = settings.getDouble('fontSize', 54);
    return sliderRow(
      context: context,
      label: 'حجم الخط',
      value: fontSize,
      min: 24,
      max: 110,
      display: '${fontSize.round()}',
      divisions: 43,
      onChanged: (v) => settings.set('fontSize', v),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final text = ctrl('text').text.trim();
    if (text.isEmpty) {
      snack('اكتب نص العلامة المائية الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'إضافة العلامة المائية',
      resultTitle: 'تمت إضافة العلامة المائية',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إضافة العلامة المائية…');
        return PdfService.instance.watermark(
          files.first.path,
          text: text,
          fontSize: settings.getDouble('fontSize', 54),
          opacity: settings.getDouble('opacity', 0.28),
          password: password,
        );
      },
    );
  }
}
