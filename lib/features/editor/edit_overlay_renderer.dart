/// رسم العناصر (نص/ملصق/شكل) إلى PNG شفاف للتصدير.
///
/// هذا هو سبب سلامة العربي في الناتج: النص يُرسم هنا بـ Canvas/TextPainter
/// (تشكيل واتجاه صحيحان بخط Tajawal) ثم يُركَّب في FFmpeg بـ overlay،
/// ولا نستخدم drawtext إطلاقًا.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'edit_project_doc.dart';
import 'edit_sticker_painter.dart';
import 'edit_stickers.dart';

/// نسبة حجم خط النص إلى عرض العنصر — نفسها في المعاينة والتصدير.
const double kEditTextFontRatio = 0.14;

class EditOverlayRenderer {
  EditOverlayRenderer._();

  /// يرسم [element] بعرض [widthPx] إلى [outPath]. اللوجو لا يُرسم هنا
  /// (يُستخدم ملفه الأصلي) فيرجع null. [frameAspect] = عرض/ارتفاع
  /// الإخراج لرسم الإطارات بنفس نسبة الإطار.
  static Future<File?> render(
    EditElement element, {
    required int widthPx,
    required String outPath,
    double frameAspect = 16 / 9,
  }) async {
    if (element.kind == EditElementKind.logo) return null;
    final width = widthPx.clamp(16, 3840).toDouble();
    late final double height;
    late final void Function(Canvas canvas) draw;

    switch (element.kind) {
      case EditElementKind.text:
        final pad = width * 0.06;
        final painter = TextPainter(
          text: TextSpan(
            text: element.text,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: width * kEditTextFontRatio,
              fontWeight: element.bold ? FontWeight.w800 : FontWeight.w500,
              color: Color(element.colorArgb),
              height: 1.25,
              shadows: const [
                Shadow(color: Color(0x99000000), blurRadius: 6),
              ],
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: _directionOf(element.text),
        )..layout(maxWidth: width - pad * 2);
        height = painter.height + pad * 2;
        draw = (canvas) {
          if (element.backgroundArgb != null) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(0, 0, width, height),
                Radius.circular(width * 0.04),
              ),
              Paint()..color = Color(element.backgroundArgb!),
            );
          }
          painter.paint(
            canvas,
            Offset((width - painter.width) / 2, pad),
          );
        };
      case EditElementKind.sticker:
        final glyph = element.text.isNotEmpty
            ? element.text
            : (stickerById(element.stickerId)?.glyph ?? '');
        height = width;
        final painter = TextPainter(
          text: TextSpan(
            text: glyph,
            style: TextStyle(fontSize: width * 0.78),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        draw = (canvas) => painter.paint(
          canvas,
          Offset((width - painter.width) / 2, (height - painter.height) / 2),
        );
      case EditElementKind.shape:
        final isFrame = isFrameSticker(element.stickerId);
        final flat = element.stickerId == 'shape_line' ||
            element.stickerId == 'shape_banner';
        height = isFrame
            ? width / frameAspect
            : (flat ? width * 0.42 : width);
        draw = (canvas) => paintEditShape(
          canvas,
          element.stickerId,
          Rect.fromLTWH(0, 0, width, height),
          Color(element.colorArgb),
        );
      case EditElementKind.logo:
        return null;
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.round(), height.round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    if (bytes == null) {
      throw StateError('تعذّر رسم عنصر ${element.id}');
    }
    final file = File(outPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    return file;
  }

  static TextDirection _directionOf(String text) {
    // أول حرف قوي يحدد الاتجاه (عربي = RTL).
    for (final unit in text.codeUnits) {
      if (unit >= 0x0590 && unit <= 0x08FF) return TextDirection.rtl;
      if ((unit >= 0x41 && unit <= 0x5A) ||
          (unit >= 0x61 && unit <= 0x7A)) {
        return TextDirection.ltr;
      }
    }
    return TextDirection.rtl;
  }
}
