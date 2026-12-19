/// ودجت المعاينة التقريبية: الفيديو مع ColorFiltered للون، Transform
/// للقلب/التدوير، ClipRect للاقتصاص، وعناصر فوق الصورة في توقيتها،
/// ووسم «معاينة تقريبية» عند وجود ما لا يُحاكى بدقة (عكس/موسيقى/ضبابية).
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/tokens.dart';
import 'edit_overlay_renderer.dart';
import 'edit_preview_engine.dart';
import 'edit_project_doc.dart';
import 'edit_sticker_painter.dart';
import 'edit_stickers.dart';

/// مصفوفة لون 4×5 تقريبية من إعدادات المشروع لمعاينة ColorFiltered.
List<double> editColorMatrix(EditColor color) {
  var saturation = color.saturation;
  var contrast = color.contrast;
  var brightness = color.brightness;
  var warmR = 1 + 0.12 * color.warmth;
  var warmB = 1 - 0.12 * color.warmth;
  final s = color.presetStrength;
  List<double>? sepiaMix;
  var invert = 0.0;
  switch (color.preset) {
    case EditFilterPreset.none:
      break;
    case EditFilterPreset.bw:
      saturation *= 1 - s;
      contrast *= 1 + 0.08 * s;
    case EditFilterPreset.sepia:
      sepiaMix = [
        1 + (0.393 - 1) * s, 0.769 * s, 0.189 * s,
        0.349 * s, 1 + (0.686 - 1) * s, 0.168 * s,
        0.272 * s, 0.534 * s, 1 + (0.131 - 1) * s,
      ];
    case EditFilterPreset.negative:
      invert = s;
    case EditFilterPreset.vivid:
      saturation *= 1 + 0.55 * s;
      contrast *= 1 + 0.12 * s;
      brightness += 0.02 * s;
    case EditFilterPreset.warm:
      warmR *= 1 + 0.1 * s;
      warmB *= 1 - 0.1 * s;
      saturation *= 1 + 0.15 * s;
    case EditFilterPreset.cool:
      warmR *= 1 - 0.08 * s;
      warmB *= 1 + 0.12 * s;
    case EditFilterPreset.drama:
      contrast *= 1 + 0.35 * s;
      saturation *= 1 - 0.25 * s;
      brightness -= 0.03 * s;
  }
  if (color.autoEnhance) {
    contrast *= 1.08;
    saturation *= 1.18;
    brightness += 0.02;
  }
  // تشبع ثم تباين/سطوع/دفء ثم سيبيا/نيجاتيف — ترتيب تقريبي مقصود.
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  final inv = 1 - saturation;
  var m = <double>[
    (inv * lr + saturation) * contrast * warmR,
    inv * lg * contrast,
    inv * lb * contrast,
    0,
    brightness * 255 + (1 - contrast) * 127.5,
    inv * lr * contrast,
    (inv * lg + saturation) * contrast,
    inv * lb * contrast,
    0,
    brightness * 255 + (1 - contrast) * 127.5,
    inv * lr * contrast * warmB,
    inv * lg * contrast * warmB,
    (inv * lb + saturation) * contrast * warmB,
    0,
    brightness * 255 + (1 - contrast) * 127.5,
    0, 0, 0, 1, 0,
  ];
  final sepia = sepiaMix;
  if (sepia != null) {
    final base = m;
    double mix(int row, int col) =>
        sepia[row * 3] * base[col] +
        sepia[row * 3 + 1] * base[5 + col] +
        sepia[row * 3 + 2] * base[10 + col];
    m = [
      for (var row = 0; row < 3; row++) ...[
        mix(row, 0), mix(row, 1), mix(row, 2), 0,
        sepia[row * 3] * base[4] +
            sepia[row * 3 + 1] * base[9] +
            sepia[row * 3 + 2] * base[14],
      ],
      0, 0, 0, 1, 0,
    ];
  }
  if (invert > 0) {
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        m[row * 5 + col] *= 1 - 2 * invert;
      }
      m[row * 5 + 4] = m[row * 5 + 4] * (1 - invert) + 255 * invert;
    }
  }
  return m;
}

class EditPreview extends StatelessWidget {
  const EditPreview({
    super.key,
    required this.project,
    required this.engine,
    this.selectedElementId,
    this.onElementMoved,
    this.onElementTap,
  });

  final EditProject project;
  final EditPreviewEngine engine;
  final String? selectedElementId;
  final void Function(EditElement element, double x, double y)? onElementMoved;
  final ValueChanged<EditElement>? onElementTap;

  bool get _approx =>
      project.clips.any((c) => c.reversed) ||
      project.music != null ||
      project.audio.normalize ||
      project.audio.removeSilence ||
      project.burnCaptions ||
      (project.transform.aspect != EditAspect.original &&
          project.transform.aspectMode == EditAspectMode.blurPad);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedBuilder(
      animation: engine,
      builder: (context, _) {
        final controller = engine.controller;
        final t = project.transform;
        final aspect = t.aspect == EditAspect.original
            ? (controller?.value.aspectRatio ?? 16 / 9)
            : t.aspect.ratioW / t.aspect.ratioH;
        return AspectRatio(
          aspectRatio: aspect.clamp(0.4, 2.4).toDouble(),
          child: ClipRRect(
            borderRadius: AppRadius.cardAll,
            child: ColoredBox(
              color: Colors.black,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (engine.failed)
                        Center(
                          child: Text(
                            'تعذّرت معاينة الفيديو',
                            style: TextStyle(color: palette.muted),
                          ),
                        )
                      else if (controller == null || !engine.ready)
                        const Center(child: CircularProgressIndicator())
                      else
                        _videoLayer(controller, size),
                      for (final element in project.elements)
                        if (element.isVisibleAt(engine.outputSec))
                          _elementLayer(element, size),
                      if (_approx)
                        PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: AppRadius.pillAll,
                            ),
                            child: const Text(
                              'معاينة تقريبية',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _videoLayer(VideoPlayerController controller, Size size) {
    final t = project.transform;
    final blurPad = t.aspect != EditAspect.original &&
        t.aspectMode == EditAspectMode.blurPad;
    Widget video = VideoPlayer(controller);
    // اقتصاص تقريبي: تكبير وإزاحة داخل ClipRect.
    final cropW = 1 - t.cropLeft - t.cropRight;
    final cropH = 1 - t.cropTop - t.cropBottom;
    if (cropW < 1 || cropH < 1) {
      video = ClipRect(
        child: Transform.translate(
          offset: Offset(
            -size.width * t.cropLeft / cropW,
            -size.height * t.cropTop / cropH,
          ),
          child: Transform.scale(
            scaleX: 1 / cropW,
            scaleY: 1 / cropH,
            alignment: Alignment.topLeft,
            child: video,
          ),
        ),
      );
    }
    video = Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(
        t.flipH ? -1 : 1,
        t.flipV ? -1 : 1,
        1,
      ),
      child: video,
    );
    if (t.rotationDeg % 360 != 0) {
      video = RotatedBox(
        quarterTurns: (t.rotationDeg ~/ 90) % 4,
        child: video,
      );
    }
    if (!project.color.isIdentity) {
      video = ColorFiltered(
        colorFilter: ColorFilter.matrix(editColorMatrix(project.color)),
        child: video,
      );
    }
    return FittedBox(
      fit: blurPad ? BoxFit.contain : BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: controller.value.size.width,
        height: controller.value.size.height,
        child: video,
      ),
    );
  }

  Widget _elementLayer(EditElement element, Size size) {
    final width = size.width * element.scale;
    final now = engine.outputSec;
    var opacity = element.opacity;
    var dy = 0.0;
    var scaleFactor = 1.0;
    final a = element.animSec;
    if (a > 0) {
      final inP = ((now - element.startSec) / a).clamp(0.0, 1.0);
      final outP = ((element.endSec - now) / a).clamp(0.0, 1.0);
      if (element.animIn == EditElementAnim.fade) opacity *= inP;
      if (element.animOut == EditElementAnim.fade) opacity *= outP;
      if (element.animIn == EditElementAnim.slideUp) {
        dy += (1 - inP) * size.height * 0.08;
      }
      if (element.animOut == EditElementAnim.slideUp) {
        dy -= (1 - outP) * size.height * 0.08;
      }
      if (element.animIn == EditElementAnim.zoom) {
        scaleFactor = 0.5 + 0.5 * inP;
      }
      if (element.animIn == EditElementAnim.pop) {
        scaleFactor = 0.6 + 0.55 * inP - 0.15 * inP * inP;
      }
    }
    final isFrame = isFrameSticker(element.stickerId);
    final child = switch (element.kind) {
      EditElementKind.text => Container(
        width: width,
        padding: EdgeInsets.all(width * 0.06),
        decoration: element.backgroundArgb == null
            ? null
            : BoxDecoration(
                color: Color(element.backgroundArgb!),
                borderRadius: BorderRadius.circular(width * 0.04),
              ),
        child: Text(
          element.text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: width * kEditTextFontRatio,
            fontWeight:
                element.bold ? FontWeight.w800 : FontWeight.w500,
            color: Color(element.colorArgb),
            height: 1.25,
            shadows: const [Shadow(color: Color(0x99000000), blurRadius: 6)],
          ),
        ),
      ),
      EditElementKind.sticker => SizedBox(
        width: width,
        height: width,
        child: Center(
          child: Text(
            element.text.isNotEmpty
                ? element.text
                : (stickerById(element.stickerId)?.glyph ?? ''),
            style: TextStyle(fontSize: width * 0.78),
          ),
        ),
      ),
      EditElementKind.shape => SizedBox(
        width: isFrame ? size.width : width,
        height: isFrame
            ? size.height
            : (element.stickerId == 'shape_line' ||
                      element.stickerId == 'shape_banner'
                  ? width * 0.42
                  : width),
        child: EditShapeView(
          stickerId: element.stickerId,
          color: Color(element.colorArgb),
        ),
      ),
      EditElementKind.logo => SizedBox(
        width: width,
        child: element.imagePath == null
            ? const SizedBox.shrink()
            : Image.file(File(element.imagePath!), fit: BoxFit.contain),
      ),
    };
    final selected = element.id == selectedElementId;
    final estHeight = isFrame
        ? size.height
        : switch (element.kind) {
            EditElementKind.text => width * 0.35,
            EditElementKind.logo => width * 0.6,
            _ => element.stickerId == 'shape_line' ||
                    element.stickerId == 'shape_banner'
                ? width * 0.42
                : width,
          };
    return Positioned(
      left: size.width * element.x - (isFrame ? size.width : width) / 2,
      top: size.height * element.y + dy - estHeight / 2,
      child: GestureDetector(
        onTap: () => onElementTap?.call(element),
        onPanUpdate: onElementMoved == null || isFrame
            ? null
            : (details) {
                onElementMoved!(
                  element,
                  (element.x + details.delta.dx / size.width)
                      .clamp(0.0, 1.0),
                  (element.y + details.delta.dy / size.height)
                      .clamp(0.0, 1.0),
                );
              },
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.rotate(
            angle: element.rotationDeg * math.pi / 180,
            child: Transform.scale(
              scale: scaleFactor,
              child: DecoratedBox(
                decoration: selected
                    ? BoxDecoration(
                        border: Border.all(
                          color: Colors.white,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      )
                    : const BoxDecoration(),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
