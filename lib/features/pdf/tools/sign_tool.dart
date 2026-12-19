import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';
import 'placement_editor.dart';
import 'stamp_sign_tools.dart';

/// pdf_sign — draw a signature, then place it on the page by finger.
class PdfSignTool extends PdfToolWidget {
  const PdfSignTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfSignTool> createState() => _PdfSignToolState();
}

class _PdfSignToolState extends PdfToolState<PdfSignTool> with StampPlacement {
  final List<List<Offset>> _signature = [];

  @override
  double get elementAspect => 900 / 420;
  @override
  String get toolId => 'pdf_sign';
  @override
  String get runLabel => 'وضع التوقيع وحفظ';
  @override
  IconData get runIcon => Icons.draw_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'width': 150.0,
    'corner': 'bottomRight',
    'rotation': 0.0,
  };

  Future<Uint8List> _signaturePng() async {
    const w = 900.0;
    const h = 420.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = const Color(0xFF14204D)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _signature) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx * w, stroke.first.dy * h);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx * w, p.dy * h);
      }
      canvas.drawPath(path, paint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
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
        sectionLabel(context, 'ارسم توقيعك هنا بإصبعك'),
        const SizedBox(height: 10),
        Container(
          height: 190,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.stroke),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              Offset norm(Offset p) => Offset(
                (p.dx / constraints.maxWidth).clamp(0, 1),
                (p.dy / constraints.maxHeight).clamp(0, 1),
              );
              return GestureDetector(
                onPanStart: (d) =>
                    setState(() => _signature.add([norm(d.localPosition)])),
                onPanUpdate: (d) => setState(() {
                  if (_signature.isNotEmpty) {
                    _signature.last.add(norm(d.localPosition));
                  }
                }),
                child: CustomPaint(
                  painter: SignaturePainter(_signature),
                  size: Size.infinite,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: _signature.isEmpty
                  ? null
                  : () => setState(() => _signature.removeLast()),
              icon: const Icon(Icons.undo_rounded),
              label: const Text('تراجع'),
            ),
            TextButton.icon(
              onPressed: _signature.isEmpty
                  ? null
                  : () => setState(() => _signature.clear()),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('مسح الكل'),
            ),
          ],
        ),
        if (file != null && _signature.isNotEmpty) ...[
          const SizedBox(height: 10),
          sectionLabel(context, 'حط التوقيع على الصفحة'),
          const SizedBox(height: 10),
          PlacementEditor(
            path: file.path,
            page: (pageNumberOf('page') - 1).clamp(0, 1 << 30),
            placement: placementOf(settings),
            elementAspect: elementAspect,
            allowRotate: true,
            showCorners: true,
            onCorner: (c) => settings.set('corner', c),
            elementBuilder: (context, size) =>
                CustomPaint(painter: SignaturePainter(_signature), size: size),
            onChanged: (p) => applyPlacement(settings, p),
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
  ) => advancedStampSettings(context, settings);

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    if (_signature.isEmpty) {
      snack('ارسم توقيعك الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'وضع التوقيع على الصفحة',
      resultTitle: 'تم وضع التوقيع',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ وضع التوقيع…');
        final bytes = await rotateImageBytes(
          await _signaturePng(),
          settings.getDouble('rotation', 0),
        );
        return PdfService.instance.stampImage(
          files.first.path,
          imageBytes: bytes,
          pageNumber: pageNumberOf('page'),
          widthPt: settings.getDouble('width', 150),
          corner: settings.getString('corner', 'bottomRight'),
          password: password,
          prefix: 'pdf_signed',
        );
      },
    );
  }
}

/// Draws normalized signature strokes.
class SignaturePainter extends CustomPainter {
  SignaturePainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF14204D)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()
        ..moveTo(stroke.first.dx * size.width, stroke.first.dy * size.height);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant SignaturePainter old) => true;
}
