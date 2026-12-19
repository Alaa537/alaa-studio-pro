import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'scan_models.dart';

/// Page enhancement for the scanner (v5 part 3), built on the `image`
/// package. Everything here is synchronous CPU work — call it through
/// `compute(opProcessScanPage, {...})` from the UI/job runner.
///
/// Pipeline order: EXIF orientation → rotate (quarter turns) → crop
/// (fractions in rotated space) → downscale to the quality tier →
/// mode enhancement → JPEG encode.

/// Quality tiers: (label, max width px, JPEG quality).
const List<(String, int, int)> kScanQualityTiers = [
  ('متوسطة', 1400, 72),
  ('عالية', 2000, 84),
  ('قصوى', 2800, 92),
];

/// Processes one scanned page and returns JPEG bytes.
Uint8List processScanPage(
  Uint8List bytes, {
  required ScanPageData page,
  required int maxWidth,
  required int jpegQuality,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('مش قادر أقرأ الصورة دي. جرّب صورة تانية.');
  }
  var image = img.bakeOrientation(decoded);
  final turns = page.rotationTurns % 4;
  if (turns != 0) image = img.copyRotate(image, angle: turns * 90);
  if (page.isCropped) {
    final x = (page.cropLeft * image.width).round();
    final y = (page.cropTop * image.height).round();
    final w = ((page.cropRight - page.cropLeft) * image.width).round();
    final h = ((page.cropBottom - page.cropTop) * image.height).round();
    image = img.copyCrop(
      image,
      x: x.clamp(0, image.width - 1),
      y: y.clamp(0, image.height - 1),
      width: w.clamp(1, image.width - x),
      height: h.clamp(1, image.height - y),
    );
  }
  if (image.width > maxWidth) {
    image = img.copyResize(image, width: maxWidth);
  }
  image = switch (page.mode) {
    ScanMode.original => image,
    ScanMode.document => _documentEnhance(image),
    ScanMode.gray => img.adjustColor(img.grayscale(image), contrast: 1.08),
    ScanMode.bw => _adaptiveBw(image),
  };
  return img.encodeJpg(image, quality: jpegQuality.clamp(1, 100));
}

/// compute() wrapper. Keys: bytes, page (ScanPageData JSON map),
/// maxWidth, jpegQuality.
Uint8List opProcessScanPage(Map<String, Object?> a) => processScanPage(
  a['bytes']! as Uint8List,
  page: ScanPageData.fromJson(
    (a['page']! as Map).cast<String, dynamic>(),
  ),
  maxWidth: (a['maxWidth'] as num?)?.toInt() ?? 2000,
  jpegQuality: (a['jpegQuality'] as num?)?.toInt() ?? 84,
);

/// Document mode: luminance levels stretch (1%..99% percentiles) so
/// paper goes white and ink goes dark, plus a gentle saturation cut
/// to kill color casts from indoor lighting.
img.Image _documentEnhance(img.Image src) {
  final hist = List<int>.filled(256, 0);
  for (final p in src) {
    hist[_luma(p)]++;
  }
  final total = src.width * src.height;
  int percentile(double q) {
    var acc = 0;
    for (var i = 0; i < 256; i++) {
      acc += hist[i];
      if (acc >= total * q) return i;
    }
    return 255;
  }

  final lo = percentile(0.01);
  final hi = math.max(lo + 1, percentile(0.99));
  final out = img.Image(width: src.width, height: src.height);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final p = src.getPixel(x, y);
      int stretch(num v) =>
          (((v - lo) * 255) / (hi - lo)).round().clamp(0, 255);
      var r = stretch(p.r);
      var g = stretch(p.g);
      var b = stretch(p.b);
      final gray = (r * 0.299 + g * 0.587 + b * 0.114).round();
      r = (gray + (r - gray) * 0.8).round().clamp(0, 255);
      g = (gray + (g - gray) * 0.8).round().clamp(0, 255);
      b = (gray + (b - gray) * 0.8).round().clamp(0, 255);
      out.setPixelRgb(x, y, r, g, b);
    }
  }
  return out;
}

/// True black & white with an adaptive (local mean) threshold via an
/// integral image, so shadows and uneven lighting do not turn half
/// the page black the way a fixed threshold would.
img.Image _adaptiveBw(img.Image src) {
  final gray = img.grayscale(src);
  final w = gray.width;
  final h = gray.height;
  // Integral image with a zero border: integral[y+1][x+1].
  final integral = List.generate(h + 1, (_) => List<int>.filled(w + 1, 0));
  for (var y = 0; y < h; y++) {
    var rowSum = 0;
    for (var x = 0; x < w; x++) {
      rowSum += gray.getPixel(x, y).r.toInt();
      integral[y + 1][x + 1] = integral[y][x + 1] + rowSum;
    }
  }
  var window = (w / 24).round();
  if (window < 15) window = 15;
  if (window.isEven) window++;
  final half = window ~/ 2;
  const offset = 12;
  final out = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    final y0 = math.max(0, y - half);
    final y1 = math.min(h - 1, y + half);
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - half);
      final x1 = math.min(w - 1, x + half);
      final sum =
          integral[y1 + 1][x1 + 1] -
          integral[y0][x1 + 1] -
          integral[y1 + 1][x0] +
          integral[y0][x0];
      final count = (x1 - x0 + 1) * (y1 - y0 + 1);
      final mean = sum / count;
      final v = gray.getPixel(x, y).r < mean - offset ? 0 : 255;
      out.setPixelRgb(x, y, v, v, v);
    }
  }
  return out;
}

int _luma(img.Pixel p) =>
    (p.r * 0.299 + p.g * 0.587 + p.b * 0.114).round().clamp(0, 255);
