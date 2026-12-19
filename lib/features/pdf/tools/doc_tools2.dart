import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' show PdfPageSize;

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_logic.dart';
import '../pdf_service.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_bates — sequential official numbering stamp on every page.
class PdfBatesTool extends PdfToolWidget {
  const PdfBatesTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfBatesTool> createState() => _PdfBatesToolState();
}

class _PdfBatesToolState extends PdfToolState<PdfBatesTool> {
  @override
  String get toolId => 'pdf_bates';
  @override
  String get runLabel => 'ختم كل الصفحات';
  @override
  IconData get runIcon => Icons.confirmation_number_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'digits': 4,
    'withDate': false,
    'corner': 'bottomRight',
  };

  @override
  void initState() {
    super.initState();
    ctrl('prefix', 'DOC');
    ctrl('start', '1');
  }

  String _preview(ToolSettingsController settings) => batesLabel(
    prefix: ctrl('prefix').text,
    startNumber: int.tryParse(ctrl('start').text.trim()) ?? 1,
    index: 0,
    digits: settings.getInt('digits', 4),
    date: settings.getBool('withDate', false) ? DateTime.now() : null,
  );

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: ctrl('prefix'),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'البادئة (مثال: DOC)',
                  prefixIcon: Icon(Icons.abc_rounded),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: ctrl('start'),
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'رقم البداية',
                  prefixIcon: Icon(Icons.pin_rounded),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        hintText(context, 'معاينة أول ختم: ${_preview(settings)}'),
      ],
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final digits = settings.getInt('digits', 4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in [3, 4, 5, 6])
              ChoiceChip(
                label: Text('$d خانات'),
                selected: digits == d,
                onSelected: (_) => settings.set('digits', d),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إضافة تاريخ اليوم جنب الرقم'),
          value: settings.getBool('withDate', false),
          onChanged: (v) => settings.set('withDate', v),
        ),
        sectionLabel(context, 'مكان الختم'),
        const SizedBox(height: 8),
        cornerChips(settings, includeCenter: false),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    await runPdfJob(
      title: 'الترقيم الرسمي',
      resultTitle: 'تم ختم كل الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ ختم الصفحات…');
        return PdfService.instance.batesStamp(
          files.first.path,
          prefix: ctrl('prefix').text,
          startNumber: int.tryParse(ctrl('start').text.trim()) ?? 1,
          digits: settings.getInt('digits', 4),
          withDate: settings.getBool('withDate', false),
          corner: settings.getString('corner', 'bottomRight'),
          password: password,
        );
      },
    );
  }
}

/// pdf_resize_pages — unify page size (A4 / A5 / Letter) + margin.
class PdfResizePagesTool extends PdfToolWidget {
  const PdfResizePagesTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfResizePagesTool> createState() => _PdfResizePagesToolState();
}

class _PdfResizePagesToolState extends PdfToolState<PdfResizePagesTool> {
  static const _presets = <(String, ui.Size)>[
    ('A4', PdfPageSize.a4),
    ('A5', PdfPageSize.a5),
    ('Letter', PdfPageSize.letter),
  ];

  @override
  String get toolId => 'pdf_resize_pages';
  @override
  String get runLabel => 'توحيد مقاس الصفحات';
  @override
  IconData get runIcon => Icons.fit_screen_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'sizeIndex': 0,
    'margin': 24.0,
  };

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final index = settings.getInt('sizeIndex', 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _presets.length; i++)
              ChoiceChip(
                label: Text(_presets[i].$1),
                selected: index == i,
                onSelected: (_) => settings.set('sizeIndex', i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        hintText(
          context,
          'المحتوى هيتصغّر أو يتكبّر عشان يملأ المقاس الجديد من غير قص.',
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
    final margin = settings.getDouble('margin', 24);
    return sliderRow(
      context: context,
      label: 'الهامش',
      value: margin,
      min: 0,
      max: 72,
      display: '${margin.round()} نقطة',
      divisions: 12,
      onChanged: (v) => settings.set('margin', v),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final index = settings.getInt('sizeIndex', 0).clamp(0, _presets.length - 1);
    await runPdfJob(
      title: 'تغيير مقاس الصفحات',
      resultTitle: 'تم توحيد مقاس الصفحات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تغيير المقاس…');
        return PdfService.instance.resizePages(
          files.first.path,
          targetSize: _presets[index].$2,
          marginPt: settings.getDouble('margin', 24),
          password: password,
        );
      },
    );
  }
}
