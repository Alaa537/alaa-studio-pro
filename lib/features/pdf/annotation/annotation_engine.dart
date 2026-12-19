import 'dart:async';
import 'dart:io';
import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../core/app_state.dart';
import '../pdf_service.dart';
import 'annotation_models.dart';

/// Tools of the annotation capsule. [hand] = navigate (overlay ignores
/// touches), [eraser] removes whole strokes/shapes it touches.
enum AnnotationTool {
  hand,
  pen,
  highlighter,
  eraser,
  text,
  rect,
  circle,
  line,
  arrow,
}

extension AnnotationToolKind on AnnotationTool {
  /// The stored kind this tool creates, or null for hand/eraser.
  AnnotationKind? get kind => switch (this) {
    AnnotationTool.pen => AnnotationKind.stroke,
    AnnotationTool.highlighter => AnnotationKind.highlighter,
    AnnotationTool.text => AnnotationKind.text,
    AnnotationTool.rect => AnnotationKind.rect,
    AnnotationTool.circle => AnnotationKind.circle,
    AnnotationTool.line => AnnotationKind.line,
    AnnotationTool.arrow => AnnotationKind.arrow,
    AnnotationTool.hand || AnnotationTool.eraser => null,
  };

  bool get isShape =>
      this == AnnotationTool.rect ||
      this == AnnotationTool.circle ||
      this == AnnotationTool.line ||
      this == AnnotationTool.arrow;
}

/// Preset ink colors (ARGB) shown in the toolbar; a custom HSV color can
/// replace the current one.
const List<int> kAnnotationPresetColors = [
  0xFFE53935, // red
  0xFFFB8C00, // orange
  0xFFFDD835, // yellow (highlighter classic)
  0xFF43A047, // green
  0xFF1E88E5, // blue
  0xFF8E24AA, // purple
  0xFF000000, // black
  0xFFFFFFFF, // white
];

/// Stroke widths relative to page width: fine / normal / bold / marker.
const List<double> kAnnotationWidths = [0.003, 0.006, 0.011, 0.02];

class _Op {
  const _Op(this.annotation, this.index, {required this.wasAdd});
  final Annotation annotation;
  final int index;
  final bool wasAdd;
}

/// Holds the annotation document of the open file: current tool/color/width,
/// undo/redo, and debounced draft autosave through an injected saver
/// (shared_preferences in the reader, a fake in tests).
class AnnotationEngine extends ChangeNotifier {
  AnnotationEngine({this._draftSaver});

  final Future<void> Function(String json)? _draftSaver;
  Timer? _draftTimer;
  int _seq = 0;

  AnnotationDocument document = AnnotationDocument();
  AnnotationTool tool = AnnotationTool.hand;
  int colorArgb = kAnnotationPresetColors.first;
  double widthNorm = kAnnotationWidths[1];

  final List<List<_Op>> _undoStack = [];
  final List<List<_Op>> _redoStack = [];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  bool get isAnnotating => tool != AnnotationTool.hand;

  String nextId() => 'a${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  /// Replaces the document (draft restore). Clears undo history.
  void loadDocument(AnnotationDocument doc) {
    document = doc;
    _undoStack.clear();
    _redoStack.clear();
    notifyListeners();
  }

  void setTool(AnnotationTool t) {
    if (tool == t) return;
    tool = t;
    // Sensible defaults when switching ink tools.
    if (t == AnnotationTool.highlighter && widthNorm < 0.015) {
      widthNorm = 0.028;
    }
    if (t == AnnotationTool.pen && widthNorm > 0.02) {
      widthNorm = kAnnotationWidths[1];
    }
    notifyListeners();
  }

  void setColor(int argb) {
    colorArgb = argb;
    notifyListeners();
  }

  void setWidth(double w) {
    widthNorm = w;
    notifyListeners();
  }

  void add(Annotation a) {
    document.add(a);
    _push([_Op(a, document.onPage(a.page).length - 1, wasAdd: true)]);
  }

  /// Eraser: removes the topmost annotation touched at [point] on [page].
  /// Returns true when something was erased.
  bool eraseAt(int page, NormPoint point, {double tolerance = 0.012}) {
    final list = document.onPage(page);
    for (var i = list.length - 1; i >= 0; i--) {
      if (annotationHitTest(list[i], point, tolerance)) {
        final removed = list[i];
        document.remove(removed);
        _push([_Op(removed, i, wasAdd: false)]);
        return true;
      }
    }
    return false;
  }

  void clearPage(int page) {
    final list = List<Annotation>.of(document.onPage(page));
    if (list.isEmpty) return;
    final ops = <_Op>[];
    for (var i = list.length - 1; i >= 0; i--) {
      document.remove(list[i]);
      ops.add(_Op(list[i], i, wasAdd: false));
    }
    _push(ops);
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    final ops = _undoStack.removeLast();
    for (final op in ops) {
      if (op.wasAdd) {
        document.remove(op.annotation);
      } else {
        document.insertAt(op.annotation, op.index);
      }
    }
    _redoStack.add(ops);
    _afterChange();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    final ops = _redoStack.removeLast();
    for (final op in ops.reversed) {
      if (op.wasAdd) {
        document.insertAt(op.annotation, op.index);
      } else {
        document.remove(op.annotation);
      }
    }
    _undoStack.add(ops);
    _afterChange();
  }

  void _push(List<_Op> ops) {
    _undoStack.add(ops);
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
    _afterChange();
  }

  void _afterChange() {
    notifyListeners();
    _scheduleDraftSave();
  }

  void _scheduleDraftSave() {
    final saver = _draftSaver;
    if (saver == null) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(saver(document.encode()));
    });
  }

  /// Flushes a pending draft save immediately (reader dispose / save copy).
  Future<void> flushDraft() async {
    if (_draftTimer?.isActive ?? false) {
      _draftTimer?.cancel();
      await _draftSaver?.call(document.encode());
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    super.dispose();
  }
}

/// Flattens annotations into a NEW pdf copy by drawing vector graphics with
/// Syncfusion PdfGraphics on top of each annotated page (original file is
/// never touched). Strokes/shapes stay vector; highlighter uses graphics
/// transparency; text uses the bundled Tajawal font via [PdfService].
class AnnotationFlattener {
  /// Saves an annotated copy of [path] and returns the new file.
  /// Throws [PdfPasswordException] for protected files.
  static Future<File> saveCopy({
    required String path,
    required AnnotationDocument document,
  }) async {
    final service = PdfService.instance;
    final doc = await service.open(path);
    try {
      for (final pageIndex in document.annotatedPages) {
        if (pageIndex < 0 || pageIndex >= doc.pages.count) continue;
        final page = doc.pages[pageIndex];
        final size = page.size;
        final rotation = page.rotation.index * 90;
        for (final a in document.onPage(pageIndex)) {
          await _draw(page.graphics, a, size.width, size.height, rotation);
        }
      }
      final bytes = await doc.save();
      final file = await OutputDirs.newFile('pdf', 'pdf_annotated', 'pdf');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } finally {
      doc.dispose();
    }
  }

  static PdfColor _color(int argb) =>
      PdfColor((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);

  static Future<void> _draw(
    PdfGraphics g,
    Annotation a,
    double pageW,
    double pageH,
    int rotation,
  ) async {
    Offset pt(NormPoint p) {
      final r = normToPdfPoint(p, pageW, pageH, rotation);
      return Offset(r.x, r.y);
    }

    final widthPt = normWidthToPdf(a.width, pageW, pageH, rotation);
    final pen = PdfPen(
      _color(a.colorArgb),
      width: widthPt,
      lineCap: PdfLineCap.round,
      lineJoin: PdfLineJoin.round,
    );
    final state = g.save();
    if (a.opacity < 1) g.setTransparency(a.opacity.clamp(0.05, 1.0));
    try {
      switch (a.kind) {
        case AnnotationKind.stroke:
        case AnnotationKind.highlighter:
          if (a.points.length == 1) {
            final c = pt(a.points.first);
            g.drawEllipse(
              Rect.fromCenter(center: c, width: widthPt, height: widthPt),
              brush: PdfSolidBrush(_color(a.colorArgb)),
            );
          } else if (a.points.length > 1) {
            final pts = a.points.map(pt).toList();
            final path = PdfPath();
            for (var i = 1; i < pts.length; i++) {
              path.addLine(pts[i - 1], pts[i]);
            }
            g.drawPath(path, pen: pen);
          }
        case AnnotationKind.line:
        case AnnotationKind.arrow:
          if (a.points.length >= 2) {
            g.drawLine(pen, pt(a.points[0]), pt(a.points[1]));
            if (a.kind == AnnotationKind.arrow) {
              final (w1, w2) = arrowHeadPoints(
                a.points[0],
                a.points[1],
                (a.width * 4).clamp(0.02, 0.08),
              );
              g.drawLine(pen, pt(a.points[1]), pt(w1));
              g.drawLine(pen, pt(a.points[1]), pt(w2));
            }
          }
        case AnnotationKind.rect:
        case AnnotationKind.circle:
          if (a.points.length >= 2) {
            final bounds = Rect.fromPoints(pt(a.points[0]), pt(a.points[1]));
            if (a.kind == AnnotationKind.rect) {
              g.drawRectangle(pen: pen, bounds: bounds);
            } else {
              g.drawEllipse(bounds, pen: pen);
            }
          }
        case AnnotationKind.text:
          if (a.points.isNotEmpty && a.text.trim().isNotEmpty) {
            final anchor = pt(a.points.first);
            final fontPt = normWidthToPdf(a.fontSize, pageW, pageH, rotation);
            final font = await PdfService.instance.font(fontPt);
            g.drawString(
              a.text,
              font,
              brush: PdfSolidBrush(_color(a.colorArgb)),
              bounds: Rect.fromLTWH(
                anchor.dx,
                anchor.dy,
                (pageW - anchor.dx).clamp(40.0, pageW),
                fontPt * 3,
              ),
              format: PdfService.instance.rtlFormat(
                alignment: PdfTextAlignment.left,
              ),
            );
          }
      }
    } finally {
      g.restore(state);
    }
  }
}
