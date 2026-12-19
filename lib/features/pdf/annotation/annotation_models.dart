import 'dart:convert';
import 'dart:math' as math;

/// Pure annotation models + coordinate math (no Flutter imports, so every
/// transform here is unit-testable in isolation).
///
/// Coordinate convention: annotations are stored in *displayed* page space —
/// what the user sees after the page `/Rotate` is applied by the renderer —
/// normalized to 0..1 on both axes, origin top-left, y down. Stroke width
/// and font size are normalized relative to the displayed page width, so a
/// draft stays correct at any zoom / render resolution.

/// A point normalized to 0..1 within a page (origin top-left, y down).
class NormPoint {
  const NormPoint(this.x, this.y);

  final double x;
  final double y;

  NormPoint clamped() => NormPoint(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));

  double distanceTo(NormPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  List<double> toJson() => [x, y];

  factory NormPoint.fromJson(List<dynamic> j) =>
      NormPoint((j[0] as num).toDouble(), (j[1] as num).toDouble());

  @override
  bool operator ==(Object other) =>
      other is NormPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'NormPoint($x, $y)';
}

enum AnnotationKind { stroke, highlighter, text, rect, circle, line, arrow }

/// One annotation on one page. [points] holds: the polyline for
/// stroke/highlighter, two corners for rect/circle/line/arrow, and a single
/// anchor (top-left of the text box) for text.
class Annotation {
  const Annotation({
    required this.id,
    required this.kind,
    required this.page,
    required this.points,
    required this.colorArgb,
    this.width = 0.006,
    this.opacity = 1.0,
    this.text = '',
    this.fontSize = 0.045,
  });

  final String id;
  final AnnotationKind kind;

  /// Zero-based page index.
  final int page;
  final List<NormPoint> points;

  /// ARGB color, e.g. 0xFFE53935.
  final int colorArgb;

  /// Stroke width relative to displayed page width (0.006 ≈ 3.5pt on A4).
  final double width;

  /// 0..1 (highlighter typically 0.35).
  final double opacity;

  /// Text content for [AnnotationKind.text].
  final String text;

  /// Font size relative to displayed page width.
  final double fontSize;

  Annotation copyWith({List<NormPoint>? points}) => Annotation(
    id: id,
    kind: kind,
    page: page,
    points: points ?? this.points,
    colorArgb: colorArgb,
    width: width,
    opacity: opacity,
    text: text,
    fontSize: fontSize,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'page': page,
    'points': points.map((p) => p.toJson()).toList(),
    'color': colorArgb,
    'width': width,
    'opacity': opacity,
    if (text.isNotEmpty) 'text': text,
    'fontSize': fontSize,
  };

  factory Annotation.fromJson(Map<String, dynamic> j) => Annotation(
    id: j['id'] as String,
    kind: AnnotationKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => AnnotationKind.stroke,
    ),
    page: (j['page'] as num).toInt(),
    points: (j['points'] as List<dynamic>)
        .map((p) => NormPoint.fromJson(p as List<dynamic>))
        .toList(),
    colorArgb: (j['color'] as num).toInt(),
    width: (j['width'] as num?)?.toDouble() ?? 0.006,
    opacity: (j['opacity'] as num?)?.toDouble() ?? 1.0,
    text: j['text'] as String? ?? '',
    fontSize: (j['fontSize'] as num?)?.toDouble() ?? 0.045,
  );
}

/// All annotations of one file, grouped by page. Serializes to a compact
/// JSON draft string for autosave/restore.
class AnnotationDocument {
  AnnotationDocument([Map<int, List<Annotation>>? pages])
    : pages = pages ?? <int, List<Annotation>>{};

  final Map<int, List<Annotation>> pages;

  List<Annotation> onPage(int page) => pages[page] ?? const [];

  int get totalCount => pages.values.fold(0, (sum, l) => sum + l.length);

  bool get isEmpty => totalCount == 0;

  Set<int> get annotatedPages =>
      pages.entries.where((e) => e.value.isNotEmpty).map((e) => e.key).toSet();

  void add(Annotation a) => (pages[a.page] ??= []).add(a);

  bool remove(Annotation a) => pages[a.page]?.remove(a) ?? false;

  /// Inserts [a] back at [index] on its page (undo of an erase).
  void insertAt(Annotation a, int index) {
    final list = pages[a.page] ??= [];
    list.insert(index.clamp(0, list.length), a);
  }

  String encode() => jsonEncode({
    'v': 1,
    'items': [
      for (final list in pages.values) ...list.map((a) => a.toJson()),
    ],
  });

  /// Tolerant decode: corrupt/foreign JSON yields an empty document.
  static AnnotationDocument decode(String? raw) {
    if (raw == null || raw.isEmpty) return AnnotationDocument();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final doc = AnnotationDocument();
      for (final item in map['items'] as List<dynamic>? ?? const []) {
        doc.add(Annotation.fromJson(item as Map<String, dynamic>));
      }
      return doc;
    } catch (_) {
      return AnnotationDocument();
    }
  }
}

// ---------------------------------------------------------------------------
// Rotation-aware coordinate transforms.
//
// A page with /Rotate = R is displayed rotated R degrees clockwise.
// "Page space" below = unrotated PDF page space (what PdfGraphics draws in,
// origin top-left, y down); "display space" = what the user sees/touches.
// ---------------------------------------------------------------------------

int normalizeRotation(int rotationDeg) => ((rotationDeg % 360) + 360) % 360;

/// Display-normalized point -> unrotated page-normalized point.
NormPoint displayToPageNorm(NormPoint d, int rotationDeg) {
  return switch (normalizeRotation(rotationDeg)) {
    90 => NormPoint(d.y, 1 - d.x),
    180 => NormPoint(1 - d.x, 1 - d.y),
    270 => NormPoint(1 - d.y, d.x),
    _ => d,
  };
}

/// Unrotated page-normalized point -> display-normalized point.
NormPoint pageToDisplayNorm(NormPoint p, int rotationDeg) {
  return switch (normalizeRotation(rotationDeg)) {
    90 => NormPoint(1 - p.y, p.x),
    180 => NormPoint(1 - p.x, 1 - p.y),
    270 => NormPoint(p.y, 1 - p.x),
    _ => p,
  };
}

/// Displayed aspect ratio (width / height) of a page whose unrotated size is
/// [pageWidth] x [pageHeight] points.
double displayedAspect(double pageWidth, double pageHeight, int rotationDeg) {
  final r = normalizeRotation(rotationDeg);
  return (r == 90 || r == 270) ? pageHeight / pageWidth : pageWidth / pageHeight;
}

/// Display-normalized point -> absolute PDF points in unrotated page space,
/// ready for PdfGraphics drawing.
({double x, double y}) normToPdfPoint(
  NormPoint display,
  double pageWidth,
  double pageHeight,
  int rotationDeg,
) {
  final p = displayToPageNorm(display, rotationDeg);
  return (x: p.x * pageWidth, y: p.y * pageHeight);
}

/// Absolute PDF points in unrotated page space -> display-normalized point.
NormPoint pdfPointToNorm(
  double x,
  double y,
  double pageWidth,
  double pageHeight,
  int rotationDeg,
) {
  return pageToDisplayNorm(
    NormPoint(x / pageWidth, y / pageHeight),
    rotationDeg,
  );
}

/// Stroke width stored relative to displayed width -> PDF points. For
/// 90/270 rotation the displayed width is the unrotated height.
double normWidthToPdf(
  double widthNorm,
  double pageWidth,
  double pageHeight,
  int rotationDeg,
) {
  final r = normalizeRotation(rotationDeg);
  final displayWidth = (r == 90 || r == 270) ? pageHeight : pageWidth;
  return widthNorm * displayWidth;
}

// ---------------------------------------------------------------------------
// Geometry helpers (eraser hit-testing, arrow heads).
// ---------------------------------------------------------------------------

double distancePointToSegment(NormPoint p, NormPoint a, NormPoint b) {
  final abx = b.x - a.x;
  final aby = b.y - a.y;
  final lenSq = abx * abx + aby * aby;
  if (lenSq == 0) return p.distanceTo(a);
  var t = ((p.x - a.x) * abx + (p.y - a.y) * aby) / lenSq;
  t = t.clamp(0.0, 1.0);
  return p.distanceTo(NormPoint(a.x + abx * t, a.y + aby * t));
}

/// True when [p] touches [a] within [tolerance] (normalized units).
/// Text uses an approximate box: width grows with character count.
bool annotationHitTest(Annotation a, NormPoint p, double tolerance) {
  final reach = tolerance + a.width / 2;
  switch (a.kind) {
    case AnnotationKind.stroke:
    case AnnotationKind.highlighter:
      if (a.points.length == 1) return p.distanceTo(a.points.first) <= reach;
      for (var i = 0; i + 1 < a.points.length; i++) {
        if (distancePointToSegment(p, a.points[i], a.points[i + 1]) <= reach) {
          return true;
        }
      }
      return false;
    case AnnotationKind.line:
    case AnnotationKind.arrow:
      return a.points.length >= 2 &&
          distancePointToSegment(p, a.points[0], a.points[1]) <= reach;
    case AnnotationKind.rect:
    case AnnotationKind.circle:
      if (a.points.length < 2) return false;
      final l = math.min(a.points[0].x, a.points[1].x);
      final r = math.max(a.points[0].x, a.points[1].x);
      final t = math.min(a.points[0].y, a.points[1].y);
      final b = math.max(a.points[0].y, a.points[1].y);
      final corners = [
        NormPoint(l, t),
        NormPoint(r, t),
        NormPoint(r, b),
        NormPoint(l, b),
      ];
      for (var i = 0; i < 4; i++) {
        if (distancePointToSegment(p, corners[i], corners[(i + 1) % 4]) <=
            reach) {
          return true;
        }
      }
      return false;
    case AnnotationKind.text:
      if (a.points.isEmpty) return false;
      final anchor = a.points.first;
      final w = a.fontSize * 0.62 * math.max(1, a.text.length);
      final h = a.fontSize * 1.5;
      return p.x >= anchor.x - tolerance &&
          p.x <= anchor.x + w + tolerance &&
          p.y >= anchor.y - tolerance &&
          p.y <= anchor.y + h + tolerance;
  }
}

/// The two wing points of an arrow head at [tip], coming from [from].
/// [size] is the wing length in normalized units. Note: normalized x/y are
/// scaled by different page dimensions, so on non-square pages the head is
/// slightly skewed — visually negligible at these sizes.
(NormPoint, NormPoint) arrowHeadPoints(
  NormPoint from,
  NormPoint tip,
  double size,
) {
  final angle = math.atan2(tip.y - from.y, tip.x - from.x);
  const spread = 0.45; // ~26 degrees
  NormPoint wing(double a) =>
      NormPoint(tip.x - size * math.cos(a), tip.y - size * math.sin(a));
  return (wing(angle - spread), wing(angle + spread));
}
