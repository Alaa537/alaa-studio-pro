import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../image_ops.dart';

/// dart:ui compositing for the tools image_ops cannot express: free
/// text, meme captions, freehand drawing and color-swatch cards. This is
/// the same approach the v3 screen used (draw at natural resolution),
/// extracted so tool files stay small. Positions are normalized centers
/// (0..1 of the image), matching the drag overlays in the previews.

/// One freehand stroke; points normalized to 0..1 of the image rect and
/// [widthFrac] is the stroke width as a fraction of the image width, so
/// it composites correctly at natural resolution.
class DrawStroke {
  DrawStroke(this.color, this.widthFrac);

  final Color color;
  final double widthFrac;
  final List<Offset> points = [];

  DrawStroke copy() => DrawStroke(color, widthFrac)..points.addAll(points);
}

/// Paints [strokes] into a rect of [size] (preview overlay or export).
void paintStrokes(Canvas canvas, List<DrawStroke> strokes, Size size) {
  for (final s in strokes) {
    if (s.points.isEmpty) continue;
    Offset at(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    final width = s.widthFrac * size.width;
    if (s.points.length == 1) {
      canvas.drawCircle(
        at(s.points.first),
        width / 2,
        Paint()..color = s.color,
      );
      continue;
    }
    final path = Path()..moveTo(at(s.points.first).dx, at(s.points.first).dy);
    for (final p in s.points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = s.color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }
}

/// CustomPainter wrapper for the draw tool's preview overlay.
class StrokesPainter extends CustomPainter {
  const StrokesPainter(this.strokes);

  final List<DrawStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) => paintStrokes(canvas, strokes, size);

  @override
  bool shouldRepaint(StrokesPainter old) => true;
}

Future<ui.Image> _decodeUi(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Draws [draw] over the decoded image at natural resolution; PNG out.
Future<Uint8List> compositeOnImage(
  Uint8List bytes,
  void Function(Canvas canvas, Size size) draw,
) async {
  final image = await _decodeUi(bytes);
  final size = Size(image.width.toDouble(), image.height.toDouble());
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(image, Offset.zero, Paint());
  draw(canvas, size);
  final picture = recorder.endRecording();
  final out = await picture.toImage(image.width, image.height);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  out.dispose();
  if (data == null) {
    throw const FormatException('تعذّر إنشاء الصورة. جرّب صورة تانية.');
  }
  return data.buffer.asUint8List();
}

/// Re-encodes a composited PNG to the chosen export format (the old
/// studio export step), in an isolate via the untouched op wrapper.
Future<Uint8List> maybeConvert(
  Uint8List pngBytes, {
  required String format,
  required int quality,
}) async {
  if (format == 'png') return pngBytes;
  return compute(opConvertFormat, {
    'bytes': pngBytes,
    'targetFormat': format,
    'quality': quality,
  });
}

TextPainter _textPainter(
  String text, {
  required double fontSize,
  required Color color,
  required double maxWidth,
  double strokeWidth = 0,
}) {
  return TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        color: strokeWidth > 0 ? null : color,
        foreground: strokeWidth > 0
            ? (Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeWidth
                ..color = color)
            : null,
        shadows: strokeWidth > 0
            ? null
            : const [
                Shadow(
                  color: Colors.black54,
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
      ),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
  )..layout(maxWidth: maxWidth);
}

/// Paints styled text centered at normalized [center]; [sizePct] is the
/// font size as a percentage of the image width (v3 semantics).
void paintCenteredText(
  Canvas canvas,
  Size size, {
  required String text,
  required Offset center,
  required double sizePct,
  required Color color,
}) {
  if (text.trim().isEmpty) return;
  final painter = _textPainter(
    text,
    fontSize: size.width * sizePct / 100,
    color: color,
    maxWidth: size.width * 0.92,
  );
  painter.paint(
    canvas,
    Offset(
      center.dx * size.width - painter.width / 2,
      center.dy * size.height - painter.height / 2,
    ),
  );
}

/// Paints one meme caption (white fill, black outline) at [center].
void paintMemeText(
  Canvas canvas,
  Size size, {
  required String text,
  required Offset center,
  required double sizePct,
}) {
  if (text.trim().isEmpty) return;
  final fontSize = size.width * sizePct / 100;
  final stroke = _textPainter(
    text,
    fontSize: fontSize,
    color: Colors.black,
    maxWidth: size.width * 0.94,
    strokeWidth: fontSize * 0.16,
  );
  final fill = _textPainter(
    text,
    fontSize: fontSize,
    color: Colors.white,
    maxWidth: size.width * 0.94,
  );
  final offset = Offset(
    center.dx * size.width - fill.width / 2,
    center.dy * size.height - fill.height / 2,
  );
  stroke.paint(canvas, offset);
  fill.paint(canvas, offset);
}

/// Renders a shareable color card (palette / picked color) as PNG:
/// title, then one row per color with swatch, hex and a subtitle.
Future<Uint8List> renderSwatchCard({
  required String title,
  required List<({Color color, String hex, String sub})> colors,
}) async {
  const width = 1080.0;
  const rowH = 150.0;
  const headerH = 170.0;
  final height = headerH + rowH * colors.length + 60;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width, height),
    Paint()..color = const Color(0xFF0B0E1A),
  );
  final titlePainter = _textPainter(
    title,
    fontSize: 54,
    color: Colors.white,
    maxWidth: width - 120,
  );
  titlePainter.paint(canvas, Offset((width - titlePainter.width) / 2, 52));
  for (var i = 0; i < colors.length; i++) {
    final c = colors[i];
    final top = headerH + i * rowH;
    final swatch = RRect.fromRectAndRadius(
      Rect.fromLTWH(width - 230, top + 18, 150, rowH - 36),
      const Radius.circular(28),
    );
    canvas.drawRRect(swatch, Paint()..color = c.color);
    canvas.drawRRect(
      swatch,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    final hex = TextPainter(
      text: TextSpan(
        text: c.hex,
        style: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 46,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width - 340);
    hex.paint(canvas, Offset(width - 280 - hex.width, top + 30));
    final sub = _textPainter(
      c.sub,
      fontSize: 34,
      color: const Color(0xFF9AA6CC),
      maxWidth: width - 340,
    );
    sub.paint(canvas, Offset(width - 280 - sub.width, top + 92));
  }
  final picture = recorder.endRecording();
  final out = await picture.toImage(width.round(), height.round());
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  if (data == null) {
    throw const FormatException('تعذّر إنشاء بطاقة الألوان.');
  }
  return data.buffer.asUint8List();
}
