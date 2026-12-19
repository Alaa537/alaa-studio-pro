import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import 'smart_logic.dart';
import 'smart_service.dart';

/// Smart naming (v5 part 4, tool 4) — integration contract for
/// ResultScreen (owned by another team; not modified here):
///
/// ```dart
/// SmartNameSuggestion(
///   pdfPath: widget.outputPath,
///   onRenamed: (newPath) => setState(() => _path = newPath),
/// )
/// ```
///
/// It reads the first meaningful text line of the PDF, shows it as a
/// one-tap rename suggestion («تسمية ذكية: …»), and renames the file
/// in place via [renamePdfSmart]. Renders nothing while loading or
/// when the document has no usable text (scanned images), so it is
/// safe to drop into ResultScreen unconditionally for kind == pdf.
class SmartNameSuggestion extends StatefulWidget {
  const SmartNameSuggestion({
    super.key,
    required this.pdfPath,
    this.onRenamed,
  });

  final String pdfPath;

  /// Called with the new path after a successful rename.
  final ValueChanged<String>? onRenamed;

  @override
  State<SmartNameSuggestion> createState() => _SmartNameSuggestionState();
}

class _SmartNameSuggestionState extends State<SmartNameSuggestion> {
  String? _suggestion;
  bool _busy = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final name = await SmartPdfService.instance.suggestName(widget.pdfPath);
    if (!mounted) return;
    final current = widget.pdfPath.split('/').last.replaceAll(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    if (name.isEmpty || name == current) return;
    setState(() => _suggestion = name);
  }

  Future<void> _apply() async {
    final suggestion = _suggestion;
    if (suggestion == null || _busy) return;
    setState(() => _busy = true);
    try {
      final newPath = await renamePdfSmart(widget.pdfPath, suggestion);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = true;
      });
      widget.onRenamed?.call(newPath);
      showSnack(context, 'تمت إعادة التسمية: $suggestion');
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e, 'إعادة التسمية');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestion = _suggestion;
    if (suggestion == null || _done) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OutlinedButton.icon(
        onPressed: _busy ? null : _apply,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome_rounded),
        label: Text(
          'تسمية ذكية: $suggestion',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// Renames [pdfPath] in its own folder to the sanitized [newBaseName]
/// (extension preserved, numeric suffix on collision). Returns the
/// new path. Pure file operation — callers re-register the output.
Future<String> renamePdfSmart(String pdfPath, String newBaseName) async {
  final clean = sanitizeFileName(newBaseName);
  if (clean.isEmpty) {
    throw const FormatException('الاسم المقترح فاضي.');
  }
  final file = File(pdfPath);
  final dir = file.parent.path;
  final dot = pdfPath.lastIndexOf('.');
  final ext = dot > pdfPath.lastIndexOf('/') ? pdfPath.substring(dot) : '.pdf';
  var target = File('$dir/$clean$ext');
  var i = 1;
  while (await target.exists() && target.path != pdfPath) {
    target = File('$dir/${clean}_$i$ext');
    i++;
  }
  if (target.path == pdfPath) return pdfPath;
  final renamed = await file.rename(target.path);
  return renamed.path;
}
