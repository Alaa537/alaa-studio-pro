import 'package:material_ui/material_ui.dart';

import 'annotation_engine.dart';
import 'annotation_models.dart';

/// Drawing layer placed exactly over a rendered page image. Paints the
/// page's annotations (plus the in-progress one) and, when a tool other
/// than hand is active, captures pan/tap gestures in normalized page
/// coordinates. With the hand tool it is fully transparent to touches so
/// scrolling/zooming/tap-to-hide-chrome keep working underneath.
class AnnotationOverlay extends StatefulWidget {
  const AnnotationOverlay({
    super.key,
    required this.page,
    required this.engine,
    required this.onTextTap,
  });

  final int page;
  final AnnotationEngine engine;

  /// Called with the normalized anchor when the text tool taps the page.
  final void Function(int page, NormPoint anchor) onTextTap;

  @override
  State<AnnotationOverlay> createState() => _AnnotationOverlayState();
}

class _AnnotationOverlayState extends State<AnnotationOverlay> {
  Annotation? _draft;

  AnnotationEngine get _engine => widget.engine;

  NormPoint _norm(Offset local, Size size) => NormPoint(
    (local.dx / size.width).clamp(0.0, 1.0),
    (local.dy / size.height).clamp(0.0, 1.0),
  );

  void _panStart(DragStartDetails d, Size size) {
    final tool = _engine.tool;
    final p = _norm(d.localPosition, size);
    if (tool == AnnotationTool.eraser) {
      _engine.eraseAt(widget.page, p);
      return;
    }
    final kind = tool.kind;
    if (kind == null || kind == AnnotationKind.text) return;
    setState(() {
      _draft = Annotation(
        id: _engine.nextId(),
        kind: kind,
        page: widget.page,
        points: tool.isShape ? [p, p] : [p],
        colorArgb: _engine.colorArgb,
        width: _engine.widthNorm,
        opacity: kind == AnnotationKind.highlighter ? 0.35 : 1.0,
      );
    });
  }

  void _panUpdate(DragUpdateDetails d, Size size) {
    final p = _norm(d.localPosition, size);
    if (_engine.tool == AnnotationTool.eraser) {
      _engine.eraseAt(widget.page, p);
      return;
    }
    final draft = _draft;
    if (draft == null) return;
    setState(() {
      if (_engine.tool.isShape) {
        _draft = draft.copyWith(points: [draft.points.first, p]);
      } else if (draft.points.last.distanceTo(p) > 0.0015) {
        // Thin the polyline: keeps drafts small and painting fast.
        _draft = draft.copyWith(points: [...draft.points, p]);
      }
    });
  }

  void _panEnd() {
    final draft = _draft;
    if (draft != null) {
      final degenerate =
          _engine.tool.isShape &&
          draft.points[0].distanceTo(draft.points[1]) < 0.004;
      if (!degenerate) _engine.add(draft);
    }
    setState(() => _draft = null);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _engine,
      builder: (context, _) {
        final active = _engine.isAnnotating;
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final paint = CustomPaint(
              size: size,
              painter: _AnnotationPainter(
                annotations: _engine.document.onPage(widget.page),
                draft: _draft,
              ),
            );
            if (!active) return IgnorePointer(child: paint);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (d) => _panStart(d, size),
              onPanUpdate: (d) => _panUpdate(d, size),
              onPanEnd: (_) => _panEnd(),
              onPanCancel: () => setState(() => _draft = null),
              onTapUp: (d) {
                if (_engine.tool == AnnotationTool.text) {
                  widget.onTextTap(
                    widget.page,
                    _norm(d.localPosition, size),
                  );
                } else if (_engine.tool == AnnotationTool.eraser) {
                  _engine.eraseAt(widget.page, _norm(d.localPosition, size));
                }
              },
              child: paint,
            );
          },
        );
      },
    );
  }
}

class _AnnotationPainter extends CustomPainter {
  _AnnotationPainter({required this.annotations, required this.draft});

  final List<Annotation> annotations;
  final Annotation? draft;

  @override
  void paint(Canvas canvas, Size size) {
    for (final a in annotations) {
      _paintOne(canvas, size, a);
    }
    final d = draft;
    if (d != null) _paintOne(canvas, size, d);
  }

  Offset _o(NormPoint p, Size size) =>
      Offset(p.x * size.width, p.y * size.height);

  Paint _strokePaint(Annotation a, Size size) => Paint()
    ..color = Color(a.colorArgb).withValues(alpha: a.opacity)
    ..strokeWidth = (a.width * size.width).clamp(1.0, 60.0)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  void _paintOne(Canvas canvas, Size size, Annotation a) {
    final paint = _strokePaint(a, size);
    switch (a.kind) {
      case AnnotationKind.stroke:
      case AnnotationKind.highlighter:
        if (a.points.isEmpty) return;
        if (a.points.length == 1) {
          canvas.drawCircle(
            _o(a.points.first, size),
            paint.strokeWidth / 2,
            Paint()..color = paint.color,
          );
          return;
        }
        final path = Path()..moveTo(_o(a.points.first, size).dx, _o(a.points.first, size).dy);
        // Quadratic smoothing through midpoints for a natural ink feel.
        for (var i = 1; i < a.points.length - 1; i++) {
          final mid = _o(
            NormPoint(
              (a.points[i].x + a.points[i + 1].x) / 2,
              (a.points[i].y + a.points[i + 1].y) / 2,
            ),
            size,
          );
          final ctrl = _o(a.points[i], size);
          path.quadraticBezierTo(ctrl.dx, ctrl.dy, mid.dx, mid.dy);
        }
        final last = _o(a.points.last, size);
        path.lineTo(last.dx, last.dy);
        canvas.drawPath(path, paint);
      case AnnotationKind.line:
      case AnnotationKind.arrow:
        if (a.points.length < 2) return;
        canvas.drawLine(_o(a.points[0], size), _o(a.points[1], size), paint);
        if (a.kind == AnnotationKind.arrow) {
          final (w1, w2) = arrowHeadPoints(
            a.points[0],
            a.points[1],
            (a.width * 4).clamp(0.02, 0.08),
          );
          canvas.drawLine(_o(a.points[1], size), _o(w1, size), paint);
          canvas.drawLine(_o(a.points[1], size), _o(w2, size), paint);
        }
      case AnnotationKind.rect:
      case AnnotationKind.circle:
        if (a.points.length < 2) return;
        final rect = Rect.fromPoints(
          _o(a.points[0], size),
          _o(a.points[1], size),
        );
        if (a.kind == AnnotationKind.rect) {
          canvas.drawRect(rect, paint);
        } else {
          canvas.drawOval(rect, paint);
        }
      case AnnotationKind.text:
        if (a.points.isEmpty || a.text.isEmpty) return;
        final tp = TextPainter(
          text: TextSpan(
            text: a.text,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w700,
              fontSize: (a.fontSize * size.width).clamp(8.0, 120.0),
              color: Color(a.colorArgb).withValues(alpha: a.opacity),
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: size.width * 0.9);
        tp.paint(canvas, _o(a.points.first, size));
    }
  }

  @override
  bool shouldRepaint(_AnnotationPainter old) =>
      old.annotations != annotations || old.draft != draft;
}
