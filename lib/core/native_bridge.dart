import 'package:flutter/services.dart';

/// Thin wrapper over the Kotlin side (MainActivity):
/// - renders PDF pages with Android's built-in PdfRenderer (offline),
/// - opens external links (Telegram) in the user's browser/app,
/// - returns files shared/opened into the app via VIEW/SEND intents.
class NativeBridge {
  static const _channel = MethodChannel('com.alaadev.studiopro/native');

  /// Renders one PDF page to a PNG file at [outPath]. Returns page count.
  /// Throws PlatformException with code 'password' for protected files.
  static Future<int> renderPdfPage({
    required String pdfPath,
    required int pageIndex,
    required String outPath,
    int widthPx = 1240,
  }) async {
    final count = await _channel.invokeMethod<int>('renderPdfPage', {
      'path': pdfPath,
      'page': pageIndex,
      'out': outPath,
      'width': widthPx,
    });
    return count ?? 0;
  }

  static Future<int> pdfPageCount(String pdfPath) async {
    final count = await _channel.invokeMethod<int>('pdfPageCount', {
      'path': pdfPath,
    });
    return count ?? 0;
  }

  static Future<bool> openExternal(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } on Exception {
      return false;
    }
  }

  /// If the app was launched by opening/sharing a file into it, returns
  /// {'path': localCopyPath, 'mime': mimeType, 'name': displayName}.
  static Future<Map<String, String>?> consumeSharedFile() async {
    try {
      final res = await _channel.invokeMapMethod<String, String>(
        'consumeSharedFile',
      );
      if (res == null || (res['path'] ?? '').isEmpty) return null;
      return res;
    } on Exception {
      return null;
    }
  }
}
