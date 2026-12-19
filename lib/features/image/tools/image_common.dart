import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Offset;

import '../image_ops.dart';

/// Shared types/helpers for the 22 image tools (v4 migration): session
/// commit callback, home-screen presets, the downscaled preview proxy,
/// undo/redo history and watermark corner geometry. Job execution lives
/// in image_job.dart; processing itself is untouched image_ops.dart.

/// Called after a single-image tool succeeds so the studio session can
/// adopt [outputPath] as its current image (chaining edits + undo).
/// [inputPath] is the file the tool actually processed; when it differs
/// from the session file, the session resets its "before" image to it.
typedef ImageSessionCommit = void Function(String outputPath, String inputPath);

/// Ready-made templates the home screen can deep-link into.
///
/// Coordinator integration: `ImageScreen(preset: ImageToolPreset.emailSmall,
/// presetNonce: n)` (bump [presetNonce] per tap, like focusNonce) opens the
/// «ضغط لحجم معين» tool (img_target_size) with the «للإيميل (حجم صغير)»
/// preset applied: target 200KB, ready to run.
enum ImageToolPreset {
  /// «للإيميل (حجم صغير)» — compress to at most 200KB.
  emailSmall,
}

extension ImageToolPresetX on ImageToolPreset {
  String get label => switch (this) {
    ImageToolPreset.emailSmall => 'للإيميل (حجم صغير)',
  };

  /// Catalog tool this preset opens.
  String get toolId => switch (this) {
    ImageToolPreset.emailSmall => 'img_target_size',
  };

  /// Target size for the email preset, in kilobytes.
  int get targetKb => switch (this) {
    ImageToolPreset.emailSmall => 200,
  };
}

/// A downscaled copy of an image for live previews. [scale] is
/// proxyPixels / fullPixels (<= 1); multiply full-resolution parameters
/// (frame thickness, stroke width…) by it for preview rendering.
typedef ProxyImage = ({Uint8List bytes, int width, int height, double scale});

const int kProxyMaxDimension = 720;

final Map<String, ProxyImage> _proxyCache = {};
final Map<String, Uint8List> _bytesCache = {};

Future<String> _cacheKey(String path) async {
  try {
    final stat = await File(path).stat();
    return '$path|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
  } catch (_) {
    return path;
  }
}

/// Full bytes of [path], cached (last few files only).
Future<Uint8List> imageBytes(String path) async {
  final key = await _cacheKey(path);
  final hit = _bytesCache.remove(key);
  if (hit != null) {
    _bytesCache[key] = hit;
    return hit;
  }
  final bytes = await File(path).readAsBytes();
  _bytesCache[key] = bytes;
  while (_bytesCache.length > 3) {
    _bytesCache.remove(_bytesCache.keys.first);
  }
  return bytes;
}

/// Proxy (max [kProxyMaxDimension]px) of the image at [path], cached.
/// The final tool run always re-processes the full-resolution original.
Future<ProxyImage> imageProxy(String path) async {
  final key = await _cacheKey(path);
  final hit = _proxyCache.remove(key);
  if (hit != null) {
    _proxyCache[key] = hit;
    return hit;
  }
  final bytes = await imageBytes(path);
  final size = await compute(opImageSize, {'bytes': bytes});
  final w = size['width']! as int;
  final h = size['height']! as int;
  final longest = math.max(w, h);
  final scale = longest <= kProxyMaxDimension
      ? 1.0
      : kProxyMaxDimension / longest;
  final proxy = scale >= 1
      ? (bytes: bytes, width: w, height: h, scale: 1.0)
      : (
          bytes: await compute(opResize, {
            'bytes': bytes,
            'scalePercent': scale * 100,
            'format': 'jpg',
            'quality': 82,
          }),
          width: math.max(1, (w * scale).round()),
          height: math.max(1, (h * scale).round()),
          scale: scale,
        );
  _proxyCache[key] = proxy;
  while (_proxyCache.length > 6) {
    _proxyCache.remove(_proxyCache.keys.first);
  }
  return proxy;
}

/// File extension guessed from magic bytes (for session temp files).
String sniffImageExt(Uint8List bytes) {
  bool starts(List<int> magic) =>
      bytes.length >= magic.length &&
      List.generate(magic.length, (i) => bytes[i] == magic[i]).every((e) => e);
  if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (starts(const [0x47, 0x49, 0x46])) return 'gif';
  if (starts(const [0x42, 0x4D])) return 'bmp';
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'webp';
  }
  return 'jpg';
}

/// Watermark corner keys understood by image_ops.watermarkImage.
const List<String> kWatermarkCorners = [
  'bottomRight',
  'bottomLeft',
  'topRight',
  'topLeft',
  'center',
];

/// Normalized center (0..1) where a logo of width [sizePct]% of the photo
/// sits for [corner], mirroring image_ops' 3% margin. [logoAspect] is
/// logo width / height; the vertical center is approximate without the
/// photo aspect, which is fine for the drag overlay.
Offset watermarkCornerCenter(
  String corner, {
  required double sizePct,
  double logoAspect = 1,
  double photoAspect = 1,
}) {
  final halfW = sizePct / 200;
  final halfH = (sizePct / 100) / logoAspect * photoAspect / 2;
  const margin = 0.03;
  return switch (corner) {
    'topRight' => Offset(1 - margin - halfW, margin + halfH),
    'topLeft' => Offset(margin + halfW, margin + halfH),
    'bottomLeft' => Offset(margin + halfW, 1 - margin - halfH),
    'center' => const Offset(0.5, 0.5),
    _ => Offset(1 - margin - halfW, 1 - margin - halfH),
  };
}

/// Snaps a dragged logo center to the nearest corner image_ops supports.
String nearestWatermarkCorner(
  Offset center, {
  required double sizePct,
  double logoAspect = 1,
  double photoAspect = 1,
}) {
  var best = 'bottomRight';
  var bestDist = double.infinity;
  for (final corner in kWatermarkCorners) {
    final c = watermarkCornerCenter(
      corner,
      sizePct: sizePct,
      logoAspect: logoAspect,
      photoAspect: photoAspect,
    );
    final d = (c - center).distanceSquared;
    if (d < bestDist) {
      bestDist = d;
      best = corner;
    }
  }
  return best;
}

/// Multi-step undo/redo over image snapshots (bytes + dimensions).
class ImageHistory {
  ImageHistory({this.capacity = 10});

  final int capacity;
  final List<({Uint8List bytes, int width, int height})> _undo = [];
  final List<({Uint8List bytes, int width, int height})> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoDepth => _undo.length;

  void clear() {
    _undo.clear();
    _redo.clear();
  }

  /// Records [previous] before adopting a new current image.
  void pushUndo(({Uint8List bytes, int width, int height}) previous) {
    _undo.add(previous);
    if (_undo.length > capacity) _undo.removeAt(0);
    _redo.clear();
  }

  ({Uint8List bytes, int width, int height})? undo(
    ({Uint8List bytes, int width, int height}) current,
  ) {
    if (_undo.isEmpty) return null;
    _redo.add(current);
    return _undo.removeLast();
  }

  ({Uint8List bytes, int width, int height})? redo(
    ({Uint8List bytes, int width, int height}) current,
  ) {
    if (_redo.isEmpty) return null;
    _undo.add(current);
    if (_undo.length > capacity) _undo.removeAt(0);
    return _redo.removeLast();
  }
}
