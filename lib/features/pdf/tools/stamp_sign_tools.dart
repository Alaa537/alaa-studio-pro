import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import 'pdf_placement.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';
import 'placement_editor.dart';

/// Bakes a rotation into PNG/JPG bytes (transparent background), so
/// a finger-rotated stamp/signature really lands rotated through
/// the existing PdfService.stampImage corner+width settings.
Future<Uint8List> rotateImageBytes(Uint8List bytes, double rotationDeg) async {
  final angle = normalizeAngle(rotationDeg);
  if (angle == 0) return bytes;
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final rad = angle * math.pi / 180;
  final cosA = math.cos(rad).abs();
  final sinA = math.sin(rad).abs();
  final w = (image.width * cosA + image.height * sinA).ceil();
  final h = (image.width * sinA + image.height * cosA).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.translate(w / 2, h / 2);
  canvas.rotate(rad);
  canvas.drawImage(
    image,
    Offset(-image.width / 2, -image.height / 2),
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final out = await picture.toImage(w, h);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  out.dispose();
  return data!.buffer.asUint8List();
}

/// Shared placement state handling for stamp-like tools: drag picks
/// the service corner, pinch sets the width, twist sets rotation.
mixin StampPlacement<T extends PdfToolWidget> on PdfToolState<T> {
  double get elementAspect;

  Placement placementOf(ToolSettingsController settings) {
    final corner = settings.getString('corner', 'bottomRight');
    final widthFrac = widthFracForStampPt(settings.getDouble('width', 150));
    final center = centerForCorner(
      corner,
      widthFrac: widthFrac,
      elementAspect: elementAspect,
      pageAspect: 210 / 297,
    );
    return Placement(
      centerX: center.x,
      centerY: center.y,
      widthFrac: widthFrac,
      rotationDeg: settings.getDouble('rotation', 0),
    );
  }

  void applyPlacement(ToolSettingsController settings, Placement raw) {
    settings.set('corner', cornerForCenter(raw.centerX, raw.centerY));
    settings.set(
      'width',
      stampWidthPt(raw.widthFrac).clamp(60.0, 320.0).toDouble(),
    );
    settings.set('rotation', raw.rotationDeg);
  }

  Widget advancedStampSettings(
    BuildContext context,
    ToolSettingsController settings,
  ) {
    final width = settings.getDouble('width', 150);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pageNumberField(ctrl('page', '1'), pages: pages),
        const SizedBox(height: 14),
        sliderRow(
          context: context,
          label: 'عرض العنصر',
          value: width,
          min: 60,
          max: 320,
          display: '${width.round()} نقطة',
          divisions: 26,
          onChanged: (v) => settings.set('width', v),
        ),
        const SizedBox(height: 8),
        sectionLabel(context, 'المكان'),
        const SizedBox(height: 8),
        cornerChips(settings),
        if (settings.getDouble('rotation', 0) != 0) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: hintText(
                  context,
                  'مدوّر ${settings.getDouble('rotation', 0).round()} درجة.',
                ),
              ),
              TextButton(
                onPressed: () => settings.set('rotation', 0.0),
                child: const Text('إلغاء التدوير'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// pdf_stamp_image — stamp an image on a page, placed by finger.
class PdfStampImageTool extends PdfToolWidget {
  const PdfStampImageTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfStampImageTool> createState() => _PdfStampImageToolState();
}

class _PdfStampImageToolState extends PdfToolState<PdfStampImageTool>
    with StampPlacement {
  PickedFile? _stampImage;
  double _aspect = 1.6;

  @override
  double get elementAspect => _aspect;
  @override
  String get toolId => 'pdf_stamp_image';
  @override
  String get runLabel => 'ختم الصورة وحفظ';
  @override
  IconData get runIcon => Icons.image_rounded;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {
    'width': 150.0,
    'corner': 'bottomRight',
    'rotation': 0.0,
  };

  Future<void> _pickStamp() async {
    try {
      final picked = await pickImage();
      if (picked == null || !mounted) return;
      final bytes = await File(picked.path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() {
        _stampImage = picked;
        _aspect = frame.image.width / frame.image.height;
      });
      frame.image.dispose();
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الصورة');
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
        OutlinedButton.icon(
          onPressed: _pickStamp,
          icon: const Icon(Icons.image_rounded),
          label: Text(
            _stampImage == null
                ? 'اختيار صورة الختم'
                : 'الصورة: ${_stampImage!.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 14),
        if (file != null && _stampImage != null)
          PlacementEditor(
            path: file.path,
            page: (pageNumberOf('page') - 1).clamp(0, 1 << 30),
            placement: placementOf(settings),
            elementAspect: _aspect,
            allowRotate: true,
            showCorners: true,
            onCorner: (c) => settings.set('corner', c),
            elementBuilder: (context, size) => Image.file(
              File(_stampImage!.path),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(Icons.broken_image_rounded),
            ),
            onChanged: (p) => applyPlacement(settings, p),
          )
        else if (_stampImage != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              File(_stampImage!.path),
              height: 130,
              fit: BoxFit.contain,
            ),
          )
        else
          hintText(
            context,
            'اختر صورة الختم الأول، وبعدين حطها على الصفحة بإصبعك.',
          ),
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
    final stamp = _stampImage;
    if (stamp == null) {
      snack('اختر صورة الختم الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'ختم الصورة على الصفحة',
      resultTitle: 'تم ختم الصورة',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ ختم الصورة…');
        final bytes = await rotateImageBytes(
          await File(stamp.path).readAsBytes(),
          settings.getDouble('rotation', 0),
        );
        return PdfService.instance.stampImage(
          files.first.path,
          imageBytes: bytes,
          pageNumber: pageNumberOf('page'),
          widthPt: settings.getDouble('width', 150),
          corner: settings.getString('corner', 'bottomRight'),
          password: password,
        );
      },
    );
  }
}
