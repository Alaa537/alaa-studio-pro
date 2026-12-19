import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'app_state.dart';

/// A picked file guaranteed to have a real local [path] we can hand to
/// FFmpeg / Syncfusion / the image engine.
class PickedFile {
  const PickedFile(this.path, this.name, this.sizeBytes);
  final String path;
  final String name;
  final int sizeBytes;
  File get file => File(path);
}

Future<PickedFile?> _toPicked(PlatformFile f) async {
  final path = f.path;
  if (path == null) return null;
  final size = f.lengthSync() ?? await File(path).length();
  return PickedFile(path, f.name, size);
}

/// Picks one file. [extensions] like ['pdf'] filters by extension.
Future<PickedFile?> pickOne({
  FileType type = FileType.any,
  List<String>? extensions,
  String? title,
}) async {
  final f = await FilePicker.pickFile(
    type: extensions != null ? FileType.custom : type,
    allowedExtensions: extensions,
    dialogTitle: title,
  );
  if (f == null) return null;
  return _toPicked(f);
}

/// Picks several files at once.
Future<List<PickedFile>> pickMany({
  FileType type = FileType.any,
  List<String>? extensions,
  String? title,
}) async {
  final files = await FilePicker.pickFiles(
    type: extensions != null ? FileType.custom : type,
    allowedExtensions: extensions,
    dialogTitle: title,
  );
  final out = <PickedFile>[];
  for (final f in files) {
    final p = await _toPicked(f);
    if (p != null) out.add(p);
  }
  return out;
}

/// Picks an image from gallery or camera.
Future<PickedFile?> pickImage({bool camera = false}) async {
  final picker = ImagePicker();
  final x = await picker.pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
  );
  if (x == null) return null;
  final len = await x.length();
  return PickedFile(x.path, x.name, len);
}

Future<List<PickedFile>> pickImages() async {
  final picker = ImagePicker();
  final xs = await picker.pickMultiImage();
  final out = <PickedFile>[];
  for (final x in xs) {
    out.add(PickedFile(x.path, x.name, await x.length()));
  }
  return out;
}

/// Shares a produced file through the Android share sheet.
Future<void> shareFile(String path, {String? text}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(path)],
      text: text ?? 'تم إنشاؤه بـ Alaa Studio Pro ✨',
      subject: 'Alaa Studio Pro',
    ),
  );
}

/// "Save as" through the system file dialog. Only for reasonably sized
/// files because the bytes cross the platform channel in one piece.
Future<bool> saveAs(String sourcePath, String fileName, String mime) async {
  final bytes = await File(sourcePath).readAsBytes();
  final uri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: Uint8List.fromList(bytes),
    mimeType: mime,
    dialogTitle: 'حفظ باسم',
  );
  return uri != null;
}

String mimeFor(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'pdf' => 'application/pdf',
    'mp4' => 'video/mp4',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'bmp' => 'image/bmp',
    'gif' => 'image/gif',
    'txt' => 'text/plain',
    _ => 'application/octet-stream',
  };
}

String kindForPath(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'pdf' => 'pdf',
    'mp4' || 'mov' || 'mkv' || 'webm' || 'gif' => 'video',
    'jpg' || 'jpeg' || 'png' || 'webp' || 'bmp' => 'image',
    'mp3' || 'wav' || 'm4a' || 'aac' || 'ogg' => 'audio',
    _ => 'text',
  };
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? const Color(0xFF5A1F2B) : null,
      duration: Duration(seconds: error ? 5 : 3),
    ),
  );
}

/// Standard Arabic error reporting for every operation.
void showError(BuildContext context, Object e, String action) {
  showSnack(
    context,
    'حصلت مشكلة أثناء $action. جرّب تاني أو اختر ملف تاني.',
    error: true,
  );
  debugPrint('[$action] $e');
}

/// Success sheet after producing a file: share / save-as / done.
Future<void> showResultSheet(
  BuildContext context,
  OutputRecord rec, {
  String title = 'تم بنجاح 🎉',
}) async {
  AppState.instance.success();
  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(ctx).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '${rec.name}\n${formatBytes(rec.sizeBytes)} • محفوظ في مكتبتي',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await shareFile(rec.path);
                } catch (e) {
                  if (context.mounted) showError(context, e, 'المشاركة');
                }
              },
              icon: const Icon(Icons.share_rounded),
              label: const Text('مشاركة'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final ok = await saveAs(
                    rec.path,
                    rec.name,
                    mimeFor(rec.path),
                  );
                  if (ok && context.mounted) {
                    showSnack(context, 'تم الحفظ في المكان اللي اخترته ✅');
                  }
                } catch (e) {
                  if (context.mounted) showError(context, e, 'الحفظ');
                }
              },
              icon: const Icon(Icons.save_alt_rounded),
              label: const Text('حفظ باسم في مكان آخر'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تمام، إغلاق'),
            ),
          ],
        ),
      ),
    ),
  );
}
