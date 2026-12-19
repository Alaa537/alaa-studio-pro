import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/native_bridge.dart';
import '../../../core/player/pro_player.dart';
import '../../../core/widgets.dart';
import '../../editor/edit_studio_screen.dart';
import '../../pdf/pdf_viewer_screen.dart';

/// Thumbnail for a produced/picked file: real image, rendered first PDF
/// page (cached in temp), or a gradient kind tile for video/audio/text.
class FileThumb extends StatelessWidget {
  const FileThumb({
    super.key,
    required this.path,
    required this.kind,
    this.size = 56,
    this.radius = 14,
  });
  final String path;
  final String kind; // pdf | video | image | audio | text
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final clip = BorderRadius.circular(radius);
    if (kind == 'image' && File(path).existsSync()) {
      return ClipRRect(
        borderRadius: clip,
        child: Image.file(
          File(path),
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, _, _) => _tile(),
        ),
      );
    }
    if (kind == 'pdf') {
      return FutureBuilder<String?>(
        future: _pdfThumb(path),
        builder: (context, snap) {
          final thumb = snap.data;
          if (thumb == null) return _tile();
          return ClipRRect(
            borderRadius: clip,
            child: Image.file(
              File(thumb),
              width: size,
              height: size,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              cacheWidth: (size * 3).round(),
              errorBuilder: (_, _, _) => _tile(),
            ),
          );
        },
      );
    }
    return _tile();
  }

  Widget _tile() {
    final tab = switch (kind) {
      'pdf' => StudioTab.pdf,
      'video' || 'audio' => StudioTab.video,
      _ => StudioTab.image,
    };
    final icon = switch (kind) {
      'pdf' => Icons.picture_as_pdf_rounded,
      'video' => Icons.play_arrow_rounded,
      'audio' => Icons.audiotrack_rounded,
      'image' => Icons.image_rounded,
      _ => Icons.text_snippet_rounded,
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: studioGradient(tab),
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.46),
    );
  }

  static final Map<String, Future<String?>> _cache = {};

  static Future<String?> _pdfThumb(String path) {
    return _cache.putIfAbsent(path, () async {
      try {
        final tmp = await getTemporaryDirectory();
        final out = '${tmp.path}/thumb_${path.hashCode.abs()}.png';
        if (await File(out).exists()) return out;
        await NativeBridge.renderPdfPage(
          pdfPath: path,
          pageIndex: 0,
          outPath: out,
          widthPx: 360,
        );
        return await File(out).exists() ? out : null;
      } catch (_) {
        return null;
      }
    });
  }
}

/// Opens a file with the right in-app surface: PDF reader, ProPlayer for
/// video/audio, image preview, text sheet.
void openMediaFile(
  BuildContext context, {
  required String path,
  required String name,
  required String kind,
}) {
  switch (kind) {
    case 'pdf':
      Navigator.push(
        context,
        fadeThroughRoute(PdfViewerScreen(path: path, name: name)),
      );
    case 'video' || 'audio':
      Navigator.push(
        context,
        fadeThroughRoute(
          Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: ProPlayer(
                  path,
                  isAudio: kind == 'audio',
                  autoPlay: true,
                  onEditRequested: kind == 'video'
                      ? (p) => Navigator.push(
                            context,
                            fadeThroughRoute(EditStudioScreen(p)),
                          )
                      : null,
                ),
              ),
            ),
          ),
        ),
      );
    case 'image':
      showImagePreview(context, path: path, name: name);
    default:
      _showText(context, path, name);
  }
}

void showImagePreview(
  BuildContext context, {
  required String path,
  required String name,
}) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InteractiveViewer(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Image.file(File(path), fit: BoxFit.contain),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(ctx).textTheme.titleSmall,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    try {
                      await shareFile(path);
                    } catch (e) {
                      if (context.mounted) showError(context, e, 'المشاركة');
                    }
                  },
                  icon: const Icon(Icons.share_rounded, size: 19),
                  label: const Text('مشاركة'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> _showText(BuildContext context, String path, String name) async {
  String content;
  try {
    content = await File(path).readAsString();
  } catch (_) {
    content = 'تعذر قراءة الملف.';
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(name, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: SelectableText(content),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
