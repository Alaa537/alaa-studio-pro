import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';
import 'placement_editor.dart';

/// pdf_redact — black box over a sensitive area, placed and sized
/// freely by finger (exact fractions), sliders kept in advanced.
class PdfRedactTool extends PdfToolWidget {
  const PdfRedactTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfRedactTool> createState() => _PdfRedactToolState();
}

class _PdfRedactToolState extends PdfToolState<PdfRedactTool> {
  static const double _pageAspect = 210 / 297;
  double _x = 0.1;
  double _y = 0.1;
  double _w = 0.6;
  double _h = 0.08;

  @override
  String get toolId => 'pdf_redact';
  @override
  String get runLabel => 'تغطية الجزء وحفظ';
  @override
  IconData get runIcon => Icons.visibility_off_rounded;
  @override
  bool get hasAdvanced => true;

  double get _aspect => redactAspect(w: _w, h: _h, pageAspect: _pageAspect);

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
        if (file != null)
          PlacementEditor(
            path: file.path,
            page: (pageNumberOf('page') - 1).clamp(0, 1 << 30),
            placement: placementForRedact(
              x: _x,
              y: _y,
              w: _w,
              h: _h,
              pageAspect: _pageAspect,
            ),
            elementAspect: _aspect,
            hint:
                'اسحب المربع الأسود فوق المعلومة الحساسة، '
                'وكبّره أو صغّره بإصبعين.',
            elementBuilder: (context, size) =>
                const ColoredBox(color: Colors.black),
            onChanged: (p) {
              // Keep the box aspect while pinching: width drives
              // both fractions through the current aspect.
              final f = redactFractions(
                p,
                elementAspect: _aspect,
                pageAspect: _pageAspect,
              );
              setState(() {
                _x = f.x;
                _y = f.y;
                _w = f.w;
                _h = f.h;
              });
            },
          ),
        const SizedBox(height: 12),
        hintText(
          context,
          'ملحوظة: التغطية بصرية. لو المعلومة حساسة جدًا، استخدم بعدها '
          'أداة «وضع الطباعة الذكي» عشان الصفحة تتعاد رسمها والنص '
          'المخفي يختفي نهائيًا.',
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
    String pct(double v) => '${(v * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pageNumberField(ctrl('page', '1'), pages: pages),
        const SizedBox(height: 10),
        sliderRow(
          context: context,
          label: 'من الشمال',
          value: _x,
          min: 0,
          max: 0.9,
          display: pct(_x),
          onChanged: (v) => setState(() => _x = v),
        ),
        sliderRow(
          context: context,
          label: 'من فوق',
          value: _y,
          min: 0,
          max: 0.95,
          display: pct(_y),
          onChanged: (v) => setState(() => _y = v),
        ),
        sliderRow(
          context: context,
          label: 'العرض',
          value: _w,
          min: 0.05,
          max: 1,
          display: pct(_w),
          onChanged: (v) => setState(() => _w = v),
        ),
        sliderRow(
          context: context,
          label: 'الارتفاع',
          value: _h,
          min: 0.02,
          max: 0.6,
          display: pct(_h),
          onChanged: (v) => setState(() => _h = v),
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
      title: 'تغطية الجزء الحساس',
      resultTitle: 'تمت تغطية الجزء',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ تغطية الجزء…');
        return PdfService.instance.redactArea(
          files.first.path,
          pageNumber: pageNumberOf('page'),
          xFrac: _x,
          yFrac: _y,
          wFrac: _w,
          hFrac: _h,
          password: password,
        );
      },
    );
  }
}
