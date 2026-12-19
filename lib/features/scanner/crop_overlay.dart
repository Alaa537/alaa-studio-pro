import 'package:material_ui/material_ui.dart';

/// Fractional crop rectangle (0..1 from top-left) shared by the
/// scanner page editor and the smart PDF page-crop tool.
typedef CropRect = ({double left, double top, double right, double bottom});

const CropRect kFullCrop = (left: 0, top: 0, right: 1, bottom: 1);

CropRect clampCrop(CropRect r, {double minSize = 0.08}) {
  var l = r.left.clamp(0.0, 1.0 - minSize);
  var t = r.top.clamp(0.0, 1.0 - minSize);
  var right = r.right.clamp(minSize, 1.0);
  var b = r.bottom.clamp(minSize, 1.0);
  if (right - l < minSize) right = (l + minSize).clamp(0.0, 1.0);
  if (b - t < minSize) b = (t + minSize).clamp(0.0, 1.0);
  if (right - l < minSize) l = right - minSize - 1e-9;
  if (b - t < minSize) t = b - minSize - 1e-9;
  return (left: l, top: t, right: right, bottom: b);
}

/// Draggable crop handles over an image/page preview: drag a corner
/// to resize, drag inside the rectangle to move it. The area outside
/// the crop is dimmed. Must be placed in a Stack sized exactly like
/// the preview (Positioned.fill).
class CropHandlesOverlay extends StatefulWidget {
  const CropHandlesOverlay({
    super.key,
    required this.rect,
    required this.onChanged,
    this.color = const Color(0xFF00B894),
  });

  final CropRect rect;
  final ValueChanged<CropRect> onChanged;
  final Color color;

  @override
  State<CropHandlesOverlay> createState() => _CropHandlesOverlayState();
}

enum _DragTarget { none, move, topLeft, topRight, bottomLeft, bottomRight }

class _CropHandlesOverlayState extends State<CropHandlesOverlay> {
  _DragTarget _target = _DragTarget.none;

  _DragTarget _hitTest(Offset pos, Size size) {
    final r = widget.rect;
    final corners = <(_DragTarget, Offset)>[
      (_DragTarget.topLeft, Offset(r.left * size.width, r.top * size.height)),
      (
        _DragTarget.topRight,
        Offset(r.right * size.width, r.top * size.height),
      ),
      (
        _DragTarget.bottomLeft,
        Offset(r.left * size.width, r.bottom * size.height),
      ),
      (
        _DragTarget.bottomRight,
        Offset(r.right * size.width, r.bottom * size.height),
      ),
    ];
    for (final (target, corner) in corners) {
      if ((pos - corner).distance < 36) return target;
    }
    final inside =
        pos.dx > r.left * size.width &&
        pos.dx < r.right * size.width &&
        pos.dy > r.top * size.height &&
        pos.dy < r.bottom * size.height;
    return inside ? _DragTarget.move : _DragTarget.none;
  }

  void _onPanUpdate(DragUpdateDetails details, Size size) {
    if (_target == _DragTarget.none) return;
    final dx = details.delta.dx / size.width;
    final dy = details.delta.dy / size.height;
    var r = widget.rect;
    switch (_target) {
      case _DragTarget.move:
        final w = r.right - r.left;
        final h = r.bottom - r.top;
        final l = (r.left + dx).clamp(0.0, 1.0 - w);
        final t = (r.top + dy).clamp(0.0, 1.0 - h);
        r = (left: l, top: t, right: l + w, bottom: t + h);
      case _DragTarget.topLeft:
        r = (
          left: r.left + dx,
          top: r.top + dy,
          right: r.right,
          bottom: r.bottom,
        );
      case _DragTarget.topRight:
        r = (
          left: r.left,
          top: r.top + dy,
          right: r.right + dx,
          bottom: r.bottom,
        );
      case _DragTarget.bottomLeft:
        r = (
          left: r.left + dx,
          top: r.top,
          right: r.right,
          bottom: r.bottom + dy,
        );
      case _DragTarget.bottomRight:
        r = (
          left: r.left,
          top: r.top,
          right: r.right + dx,
          bottom: r.bottom + dy,
        );
      case _DragTarget.none:
        break;
    }
    widget.onChanged(clampCrop(r));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => _target = _hitTest(d.localPosition, size),
          onPanUpdate: (d) => _onPanUpdate(d, size),
          onPanEnd: (_) => _target = _DragTarget.none,
          child: CustomPaint(
            size: size,
            painter: _CropPainter(rect: widget.rect, color: widget.color),
          ),
        );
      },
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter({required this.rect, required this.color});

  final CropRect rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final crop = Rect.fromLTRB(
      rect.left * size.width,
      rect.top * size.height,
      rect.right * size.width,
      rect.bottom * size.height,
    );
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.45);
    canvas
      ..drawRect(Rect.fromLTWH(0, 0, size.width, crop.top), dim)
      ..drawRect(
        Rect.fromLTWH(0, crop.bottom, size.width, size.height - crop.bottom),
        dim,
      )
      ..drawRect(Rect.fromLTWH(0, crop.top, crop.left, crop.height), dim)
      ..drawRect(
        Rect.fromLTWH(
          crop.right,
          crop.top,
          size.width - crop.right,
          crop.height,
        ),
        dim,
      )
      ..drawRect(
        crop,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    // Rule-of-thirds guides.
    final guide = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = crop.left + crop.width * i / 3;
      final y = crop.top + crop.height * i / 3;
      canvas
        ..drawLine(Offset(x, crop.top), Offset(x, crop.bottom), guide)
        ..drawLine(Offset(crop.left, y), Offset(crop.right, y), guide);
    }
    // Corner handles.
    final handle = Paint()..color = color;
    for (final corner in [
      crop.topLeft,
      crop.topRight,
      crop.bottomLeft,
      crop.bottomRight,
    ]) {
      canvas.drawCircle(corner, 11, handle);
      canvas.drawCircle(
        corner,
        11,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.rect != rect || old.color != color;
}
