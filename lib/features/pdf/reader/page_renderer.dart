import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/native_bridge.dart';
import 'reader_state.dart';

/// Renders PDF pages to image bytes with an LRU cache (8 pages) and
/// neighbor prefetch. Uses NativeBridge.renderPdfPageBytes (added by the
/// native team); if that call is unavailable/fails it falls back to the
/// older renderPdfPage-to-temp-PNG route, so the reader works either way.
class PageRenderer extends ChangeNotifier {
  PageRenderer(this.pdfPath, {this.widthPx = 1500, int cacheSize = 8})
    : _cache = LruCache<int, Uint8List>(cacheSize);

  final String pdfPath;

  /// Render width; height follows the page aspect. 1500px stays crisp at
  /// ~2.5x zoom on phones while keeping memory sane (8 pages cached).
  final int widthPx;

  final LruCache<int, Uint8List> _cache;
  final Map<int, Future<Uint8List?>> _inFlight = {};
  final Map<int, double> _aspects = {};

  /// Fallback aspect (A4 portrait) until a page has been rendered once.
  static const double defaultAspect = 210 / 297;

  double aspectOf(int page) => _aspects[page] ?? defaultAspect;

  Uint8List? cached(int page) => _cache.peek(page);

  /// Returns page image bytes, or null when rendering failed (the UI shows
  /// a per-page error placeholder with retry).
  Future<Uint8List?> page(int index) {
    final hit = _cache.get(index);
    if (hit != null) return Future.value(hit);
    return _inFlight.putIfAbsent(index, () async {
      try {
        final bytes = await _render(index);
        if (bytes != null) {
          _cache.put(index, bytes);
          unawaited(_learnAspect(index, bytes));
        }
        return bytes;
      } finally {
        _inFlight.remove(index);
      }
    });
  }

  /// Warms the cache for pages around [center] (fire and forget).
  void prefetchAround(int center, int pageCount, {int radius = 2}) {
    for (var d = 1; d <= radius; d++) {
      for (final i in [center + d, center - d]) {
        if (i >= 0 && i < pageCount && !_cache.contains(i)) {
          unawaited(page(i));
        }
      }
    }
  }

  void evict(int index) {
    // Force a re-render on next request (retry after an error).
    _inFlight.remove(index);
    notifyListeners();
  }

  @override
  void dispose() {
    _cache.clear();
    super.dispose();
  }

  Future<Uint8List?> _render(int index) async {
    try {
      final bytes = await NativeBridge.renderPdfPageBytes(
        pdfPath: pdfPath,
        pageIndex: index,
        widthPx: widthPx,
        format: 'png',
      );
      if (bytes != null && bytes.isNotEmpty) return bytes;
    } catch (_) {
      // Bytes API not landed yet / native error: use the file route.
    }
    try {
      final tmp = await getTemporaryDirectory();
      final out =
          '${tmp.path}/reader_${pdfPath.hashCode.abs()}_${index}_$widthPx.png';
      await NativeBridge.renderPdfPage(
        pdfPath: pdfPath,
        pageIndex: index,
        outPath: out,
        widthPx: widthPx,
      );
      final file = File(out);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _learnAspect(int index, Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      if (image.height > 0) {
        final aspect = image.width / image.height;
        if (_aspects[index] != aspect) {
          _aspects[index] = aspect;
          notifyListeners();
        }
      }
      image.dispose();
      codec.dispose();
    } catch (_) {
      // Aspect stays at the A4 default; placeholder just letterboxes.
    }
  }
}
