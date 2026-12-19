/// راسم الأشكال/الأسهم/الإطارات متجهيًا — يُستخدم في المعاينة
/// (CustomPaint) وفي رسم PNG التصدير (Canvas) بنفس الكود تمامًا.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// يرسم الشكل [stickerId] داخل [rect] بلون [color].
void paintEditShape(Canvas canvas, String stickerId, Rect rect, Color color) {
  final fill = Paint()
    ..color = color
    ..style = PaintingStyle.fill;
  final stroke = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(2, rect.shortestSide * 0.045);
  final c = rect.center;
  final w = rect.width;
  final h = rect.height;

  Path polygon(int sides, double radius, [double rotation = -math.pi / 2]) {
    final path = Path();
    for (var i = 0; i < sides; i++) {
      final a = rotation + i * 2 * math.pi / sides;
      final p = Offset(c.dx + radius * math.cos(a), c.dy + radius * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  Path star(int points, double outer, double inner) {
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / points;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  Path arrow(double angle) {
    // سهم أفقي لليمين ثم تُدوَّر نقاطه حول المركز.
    final points = [
      Offset(rect.left, c.dy - h * 0.16),
      Offset(rect.left + w * 0.55, c.dy - h * 0.16),
      Offset(rect.left + w * 0.55, rect.top + h * 0.08),
      Offset(rect.right, c.dy),
      Offset(rect.left + w * 0.55, rect.bottom - h * 0.08),
      Offset(rect.left + w * 0.55, c.dy + h * 0.16),
      Offset(rect.left, c.dy + h * 0.16),
    ];
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final dx = points[i].dx - c.dx;
      final dy = points[i].dy - c.dy;
      final p = Offset(c.dx + dx * cosA - dy * sinA, c.dy + dx * sinA + dy * cosA);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  switch (stickerId) {
    case 'shape_circle':
      canvas.drawOval(rect, fill);
    case 'shape_ring':
      canvas.drawOval(
        rect.deflate(stroke.strokeWidth / 2),
        stroke..strokeWidth = rect.shortestSide * 0.14,
      );
    case 'shape_square':
      canvas.drawRect(rect, fill);
    case 'shape_rounded':
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(h * 0.28)),
        fill,
      );
    case 'shape_triangle':
      canvas.drawPath(polygon(3, rect.shortestSide / 2), fill);
    case 'shape_star':
      canvas.drawPath(
        star(5, rect.shortestSide / 2, rect.shortestSide * 0.22),
        fill,
      );
    case 'shape_burst':
      canvas.drawPath(
        star(12, rect.shortestSide / 2, rect.shortestSide * 0.34),
        fill,
      );
    case 'shape_hexagon':
      canvas.drawPath(polygon(6, rect.shortestSide / 2), fill);
    case 'shape_diamond':
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, rect.top)
          ..lineTo(rect.right, c.dy)
          ..lineTo(c.dx, rect.bottom)
          ..lineTo(rect.left, c.dy)
          ..close(),
        fill,
      );
    case 'shape_heart':
      final path = Path()
        ..moveTo(c.dx, rect.bottom - h * 0.08)
        ..cubicTo(
          rect.left - w * 0.05, c.dy,
          rect.left + w * 0.12, rect.top,
          c.dx, rect.top + h * 0.3,
        )
        ..cubicTo(
          rect.right - w * 0.12, rect.top,
          rect.right + w * 0.05, c.dy,
          c.dx, rect.bottom - h * 0.08,
        )
        ..close();
      canvas.drawPath(path, fill);
    case 'shape_line':
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: w, height: h * 0.14),
          Radius.circular(h * 0.07),
        ),
        fill,
      );
    case 'shape_banner':
      final path = Path()
        ..moveTo(rect.left, rect.top + h * 0.15)
        ..lineTo(rect.right - w * 0.08, rect.top + h * 0.15)
        ..lineTo(rect.right, c.dy)
        ..lineTo(rect.right - w * 0.08, rect.bottom - h * 0.15)
        ..lineTo(rect.left, rect.bottom - h * 0.15)
        ..lineTo(rect.left + w * 0.08, c.dy)
        ..close();
      canvas.drawPath(path, fill);
    case 'arrow_right':
      canvas.drawPath(arrow(0), fill);
    case 'arrow_left':
      canvas.drawPath(arrow(math.pi), fill);
    case 'arrow_up':
      canvas.drawPath(arrow(-math.pi / 2), fill);
    case 'arrow_down':
      canvas.drawPath(arrow(math.pi / 2), fill);
    case 'arrow_double':
      canvas.drawPath(arrow(0), fill);
      canvas.drawPath(arrow(math.pi), fill);
    case 'arrow_curve':
      final path = Path()
        ..moveTo(rect.left + w * 0.15, rect.bottom - h * 0.1)
        ..quadraticBezierTo(
          rect.left + w * 0.2, rect.top + h * 0.25,
          rect.right - w * 0.3, rect.top + h * 0.25,
        );
      canvas.drawPath(
        path,
        stroke
          ..strokeWidth = rect.shortestSide * 0.13
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        Path()
          ..moveTo(rect.right - w * 0.02, rect.top + h * 0.25)
          ..lineTo(rect.right - w * 0.34, rect.top + h * 0.02)
          ..lineTo(rect.right - w * 0.34, rect.top + h * 0.48)
          ..close(),
        fill,
      );
    case 'frame_simple':
      canvas.drawRect(rect.deflate(stroke.strokeWidth / 2), stroke);
    case 'frame_rounded':
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(stroke.strokeWidth / 2),
          Radius.circular(rect.shortestSide * 0.08),
        ),
        stroke,
      );
    case 'frame_double':
      canvas.drawRect(rect.deflate(stroke.strokeWidth / 2), stroke);
      canvas.drawRect(
        rect.deflate(rect.shortestSide * 0.045),
        stroke..strokeWidth = stroke.strokeWidth * 0.55,
      );
    case 'frame_corners':
      final len = rect.shortestSide * 0.22;
      final corner = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = rect.shortestSide * 0.05
        ..strokeCap = StrokeCap.round;
      for (final (x, y, dx, dy) in [
        (rect.left, rect.top, 1.0, 1.0),
        (rect.right, rect.top, -1.0, 1.0),
        (rect.left, rect.bottom, 1.0, -1.0),
        (rect.right, rect.bottom, -1.0, -1.0),
      ]) {
        canvas.drawLine(Offset(x, y + dy * len), Offset(x, y), corner);
        canvas.drawLine(Offset(x, y), Offset(x + dx * len, y), corner);
      }
    case 'frame_dashed':
      final dashW = w / 18;
      final dashH = h / 18;
      for (var x = rect.left; x < rect.right; x += dashW * 2) {
        canvas.drawLine(Offset(x, rect.top), Offset(x + dashW, rect.top), stroke);
        canvas.drawLine(
          Offset(x, rect.bottom),
          Offset(x + dashW, rect.bottom),
          stroke,
        );
      }
      for (var y = rect.top; y < rect.bottom; y += dashH * 2) {
        canvas.drawLine(Offset(rect.left, y), Offset(rect.left, y + dashH), stroke);
        canvas.drawLine(
          Offset(rect.right, y),
          Offset(rect.right, y + dashH),
          stroke,
        );
      }
    default:
      canvas.drawOval(rect, fill);
  }
}

/// ودجت شكل للمعاينة.
class EditShapeView extends StatelessWidget {
  const EditShapeView({super.key, required this.stickerId, required this.color});
  final String stickerId;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _ShapePainter(stickerId, color),
    size: Size.infinite,
  );
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.stickerId, this.color);
  final String stickerId;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintEditShape(canvas, stickerId, Offset.zero & size, color);

  @override
  bool shouldRepaint(_ShapePainter old) =>
      old.stickerId != stickerId || old.color != color;
}
