import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Pure, offline image operations built on package:image.
///
/// Every operation is exposed twice:
///  * a typed top-level function (easy to unit-test and read), and
///  * a `opXxx(Map<String, Object?> args)` wrapper whose single Map argument
///    is sendable, so the UI can run it with `compute(opXxx, args)` without
///    janking the UI thread.
///
/// All operations throw a [FormatException] with an Arabic message when the
/// input bytes cannot be decoded as an image.

/// Ready-made looks the user can apply with one tap.
enum ImageFilter { none, bw, sepia, vivid, warm, cold, invert }

extension ImageFilterX on ImageFilter {
  /// Arabic label shown on the filter chip.
  String get label => switch (this) {
    ImageFilter.none => 'بدون فلتر',
    ImageFilter.bw => 'أبيض وأسود',
    ImageFilter.sepia => 'كلاسيك',
    ImageFilter.vivid => 'حيوي',
    ImageFilter.warm => 'دافئ',
    ImageFilter.cold => 'بارد',
    ImageFilter.invert => 'عكس الألوان',
  };
}

/// Manual fine-tuning values driven by sliders.
///
/// [brightness] is -1..1 (0 = unchanged), [contrast] and [saturation] are
/// 0..2 (1 = unchanged), [blur] is a gaussian radius 0..10 (0 = sharp).
class Adjustments {
  const Adjustments({
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.blur = 0,
  });

  final double brightness;
  final double contrast;
  final double saturation;
  final double blur;

  bool get isIdentity =>
      brightness == 0 && contrast == 1 && saturation == 1 && blur == 0;

  Adjustments copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? blur,
  }) => Adjustments(
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    blur: blur ?? this.blur,
  );
}

const String _decodeError =
    'مش قادر أقرأ الصورة دي. جرّب صورة تانية بصيغة JPG أو PNG.';

img.Image _decode(Uint8List bytes) {
  img.Image? image;
  try {
    image = img.decodeImage(bytes);
  } catch (_) {
    image = null;
  }
  if (image == null) throw const FormatException(_decodeError);
  // Animated/multi-frame inputs: work on the first frame only.
  if (image.numFrames > 1) image = image.frames.first;
  // Normalize palette / odd formats so every filter below is safe.
  if (image.hasPalette || image.numChannels < 3) {
    image = image.convert(numChannels: 4);
  }
  return image;
}

Uint8List _encode(img.Image image, String format, int quality) {
  return switch (format.toLowerCase()) {
    'png' => img.encodePng(image),
    'webp' => img.encodeWebP(
      image,
      lossless: false,
      quality: quality.clamp(1, 100),
    ),
    'bmp' => img.encodeBmp(image),
    _ => img.encodeJpg(image, quality: quality.clamp(1, 100)),
  };
}

img.ColorRgb8 _colorFromArgb(int argb) =>
    img.ColorRgb8((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);

/// Scales the RGB channels in place — used for the warm / cold looks.
img.Image _scaleChannels(img.Image image, double r, double g, double b) {
  for (final p in image) {
    p
      ..r = (p.r * r).clamp(0, 255)
      ..g = (p.g * g).clamp(0, 255)
      ..b = (p.b * b).clamp(0, 255);
  }
  return image;
}

/// Applies a ready-made [filter] plus manual [adjustments].
///
/// package:image's adjustColor brightness is a scalar where 1.0 means
/// "unchanged", so our -1..1 slider maps to `1 + brightness` (clamped >= 0).
Uint8List applyFilterAndAdjust(
  Uint8List bytes,
  ImageFilter filter,
  Adjustments adjustments, {
  String format = 'jpg',
  int quality = 92,
}) {
  var image = _decode(bytes);
  image = switch (filter) {
    ImageFilter.none => image,
    ImageFilter.bw => img.grayscale(image),
    ImageFilter.sepia => img.sepia(image),
    ImageFilter.invert => img.invert(image),
    ImageFilter.vivid => img.adjustColor(
      image,
      saturation: 1.45,
      contrast: 1.12,
    ),
    ImageFilter.warm => _scaleChannels(image, 1.14, 1.03, 0.80),
    ImageFilter.cold => _scaleChannels(image, 0.82, 1.0, 1.16),
  };
  final a = adjustments;
  if (a.brightness != 0 || a.contrast != 1 || a.saturation != 1) {
    image = img.adjustColor(
      image,
      brightness: math.max(0.0, 1 + a.brightness),
      contrast: a.contrast,
      saturation: a.saturation,
    );
  }
  final radius = a.blur.round();
  if (radius > 0) image = img.gaussianBlur(image, radius: radius);
  return _encode(image, format, quality);
}

/// Rotates by whole quarter turns (clockwise) and/or flips the image.
Uint8List rotateFlip(
  Uint8List bytes, {
  int quarterTurns = 0,
  bool flipH = false,
  bool flipV = false,
  String format = 'jpg',
  int quality = 92,
}) {
  var image = _decode(bytes);
  final turns = ((quarterTurns % 4) + 4) % 4;
  if (turns != 0) image = img.copyRotate(image, angle: turns * 90);
  if (flipH && flipV) {
    image = img.flip(image, direction: img.FlipDirection.both);
  } else if (flipH) {
    image = img.flip(image, direction: img.FlipDirection.horizontal);
  } else if (flipV) {
    image = img.flip(image, direction: img.FlipDirection.vertical);
  }
  return _encode(image, format, quality);
}

/// Resizes by [scalePercent] (e.g. 50 = half size) or to an exact [width]
/// (height keeps the aspect ratio). One of the two must be given.
Uint8List resizeImage(
  Uint8List bytes, {
  double? scalePercent,
  int? width,
  String format = 'jpg',
  int quality = 92,
}) {
  final image = _decode(bytes);
  final targetW =
      width ??
      (scalePercent != null
          ? math.max(1, (image.width * scalePercent / 100).round())
          : null);
  if (targetW == null) {
    throw const FormatException('حدد نسبة التصغير أو العرض المطلوب.');
  }
  final resized = img.copyResize(
    image,
    width: math.max(1, targetW),
    interpolation: img.Interpolation.average,
  );
  return _encode(resized, format, quality);
}

/// Adds a solid frame of [thickness] px in [colorArgb] around the image.
Uint8List addFrame(
  Uint8List bytes, {
  required int thickness,
  required int colorArgb,
  String format = 'jpg',
  int quality = 92,
}) {
  final image = _decode(bytes);
  final t = math.max(0, thickness);
  final canvas = img.Image(
    width: image.width + t * 2,
    height: image.height + t * 2,
    numChannels: 4,
  );
  img.fill(canvas, color: _colorFromArgb(colorArgb));
  img.compositeImage(canvas, image, dstX: t, dstY: t);
  return _encode(canvas, format, quality);
}

/// Cover-crops [src] to exactly [w]x[h] (resize to cover, crop the center).
img.Image _coverCrop(img.Image src, int w, int h) {
  final scale = math.max(w / src.width, h / src.height);
  final rw = math.max(w, (src.width * scale).ceil());
  final rh = math.max(h, (src.height * scale).ceil());
  final resized = img.copyResize(
    src,
    width: rw,
    height: rh,
    interpolation: img.Interpolation.average,
  );
  return img.copyCrop(
    resized,
    x: (rw - w) ~/ 2,
    y: (rh - h) ~/ 2,
    width: w,
    height: h,
  );
}

/// Builds a collage from 2–4 images on a 1080px-wide canvas:
/// 2 = side by side, 3 = one big + two stacked, 4 = 2x2 grid.
/// Every cell is cover-cropped so nothing looks stretched.
Uint8List makeCollage(
  List<Uint8List> images, {
  int gap = 12,
  int bgArgb = 0xFF0B0E1A,
  String format = 'jpg',
  int quality = 92,
}) {
  if (images.length < 2 || images.length > 4) {
    throw const FormatException('اختار من صورتين لأربع صور للكولاج.');
  }
  final decoded = images.map(_decode).toList();
  const totalW = 1080;
  final g = math.max(0, gap);
  // Cell rectangles (x, y, w, h) per layout.
  final halfW = (totalW - g * 3) ~/ 2;
  final cells = switch (decoded.length) {
    2 => <(int, int, int, int)>[
      (g, g, halfW, halfW * 4 ~/ 3),
      (g * 2 + halfW, g, halfW, halfW * 4 ~/ 3),
    ],
    3 => <(int, int, int, int)>[
      (g, g, halfW, halfW * 4 ~/ 3),
      (g * 2 + halfW, g, halfW, (halfW * 4 ~/ 3 - g) ~/ 2),
      (
        g * 2 + halfW,
        g * 2 + (halfW * 4 ~/ 3 - g) ~/ 2,
        halfW,
        (halfW * 4 ~/ 3 - g) ~/ 2,
      ),
    ],
    _ => <(int, int, int, int)>[
      (g, g, halfW, halfW),
      (g * 2 + halfW, g, halfW, halfW),
      (g, g * 2 + halfW, halfW, halfW),
      (g * 2 + halfW, g * 2 + halfW, halfW, halfW),
    ],
  };
  final totalH = cells.map((c) => c.$2 + c.$4).reduce(math.max) + g;
  final canvas = img.Image(width: totalW, height: totalH, numChannels: 4);
  img.fill(canvas, color: _colorFromArgb(bgArgb));
  for (var i = 0; i < decoded.length; i++) {
    final (x, y, w, h) = cells[i];
    img.compositeImage(canvas, _coverCrop(decoded[i], w, h), dstX: x, dstY: y);
  }
  return _encode(canvas, format, quality);
}

/// Pads the image to an [aspectW]:[aspectH] canvas (1080px wide) without
/// cropping it: the background is a blurred, darkened cover of the same
/// image and the original sits contained in the center — the classic
/// story/reels look.
Uint8List socialPad(
  Uint8List bytes, {
  required double aspectW,
  required double aspectH,
  String format = 'jpg',
  int quality = 92,
}) {
  final image = _decode(bytes);
  const outW = 1080;
  final outH = math.max(1, (outW * aspectH / aspectW).round());
  var bg = _coverCrop(image, outW, outH);
  bg = img.gaussianBlur(bg, radius: 24);
  bg = img.adjustColor(bg, brightness: 0.72, saturation: 1.1);
  // Original contained inside the canvas (never cropped, never upscaled
  // beyond the canvas).
  final scale = math.min(outW / image.width, outH / image.height);
  final fgW = math.max(1, (image.width * scale).round());
  final fgH = math.max(1, (image.height * scale).round());
  final fg = (fgW == image.width && fgH == image.height)
      ? image
      : img.copyResize(
          image,
          width: fgW,
          height: fgH,
          interpolation: img.Interpolation.average,
        );
  img.compositeImage(bg, fg, dstX: (outW - fgW) ~/ 2, dstY: (outH - fgH) ~/ 2);
  return _encode(bg, format, quality);
}

/// Samples the pixel at fractional coordinates ([fx], [fy] in 0..1).
({int r, int g, int b, String hex}) pixelColor(
  Uint8List bytes,
  double fx,
  double fy,
) {
  final image = _decode(bytes);
  final x = (fx.clamp(0.0, 0.9999) * image.width).floor();
  final y = (fy.clamp(0.0, 0.9999) * image.height).floor();
  final p = image.getPixel(x, y);
  final r = p.r.toInt().clamp(0, 255);
  final g = p.g.toInt().clamp(0, 255);
  final b = p.b.toInt().clamp(0, 255);
  String two(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  return (r: r, g: g, b: b, hex: '#${two(r)}${two(g)}${two(b)}');
}

/// Width/height of an encoded image, or throws like every other op.
({int width, int height}) imageSize(Uint8List bytes) {
  final image = _decode(bytes);
  return (width: image.width, height: image.height);
}

// ---------------------------------------------------------------------------
// compute() wrappers — each takes one sendable Map. Arg keys are documented
// on every wrapper; the screen builds these maps.
// ---------------------------------------------------------------------------

double _d(Map<String, Object?> a, String k, double fallback) =>
    (a[k] as num?)?.toDouble() ?? fallback;
int _i(Map<String, Object?> a, String k, int fallback) =>
    (a[k] as num?)?.toInt() ?? fallback;
String _fmt(Map<String, Object?> a) => (a['format'] as String?) ?? 'jpg';
int _quality(Map<String, Object?> a) => _i(a, 'quality', 92);

/// Keys: bytes (Uint8List), filter (ImageFilter index int),
/// brightness/contrast/saturation/blur (double), format, quality.
Uint8List opApplyFilter(Map<String, Object?> a) => applyFilterAndAdjust(
  a['bytes']! as Uint8List,
  ImageFilter.values[_i(a, 'filter', 0)],
  Adjustments(
    brightness: _d(a, 'brightness', 0),
    contrast: _d(a, 'contrast', 1),
    saturation: _d(a, 'saturation', 1),
    blur: _d(a, 'blur', 0),
  ),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, quarterTurns (int), flipH/flipV (bool), format, quality.
Uint8List opRotateFlip(Map<String, Object?> a) => rotateFlip(
  a['bytes']! as Uint8List,
  quarterTurns: _i(a, 'quarterTurns', 0),
  flipH: a['flipH'] == true,
  flipV: a['flipV'] == true,
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, scalePercent (double?), width (int?), format, quality.
Uint8List opResize(Map<String, Object?> a) => resizeImage(
  a['bytes']! as Uint8List,
  scalePercent: (a['scalePercent'] as num?)?.toDouble(),
  width: (a['width'] as num?)?.toInt(),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, thickness (int), colorArgb (int), format, quality.
Uint8List opAddFrame(Map<String, Object?> a) => addFrame(
  a['bytes']! as Uint8List,
  thickness: _i(a, 'thickness', 24),
  colorArgb: _i(a, 'colorArgb', 0xFFFFFFFF),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: images (list of Uint8List), gap (int), bgArgb (int), format, quality.
Uint8List opMakeCollage(Map<String, Object?> a) => makeCollage(
  (a['images']! as List).cast<Uint8List>(),
  gap: _i(a, 'gap', 12),
  bgArgb: _i(a, 'bgArgb', 0xFF0B0E1A),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, aspectW/aspectH (double), format, quality.
Uint8List opSocialPad(Map<String, Object?> a) => socialPad(
  a['bytes']! as Uint8List,
  aspectW: _d(a, 'aspectW', 9),
  aspectH: _d(a, 'aspectH', 16),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, fx/fy (double 0..1). Returns {r, g, b, hex}.
Map<String, Object?> opPixelColor(Map<String, Object?> a) {
  final c = pixelColor(
    a['bytes']! as Uint8List,
    _d(a, 'fx', 0.5),
    _d(a, 'fy', 0.5),
  );
  return {'r': c.r, 'g': c.g, 'b': c.b, 'hex': c.hex};
}

/// Keys: bytes. Returns {width, height}.
Map<String, Object?> opImageSize(Map<String, Object?> a) {
  final s = imageSize(a['bytes']! as Uint8List);
  return {'width': s.width, 'height': s.height};
}

// ---------------------------------------------------------------------------
// v2 operations
// ---------------------------------------------------------------------------

/// One dominant color extracted from an image.
typedef PaletteColor = ({int r, int g, int b, String hex, double share});

String _hexOf(int r, int g, int b) {
  String two(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  return '#${two(r)}${two(g)}${two(b)}';
}

/// Extracts up to [count] dominant colors by quantizing pixels into
/// 32-step buckets on a downscaled copy, then averaging each bucket.
/// [share] is the fraction of sampled pixels in that bucket (0..1).
List<PaletteColor> extractPalette(Uint8List bytes, {int count = 6}) {
  if (count < 1 || count > 12) {
    throw const FormatException('عدد الألوان من 1 إلى 12.');
  }
  var image = _decode(bytes);
  if (image.width > 160 || image.height > 160) {
    image = img.copyResize(
      image,
      width: image.width >= image.height ? 160 : null,
      height: image.height > image.width ? 160 : null,
      interpolation: img.Interpolation.average,
    );
  }
  // bucket key -> [sumR, sumG, sumB, n]
  final buckets = <int, List<int>>{};
  var total = 0;
  for (final p in image) {
    if (p.a < 128) continue; // ignore transparent pixels
    final r = p.r.toInt().clamp(0, 255);
    final g = p.g.toInt().clamp(0, 255);
    final b = p.b.toInt().clamp(0, 255);
    final key = ((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5);
    final bucket = buckets.putIfAbsent(key, () => [0, 0, 0, 0]);
    bucket[0] += r;
    bucket[1] += g;
    bucket[2] += b;
    bucket[3]++;
    total++;
  }
  if (total == 0) {
    throw const FormatException('الصورة شفافة بالكامل، مفيش ألوان نستخرجها.');
  }
  final sorted = buckets.values.toList()..sort((a, b) => b[3].compareTo(a[3]));
  return [
    for (final bucket in sorted.take(count))
      (
        r: (bucket[0] / bucket[3]).round(),
        g: (bucket[1] / bucket[3]).round(),
        b: (bucket[2] / bucket[3]).round(),
        hex: _hexOf(
          (bucket[0] / bucket[3]).round(),
          (bucket[1] / bucket[3]).round(),
          (bucket[2] / bucket[3]).round(),
        ),
        share: bucket[3] / total,
      ),
  ];
}

/// Rounds the corners (radius = [radiusPct]% of the shorter side) and
/// optionally adds a soft drop shadow on a transparent canvas.
/// Always returns PNG so transparency survives.
Uint8List roundedCorners(
  Uint8List bytes, {
  double radiusPct = 8,
  bool shadow = true,
}) {
  if (radiusPct < 0 || radiusPct > 50) {
    throw const FormatException('درجة التدوير من 0 إلى 50%.');
  }
  final image = _decode(bytes).convert(numChannels: 4);
  final radius = (math.min(image.width, image.height) * radiusPct / 100)
      .round();
  // Cut the corners: pixels outside the rounded rect become transparent,
  // with a 1px anti-aliased edge.
  if (radius > 0) {
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final cx = x < radius
            ? radius
            : (x >= image.width - radius ? image.width - radius - 1 : x);
        final cy = y < radius
            ? radius
            : (y >= image.height - radius ? image.height - radius - 1 : y);
        if (cx == x && cy == y) continue;
        final dx = x - cx;
        final dy = y - cy;
        final dist = math.sqrt(dx * dx + dy * dy);
        if (dist > radius) {
          image.setPixelRgba(x, y, 0, 0, 0, 0);
        } else if (dist > radius - 1) {
          final p = image.getPixel(x, y);
          final alpha = ((radius - dist) * p.a).round().clamp(0, 255);
          image.setPixelRgba(x, y, p.r, p.g, p.b, alpha);
        }
      }
    }
  }
  if (!shadow) return img.encodePng(image);
  // Shadow: blurred black silhouette of the rounded shape, offset down.
  final pad = math.max(8, (math.min(image.width, image.height) * 0.04).round());
  final canvas = img.Image(
    width: image.width + pad * 2,
    height: image.height + pad * 2,
    numChannels: 4,
  );
  final silhouette = img.Image(
    width: canvas.width,
    height: canvas.height,
    numChannels: 4,
  );
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final a = image.getPixel(x, y).a;
      if (a > 0) {
        silhouette.setPixelRgba(x + pad, y + pad, 0, 0, 0, (a * 0.45).round());
      }
    }
  }
  final blurred = img.gaussianBlur(silhouette, radius: pad ~/ 2 + 1);
  img.compositeImage(canvas, blurred, dstY: pad ~/ 3);
  img.compositeImage(canvas, image, dstX: pad, dstY: pad);
  return img.encodePng(canvas);
}

/// Converts to jpg/png/webp/bmp. Re-encoding from raw pixels strips all
/// EXIF/metadata (location, camera, timestamps) — a privacy feature.
Uint8List convertFormat(
  Uint8List bytes, {
  required String format,
  int quality = 90,
}) {
  final image = _decode(bytes);
  // Drop any embedded metadata explicitly as well as by re-encoding.
  image.exif = img.ExifData();
  return switch (format.toLowerCase()) {
    'jpg' || 'jpeg' => img.encodeJpg(image, quality: quality.clamp(1, 100)),
    'png' => img.encodePng(image),
    'webp' => img.encodeWebP(
      image,
      lossless: false,
      quality: quality.clamp(1, 100),
    ),
    'bmp' => img.encodeBmp(image),
    _ => throw const FormatException(
      'الصيغة دي غير مدعومة. اختر JPG أو PNG أو WebP أو BMP.',
    ),
  };
}

/// Compresses (JPEG) until the result is at most [targetKb] kilobytes,
/// lowering quality first and then dimensions if needed. Returns the
/// smallest result found even if the target proves unreachable.
Uint8List compressToTarget(Uint8List bytes, {required int targetKb}) {
  if (targetKb < 5 || targetKb > 20000) {
    throw const FormatException('الحجم المستهدف من 5 إلى 20000 كيلوبايت.');
  }
  final targetBytes = targetKb * 1024;
  var image = _decode(bytes);
  var best = img.encodeJpg(image, quality: 92);
  if (best.length <= targetBytes) return best;
  // Quality ladder at full size.
  for (final q in [85, 75, 65, 55, 45, 35, 25]) {
    final out = img.encodeJpg(image, quality: q);
    if (out.length < best.length) best = out;
    if (out.length <= targetBytes) return out;
  }
  // Still too big: shrink dimensions progressively at moderate quality.
  for (var step = 0; step < 8; step++) {
    final w = math.max(16, (image.width * 0.8).round());
    if (w >= image.width) break;
    image = img.copyResize(
      image,
      width: w,
      interpolation: img.Interpolation.average,
    );
    final out = img.encodeJpg(image, quality: 70);
    if (out.length < best.length) best = out;
    if (out.length <= targetBytes) return out;
  }
  return best;
}

/// Keeps only pixels whose hue is near [hueDegrees] (0=red, 120=green,
/// 240=blue) in color; everything else becomes grayscale. [tolerance]
/// is the hue window in degrees (10–90); the edge fades smoothly.
Uint8List selectiveColor(
  Uint8List bytes, {
  required double hueDegrees,
  double tolerance = 35,
  String format = 'jpg',
  int quality = 92,
}) {
  if (tolerance < 10 || tolerance > 90) {
    throw const FormatException('قوة التحديد من 10 إلى 90 درجة.');
  }
  final image = _decode(bytes);
  final target = hueDegrees % 360;
  for (final p in image) {
    final r = p.r.toDouble().clamp(0, 255);
    final g = p.g.toDouble().clamp(0, 255);
    final b = p.b.toDouble().clamp(0, 255);
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;
    // Near-gray pixels have no meaningful hue: always desaturate.
    var keep = 0.0;
    if (delta > 24) {
      double hue;
      if (maxC == r) {
        hue = 60 * (((g - b) / delta) % 6);
      } else if (maxC == g) {
        hue = 60 * ((b - r) / delta + 2);
      } else {
        hue = 60 * ((r - g) / delta + 4);
      }
      hue = hue % 360;
      var diff = (hue - target).abs();
      if (diff > 180) diff = 360 - diff;
      if (diff <= tolerance) {
        keep = 1;
      } else if (diff <= tolerance + 20) {
        keep = 1 - (diff - tolerance) / 20;
      }
    }
    if (keep < 1) {
      final gray = 0.299 * r + 0.587 * g + 0.114 * b;
      p
        ..r = gray + (r - gray) * keep
        ..g = gray + (g - gray) * keep
        ..b = gray + (b - gray) * keep;
    }
  }
  return _encode(image, format, quality);
}

/// Keys: bytes, count (int). Returns {colors: [{r,g,b,hex,share}, ...]}.
Map<String, Object?> opExtractPalette(Map<String, Object?> a) {
  final colors = extractPalette(
    a['bytes']! as Uint8List,
    count: _i(a, 'count', 6),
  );
  return {
    'colors': [
      for (final c in colors)
        {'r': c.r, 'g': c.g, 'b': c.b, 'hex': c.hex, 'share': c.share},
    ],
  };
}

/// Keys: bytes, radiusPct (double), shadow (bool). Returns PNG bytes.
Uint8List opRoundedCorners(Map<String, Object?> a) => roundedCorners(
  a['bytes']! as Uint8List,
  radiusPct: _d(a, 'radiusPct', 8),
  shadow: a['shadow'] != false,
);

/// Keys: bytes, targetFormat (String), quality (int).
Uint8List opConvertFormat(Map<String, Object?> a) => convertFormat(
  a['bytes']! as Uint8List,
  format: (a['targetFormat'] as String?) ?? 'jpg',
  quality: _quality(a),
);

/// Keys: bytes, targetKb (int).
Uint8List opCompressToTarget(Map<String, Object?> a) => compressToTarget(
  a['bytes']! as Uint8List,
  targetKb: _i(a, 'targetKb', 200),
);

/// Keys: bytes, hue (double), tolerance (double), format, quality.
Uint8List opSelectiveColor(Map<String, Object?> a) => selectiveColor(
  a['bytes']! as Uint8List,
  hueDegrees: _d(a, 'hue', 0),
  tolerance: _d(a, 'tolerance', 35),
  format: _fmt(a),
  quality: _quality(a),
);

// ---------------------------------------------------------------------------
// v3 operations
// ---------------------------------------------------------------------------

/// How a sensitive region is hidden.
enum CensorMode { pixelate, blur }

/// Hides a rectangular region (fractions of the image, 0..1) with mosaic
/// pixelation or strong blur — for faces, plates, IDs and numbers.
/// [strength] 4..40 controls block size / blur radius.
Uint8List censorRegion(
  Uint8List bytes, {
  required double xFrac,
  required double yFrac,
  required double wFrac,
  required double hFrac,
  CensorMode mode = CensorMode.pixelate,
  int strength = 16,
  String format = 'jpg',
  int quality = 92,
}) {
  if (strength < 4 || strength > 40) {
    throw const FormatException('قوة الإخفاء من 4 إلى 40.');
  }
  final image = _decode(bytes);
  final x = (xFrac.clamp(0.0, 0.98) * image.width).round();
  final y = (yFrac.clamp(0.0, 0.98) * image.height).round();
  final w = math.min(
    image.width - x,
    math.max(8, (wFrac.clamp(0.02, 1.0) * image.width).round()),
  );
  final h = math.min(
    image.height - y,
    math.max(8, (hFrac.clamp(0.02, 1.0) * image.height).round()),
  );
  var region = img.copyCrop(image, x: x, y: y, width: w, height: h);
  region = switch (mode) {
    CensorMode.pixelate => img.copyResize(
      img.copyResize(
        region,
        width: math.max(1, w ~/ strength),
        height: math.max(1, h ~/ strength),
        interpolation: img.Interpolation.average,
      ),
      width: w,
      height: h,
      interpolation: img.Interpolation.nearest,
    ),
    CensorMode.blur => img.gaussianBlur(region, radius: strength),
  };
  img.compositeImage(image, region, dstX: x, dstY: y);
  return _encode(image, format, quality);
}

/// One-tap artistic effects.
enum ArtEffect { vignette, sharpen, duotone, glitch, grain }

extension ArtEffectX on ArtEffect {
  String get label => switch (this) {
    ArtEffect.vignette => 'فينييت سينمائي',
    ArtEffect.sharpen => 'حدّة إضافية',
    ArtEffect.duotone => 'ديوتون بلونين',
    ArtEffect.glitch => 'جليتش',
    ArtEffect.grain => 'حبيبات فيلم',
  };
}

/// Applies [effect] with [strength] 0..1.
Uint8List artEffect(
  Uint8List bytes, {
  required ArtEffect effect,
  double strength = 0.6,
  String format = 'jpg',
  int quality = 92,
}) {
  if (strength < 0 || strength > 1) {
    throw const FormatException('قوة التأثير من 0 إلى 1.');
  }
  var image = _decode(bytes);
  switch (effect) {
    case ArtEffect.vignette:
      final cx = image.width / 2;
      final cy = image.height / 2;
      final maxDist = math.sqrt(cx * cx + cy * cy);
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final dx = x - cx;
          final dy = y - cy;
          final d = math.sqrt(dx * dx + dy * dy) / maxDist; // 0..1
          final t = ((d - 0.45) / 0.55).clamp(0.0, 1.0);
          final factor = 1 - strength * 0.85 * t * t;
          if (factor < 1) {
            final p = image.getPixel(x, y);
            image.setPixelRgb(
              x,
              y,
              (p.r * factor).clamp(0, 255),
              (p.g * factor).clamp(0, 255),
              (p.b * factor).clamp(0, 255),
            );
          }
        }
      }
    case ArtEffect.sharpen:
      final k = 1 + strength * 2;
      image = img.convolution(
        image,
        filter: [0, -k, 0, -k, 1 + 4 * k, -k, 0, -k, 0],
      );
    case ArtEffect.duotone:
      // Map luminance between deep navy shadows and warm gold highlights.
      const shadow = (18, 16, 52);
      const highlight = (245, 200, 107);
      for (final p in image) {
        final lum =
            (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).clamp(0, 255) / 255;
        final t = math.pow(lum, 0.9).toDouble();
        final dr = shadow.$1 + (highlight.$1 - shadow.$1) * t;
        final dg = shadow.$2 + (highlight.$2 - shadow.$2) * t;
        final db = shadow.$3 + (highlight.$3 - shadow.$3) * t;
        // Blend with the original by strength.
        p
          ..r = (p.r + (dr - p.r) * strength).clamp(0, 255)
          ..g = (p.g + (dg - p.g) * strength).clamp(0, 255)
          ..b = (p.b + (db - p.b) * strength).clamp(0, 255);
      }
    case ArtEffect.glitch:
      final shift = math.max(2, (image.width * 0.012 * strength).round());
      final src = img.Image.from(image);
      for (var y = 0; y < image.height; y++) {
        // Deterministic pseudo-random row bands get extra shift.
        final band = ((y * 2654435761) >> 24) & 0xFF;
        final extra = band > 210 ? shift * 2 : 0;
        for (var x = 0; x < image.width; x++) {
          final xr = (x + shift + extra).clamp(0, image.width - 1);
          final xb = (x - shift).clamp(0, image.width - 1);
          final p = image.getPixel(x, y);
          p
            ..r = src.getPixel(xr, y).r
            ..b = src.getPixel(xb, y).b;
        }
      }
    case ArtEffect.grain:
      final random = math.Random(42);
      final amount = strength * 42;
      for (final p in image) {
        final n = (random.nextDouble() - 0.5) * 2 * amount;
        p
          ..r = (p.r + n).clamp(0, 255)
          ..g = (p.g + n).clamp(0, 255)
          ..b = (p.b + n).clamp(0, 255);
      }
  }
  return _encode(image, format, quality);
}

/// Splits the image into a [cols]x[rows] grid of equal tiles
/// (Instagram profile grid). Tiles are returned in reading order:
/// row by row from the top. Center-crops first so tiles are square-ish
/// when cols == rows... actually tiles keep the source aspect split.
List<Uint8List> gridSplit(
  Uint8List bytes, {
  int cols = 3,
  int rows = 3,
  String format = 'jpg',
  int quality = 92,
}) {
  if (cols < 1 || cols > 4 || rows < 1 || rows > 4 || cols * rows < 2) {
    throw const FormatException('الشبكة لازم تكون من قطعتين على الأقل.');
  }
  final image = _decode(bytes);
  final tileW = image.width ~/ cols;
  final tileH = image.height ~/ rows;
  if (tileW < 16 || tileH < 16) {
    throw const FormatException('الصورة صغيرة جدًا على التقسيم ده.');
  }
  return [
    for (var r = 0; r < rows; r++)
      for (var c = 0; c < cols; c++)
        _encode(
          img.copyCrop(
            image,
            x: c * tileW,
            y: r * tileH,
            width: c == cols - 1 ? image.width - c * tileW : tileW,
            height: r == rows - 1 ? image.height - r * tileH : tileH,
          ),
          format,
          quality,
        ),
  ];
}

/// Composites a logo image over the photo in one corner.
/// [corner]: bottomRight | bottomLeft | topRight | topLeft | center.
/// [sizePct] is logo width as % of photo width; [opacity] 0..1.
Uint8List watermarkImage(
  Uint8List bytes, {
  required Uint8List logoBytes,
  String corner = 'bottomRight',
  double sizePct = 22,
  double opacity = 0.85,
  String format = 'jpg',
  int quality = 92,
}) {
  if (sizePct < 5 || sizePct > 60) {
    throw const FormatException('حجم اللوجو من 5 إلى 60%.');
  }
  if (opacity <= 0 || opacity > 1) {
    throw const FormatException('الشفافية من 0 إلى 1.');
  }
  final image = _decode(bytes).convert(numChannels: 4);
  var logo = _decode(logoBytes).convert(numChannels: 4);
  final targetW = math.max(8, (image.width * sizePct / 100).round());
  logo = img.copyResize(
    logo,
    width: targetW,
    interpolation: img.Interpolation.average,
  );
  if (opacity < 1) {
    for (final p in logo) {
      p.a = (p.a * opacity).round().clamp(0, 255);
    }
  }
  final margin = math.max(8, (image.width * 0.03).round());
  final (x, y) = switch (corner) {
    'topRight' => (image.width - margin - logo.width, margin),
    'topLeft' => (margin, margin),
    'bottomLeft' => (margin, image.height - margin - logo.height),
    'center' => (
      (image.width - logo.width) ~/ 2,
      (image.height - logo.height) ~/ 2,
    ),
    _ => (
      image.width - margin - logo.width,
      image.height - margin - logo.height,
    ),
  };
  img.compositeImage(image, logo, dstX: x, dstY: y);
  return _encode(image, format, quality);
}

/// Automatic enhancement: percentile levels stretch (fixes washed-out or
/// too-dark photos) + gentle saturation/contrast + mild sharpening.
/// [strength] 0..1 blends the result with the original analysis.
Uint8List autoEnhance(
  Uint8List bytes, {
  double strength = 0.7,
  String format = 'jpg',
  int quality = 92,
}) {
  if (strength < 0 || strength > 1) {
    throw const FormatException('قوة التحسين من 0 إلى 1.');
  }
  var image = _decode(bytes);
  // Luminance histogram -> 1st/99th percentile black/white points.
  final hist = List<int>.filled(256, 0);
  var total = 0;
  for (final p in image) {
    final lum = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
    hist[lum]++;
    total++;
  }
  int percentile(double q) {
    final target = (total * q).round();
    var acc = 0;
    for (var i = 0; i < 256; i++) {
      acc += hist[i];
      if (acc >= target) return i;
    }
    return 255;
  }

  final lo = percentile(0.01);
  final hi = percentile(0.99);
  if (hi - lo >= 24) {
    final scale = 255 / (hi - lo);
    for (final p in image) {
      double stretch(num v) {
        final stretched = ((v - lo) * scale).clamp(0, 255).toDouble();
        return v + (stretched - v) * strength;
      }

      p
        ..r = stretch(p.r)
        ..g = stretch(p.g)
        ..b = stretch(p.b);
    }
  }
  image = img.adjustColor(
    image,
    saturation: 1 + 0.28 * strength,
    contrast: 1 + 0.08 * strength,
  );
  if (strength > 0.25) {
    image = img.convolution(
      image,
      filter: [0, -0.6, 0, -0.6, 3.4, -0.6, 0, -0.6, 0],
    );
  }
  return _encode(image, format, quality);
}

/// Mirror / kaleidoscope: reflects one half of the image onto the other.
/// [mode]: leftToRight | rightToLeft | topToBottom | bottomToTop.
Uint8List mirrorEffect(
  Uint8List bytes, {
  String mode = 'leftToRight',
  String format = 'jpg',
  int quality = 92,
}) {
  final image = _decode(bytes);
  final w = image.width;
  final h = image.height;
  final src = img.Image.from(image);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final (sx, sy) = switch (mode) {
        'rightToLeft' => (x < w / 2 ? w - 1 - x : x, y),
        'topToBottom' => (x, y >= h / 2 ? h - 1 - y : y),
        'bottomToTop' => (x, y < h / 2 ? h - 1 - y : y),
        _ => (x >= w / 2 ? w - 1 - x : x, y), // leftToRight
      };
      final p = src.getPixel(sx, sy);
      image.setPixelRgb(x, y, p.r, p.g, p.b);
    }
  }
  return _encode(image, format, quality);
}

/// Print-mode transform for a rendered PDF page: 'gray' | 'bw' | 'invert'.
/// 'bw' is a true 1-bit threshold (maximum ink saving).
Uint8List pagePrintMode(Uint8List bytes, {required String mode}) {
  var image = _decode(bytes);
  image = switch (mode) {
    'gray' => img.grayscale(image),
    'invert' => img.invert(image),
    'bw' => () {
      final gray = img.grayscale(image);
      for (final p in gray) {
        final v = p.r > 160 ? 255 : 0;
        p
          ..r = v
          ..g = v
          ..b = v;
      }
      return gray;
    }(),
    _ => throw const FormatException('وضع طباعة غير معروف.'),
  };
  return img.encodePng(image);
}

// compute() wrappers for the v3 operations.

/// Keys: bytes, xFrac/yFrac/wFrac/hFrac, mode (CensorMode index),
/// strength, format, quality.
Uint8List opCensorRegion(Map<String, Object?> a) => censorRegion(
  a['bytes']! as Uint8List,
  xFrac: _d(a, 'xFrac', 0.25),
  yFrac: _d(a, 'yFrac', 0.25),
  wFrac: _d(a, 'wFrac', 0.5),
  hFrac: _d(a, 'hFrac', 0.5),
  mode: CensorMode.values[_i(a, 'mode', 0)],
  strength: _i(a, 'strength', 16),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, effect (ArtEffect index), strength, format, quality.
Uint8List opArtEffect(Map<String, Object?> a) => artEffect(
  a['bytes']! as Uint8List,
  effect: ArtEffect.values[_i(a, 'effect', 0)],
  strength: _d(a, 'strength', 0.6),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, cols, rows, format, quality. Returns list of tile bytes.
List<Uint8List> opGridSplit(Map<String, Object?> a) => gridSplit(
  a['bytes']! as Uint8List,
  cols: _i(a, 'cols', 3),
  rows: _i(a, 'rows', 3),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, logoBytes, corner, sizePct, opacity, format, quality.
Uint8List opWatermarkImage(Map<String, Object?> a) => watermarkImage(
  a['bytes']! as Uint8List,
  logoBytes: a['logoBytes']! as Uint8List,
  corner: (a['corner'] as String?) ?? 'bottomRight',
  sizePct: _d(a, 'sizePct', 22),
  opacity: _d(a, 'opacity', 0.85),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, strength, format, quality.
Uint8List opAutoEnhance(Map<String, Object?> a) => autoEnhance(
  a['bytes']! as Uint8List,
  strength: _d(a, 'strength', 0.7),
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, mode, format, quality.
Uint8List opMirrorEffect(Map<String, Object?> a) => mirrorEffect(
  a['bytes']! as Uint8List,
  mode: (a['mode'] as String?) ?? 'leftToRight',
  format: _fmt(a),
  quality: _quality(a),
);

/// Keys: bytes, mode. Returns PNG bytes.
Uint8List opPagePrintMode(Map<String, Object?> a) => pagePrintMode(
  a['bytes']! as Uint8List,
  mode: (a['mode'] as String?) ?? 'gray',
);
