import 'dart:math' as math;

/// Pure coordinate-conversion layer between the placement editor UI
/// (free drag / pinch / rotate on a real page preview) and the existing
/// coarse settings of [PdfService] — whose processing logic is NOT
/// changed by the v4 migration:
///
/// * stamp / signature: `corner` (5 zones) + `widthPt`; rotation is
///   baked into the image bytes by the UI before calling the service.
/// * add text: `position` band (top | center | bottom), horizontally
///   centered, no rotation in the service.
/// * watermark: always centered, rotated -35 degrees by the service.
/// * page numbers: always bottom-center by the service.
/// * header / footer: fixed top / bottom bands by the service.
/// * redact: free fractions (x, y, w, h) — exact placement.
///
/// The editor preview therefore always shows the *snapped* landing
/// zone the service will really produce, never a free position the
/// service cannot reproduce. All fractions are relative to the
/// displayed page (0..1, origin top-left, x rightwards in page space,
/// independent of the RTL interface direction).

/// Reference A4 size in PDF points, used only to translate between
/// width fractions and the point widths the service expects.
const double kRefPageWidthPt = 595;
const double kRefPageHeightPt = 842;

/// Service margin for stamped images, in points (see PdfService).
const double kStampMarginPt = 36;

/// One element placement in page fractions.
class Placement {
  const Placement({
    required this.centerX,
    required this.centerY,
    required this.widthFrac,
    this.rotationDeg = 0,
  });

  /// Center of the element, 0..1 of page width / height.
  final double centerX;
  final double centerY;

  /// Element width as a fraction of page width.
  final double widthFrac;

  /// Clockwise rotation in degrees (screen/page space).
  final double rotationDeg;

  Placement copyWith({
    double? centerX,
    double? centerY,
    double? widthFrac,
    double? rotationDeg,
  }) => Placement(
    centerX: centerX ?? this.centerX,
    centerY: centerY ?? this.centerY,
    widthFrac: widthFrac ?? this.widthFrac,
    rotationDeg: rotationDeg ?? this.rotationDeg,
  );

  /// Keeps the element center on the page and the width sane.
  Placement clamped({double minWidth = 0.05, double maxWidth = 1}) => Placement(
    centerX: centerX.clamp(0.0, 1.0).toDouble(),
    centerY: centerY.clamp(0.0, 1.0).toDouble(),
    widthFrac: widthFrac.clamp(minWidth, maxWidth).toDouble(),
    rotationDeg: normalizeAngle(rotationDeg),
  );

  @override
  bool operator ==(Object other) =>
      other is Placement &&
      other.centerX == centerX &&
      other.centerY == centerY &&
      other.widthFrac == widthFrac &&
      other.rotationDeg == rotationDeg;

  @override
  int get hashCode => Object.hash(centerX, centerY, widthFrac, rotationDeg);

  @override
  String toString() =>
      'Placement($centerX, $centerY, w=$widthFrac, rot=$rotationDeg)';
}

/// Normalizes an angle to (-180, 180].
double normalizeAngle(double deg) {
  var d = deg % 360;
  if (d > 180) d -= 360;
  if (d <= -180) d += 360;
  return d;
}

/// Snaps an angle to the nearest [step] degrees (default 15), so a
/// finger rotation lands on tidy values; 0 stays exactly 0.
double snapAngle(double deg, {double step = 15}) {
  if (step <= 0) return normalizeAngle(deg);
  return normalizeAngle((deg / step).round() * step);
}

// ------------------------------------------------------------ corners

/// The five stamp zones understood by PdfService.stampImage /
/// batesStamp, in Arabic-chip order.
const List<String> kStampCorners = [
  'bottomRight',
  'bottomLeft',
  'topRight',
  'topLeft',
  'center',
];

/// Arabic label for a stamp corner value.
String cornerLabel(String corner) => switch (corner) {
  'bottomRight' => 'أسفل يمين',
  'bottomLeft' => 'أسفل يسار',
  'topRight' => 'أعلى يمين',
  'topLeft' => 'أعلى يسار',
  'center' => 'المنتصف',
  _ => corner,
};

/// Which service corner a freely dragged center falls into. The
/// middle box (roughly the central third in both axes) is `center`;
/// everything else is the quadrant the center sits in. Page space:
/// x grows rightwards, so x > 0.5 is the right side of the page
/// regardless of the RTL interface.
String cornerForCenter(double centerX, double centerY) {
  final x = centerX.clamp(0.0, 1.0).toDouble();
  final y = centerY.clamp(0.0, 1.0).toDouble();
  if (x >= 0.36 && x <= 0.64 && y >= 0.36 && y <= 0.64) return 'center';
  final vertical = y < 0.5 ? 'top' : 'bottom';
  final horizontal = x < 0.5 ? 'Left' : 'Right';
  return '$vertical$horizontal';
}

/// Center (page fractions) where the service will draw an element of
/// [widthFrac] page-widths and [elementAspect] (width / height) when
/// stamped in [corner] with the service's fixed margin. [pageAspect]
/// is page width / height. This is what the preview shows.
({double x, double y}) centerForCorner(
  String corner, {
  required double widthFrac,
  required double elementAspect,
  required double pageAspect,
}) {
  final w = widthFrac.clamp(0.02, 1.0).toDouble();
  final aspect = elementAspect <= 0 ? 1.0 : elementAspect;
  final pAspect = pageAspect <= 0
      ? kRefPageWidthPt / kRefPageHeightPt
      : pageAspect;
  // Element height as a fraction of page height.
  final hFrac = (w / aspect) * pAspect;
  final marginX = kStampMarginPt / kRefPageWidthPt;
  final marginY = kStampMarginPt / kRefPageHeightPt;
  final left = marginX + w / 2;
  final right = 1 - marginX - w / 2;
  final top = marginY + hFrac / 2;
  final bottom = 1 - marginY - hFrac / 2;
  return switch (corner) {
    'topLeft' => (x: left, y: top),
    'topRight' => (x: right, y: top),
    'bottomLeft' => (x: left, y: bottom),
    'center' => (x: 0.5, y: 0.5),
    _ => (x: right, y: bottom), // bottomRight (service default)
  };
}

/// Snapped placement for a stamp/signature: corner from the dragged
/// center, width and rotation preserved.
Placement snapToCorner(
  Placement raw, {
  required double elementAspect,
  required double pageAspect,
}) {
  final corner = cornerForCenter(raw.centerX, raw.centerY);
  final c = centerForCorner(
    corner,
    widthFrac: raw.widthFrac,
    elementAspect: elementAspect,
    pageAspect: pageAspect,
  );
  return raw.copyWith(centerX: c.x, centerY: c.y);
}

/// Stamp width in points for a width fraction (service clamps again).
double stampWidthPt(double widthFrac) =>
    (widthFrac.clamp(0.02, 1.0) * kRefPageWidthPt).clamp(40.0, 520.0);

/// Width fraction for a stamp width in points.
double widthFracForStampPt(double widthPt) =>
    (widthPt / kRefPageWidthPt).clamp(0.02, 1.0).toDouble();

// ------------------------------------------------------------ add text

/// Text band for a dragged center Y: top / center / bottom thirds.
String textBandForY(double centerY) {
  final y = centerY.clamp(0.0, 1.0).toDouble();
  if (y < 1 / 3) return 'top';
  if (y > 2 / 3) return 'bottom';
  return 'center';
}

/// Center Y (page fraction) of the band the service draws text in,
/// mirroring PdfService.addText geometry on a reference page.
double textBandCenterY(String band, double fontSize) {
  final y = switch (band) {
    'top' => 36.0,
    'bottom' => kRefPageHeightPt - 36 - fontSize * 2.2,
    _ => kRefPageHeightPt / 2 - fontSize,
  };
  return ((y + fontSize * 1.2) / kRefPageHeightPt).clamp(0.0, 1.0).toDouble();
}

/// Font size from a pinch-scaled element width: the text box spans
/// the page width in the service, so width fraction maps linearly
/// onto the slider range the old panel used (10..64).
double fontSizeForWidthFrac(double widthFrac) =>
    (10 + widthFrac.clamp(0.0, 1.0) * 54).clamp(10.0, 64.0).toDouble();

/// Inverse of [fontSizeForWidthFrac].
double widthFracForFontSize(double fontSize) =>
    ((fontSize.clamp(10.0, 64.0) - 10) / 54).clamp(0.0, 1.0).toDouble();

// ------------------------------------------- fixed-placement services

/// Watermark placement exactly as the service draws it: centered,
/// rotated -35 degrees. [fontSize] maps to the preview width.
Placement watermarkPlacement(double fontSize) => Placement(
  centerX: 0.5,
  centerY: 0.5,
  widthFrac: (fontSize / 110).clamp(0.2, 1.0).toDouble(),
  rotationDeg: -35,
);

/// Page-number placement exactly as the service draws it.
const Placement pageNumberPlacement = Placement(
  centerX: 0.5,
  centerY: 1 - 24 / kRefPageHeightPt,
  widthFrac: 0.3,
);

/// Header band center Y (service: y = 20pt).
double headerBandCenterY(double fontSize) =>
    ((20 + fontSize * 0.9) / kRefPageHeightPt).clamp(0.0, 1.0).toDouble();

/// Footer band center Y (service: bottom - 20pt - 1.8 * fontSize).
double footerBandCenterY(double fontSize) =>
    ((kRefPageHeightPt - 20 - fontSize * 0.9) / kRefPageHeightPt)
        .clamp(0.0, 1.0)
        .toDouble();

// --------------------------------------------------------------- redact

/// Redact fractions (x, y, w, h of page size) for a freely placed
/// rectangle element. [elementAspect] is width / height of the box,
/// [pageAspect] is page width / height.
({double x, double y, double w, double h}) redactFractions(
  Placement p, {
  required double elementAspect,
  required double pageAspect,
}) {
  final aspect = elementAspect <= 0 ? 1.0 : elementAspect;
  final pAspect = pageAspect <= 0
      ? kRefPageWidthPt / kRefPageHeightPt
      : pageAspect;
  final w = p.widthFrac.clamp(0.02, 1.0).toDouble();
  final h = ((w / aspect) * pAspect).clamp(0.01, 1.0).toDouble();
  final x = (p.centerX - w / 2).clamp(0.0, math.max(0.0, 1 - w)).toDouble();
  final y = (p.centerY - h / 2).clamp(0.0, math.max(0.0, 1 - h)).toDouble();
  return (x: x, y: y, w: w, h: h);
}

/// Placement for existing redact fractions (slider state / defaults).
Placement placementForRedact({
  required double x,
  required double y,
  required double w,
  required double h,
  required double pageAspect,
}) {
  final widthFrac = w.clamp(0.02, 1.0).toDouble();
  final heightFrac = h.clamp(0.01, 1.0).toDouble();
  // Aspect is derived by callers from w/h; rotation stays zero.
  return Placement(
    centerX: (x + widthFrac / 2).clamp(0.0, 1.0).toDouble(),
    centerY: (y + heightFrac / 2).clamp(0.0, 1.0).toDouble(),
    widthFrac: widthFrac,
  );
}

/// Element aspect (width / height in page space) for redact
/// fractions, for the editor preview.
double redactAspect({
  required double w,
  required double h,
  required double pageAspect,
}) {
  final pAspect = pageAspect <= 0
      ? kRefPageWidthPt / kRefPageHeightPt
      : pageAspect;
  if (h <= 0) return 1;
  // Absolute width w*W vs absolute height h*H where H = W/pageAspect:
  // aspect = w / (h / pageAspect) = w * pageAspect / h.
  return w * pAspect / h;
}

// ------------------------------------------------------- page selection

/// Compresses sorted unique 0-based [indices] into the manual range
/// text the service parses, e.g. [0,1,2,4] -> "1-3,5". Empty input
/// gives an empty string.
String indicesToRangeText(List<int> indices) {
  if (indices.isEmpty) return '';
  final sorted = indices.toSet().toList()..sort();
  final parts = <String>[];
  var start = sorted.first;
  var prev = sorted.first;
  void flush() =>
      parts.add(start == prev ? '${start + 1}' : '${start + 1}-${prev + 1}');
  for (final i in sorted.skip(1)) {
    if (i == prev + 1) {
      prev = i;
    } else {
      flush();
      start = prev = i;
    }
  }
  flush();
  return parts.join(',');
}

// --------------------------------------------------------- compress est.

/// Rough expected-size range after recompressing, as fractions of
/// the current size. This is only a labelled estimate for the UI:
/// already-compressed content may barely shrink at any level.
/// [level] is 'none' | 'normal' | 'best' (PdfCompressionLevel names).
({double minFrac, double maxFrac}) compressEstimateFrac(String level) =>
    switch (level) {
      'best' => (minFrac: 0.70, maxFrac: 0.95),
      'normal' => (minFrac: 0.85, maxFrac: 0.98),
      _ => (minFrac: 0.98, maxFrac: 1.05),
    };
