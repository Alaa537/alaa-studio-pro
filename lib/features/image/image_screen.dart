import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'image_ops.dart';
import 'tools/image_job.dart';
import 'tools/image_tools_registry.dart';
import 'tools/studio_widgets.dart';

export 'tools/image_common.dart' show ImageToolPreset, ImageToolPresetX;

/// Image Studio (v4): session screen (current image, multi-step
/// undo/redo, before/after slider); the 22 tools are ToolScaffold
/// screens (tools/) opened on top, single-image results adopted back
/// so edits chain like v3. Coordinator: `preset:
/// ImageToolPreset.emailSmall` + fresh [presetNonce] opens the
/// «للإيميل (حجم صغير)» template (img_target_size at 200KB).
class ImageScreen extends StatefulWidget {
  const ImageScreen({
    super.key,
    this.focusTool,
    this.focusNonce = 0,
    this.incomingFile,
    this.incomingNonce = 0,
    this.preset,
    this.presetNonce = 0,
  });

  final String? focusTool; // catalog tool to open on focusNonce change
  final int focusNonce;
  final String? incomingFile; // shared-in image path
  final int incomingNonce;
  final ImageToolPreset? preset; // optional ready-made template
  final int presetNonce;

  @override
  State<ImageScreen> createState() => _ImageScreenState();
}

class _ImageScreenState extends State<ImageScreen> {
  Uint8List? _original;
  StudioSnapshot? _current;
  String? _sourceName;
  final ImageHistory _history = ImageHistory();
  bool _busy = false;

  String? _sessionFilePath; // temp file materializing _current
  Uint8List? _sessionFileFor; // bytes it was written from (identity)
  String _format = 'jpg'; // export card options (v3 studio-wide choice)
  double _quality = 92;

  bool get _hasImage => _current != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _handleExternal(
        incoming: widget.incomingFile,
        focusTool: widget.focusTool,
        preset: widget.preset,
      ),
    );
  }

  @override
  void didUpdateWidget(ImageScreen old) {
    super.didUpdateWidget(old);
    final incomingChanged =
        widget.incomingNonce != old.incomingNonce &&
        widget.incomingFile != null;
    final focusChanged =
        widget.focusNonce != old.focusNonce && widget.focusTool != null;
    final presetChanged =
        widget.presetNonce != old.presetNonce && widget.preset != null;
    if (!incomingChanged && !focusChanged && !presetChanged) return;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _handleExternal(
        incoming: incomingChanged ? widget.incomingFile : null,
        focusTool: focusChanged ? widget.focusTool : null,
        preset: presetChanged ? widget.preset : null,
      ),
    );
  }

  Future<void> _handleExternal({
    String? incoming,
    String? focusTool,
    ImageToolPreset? preset,
  }) async {
    if (!mounted) return;
    if (incoming != null) {
      final file = File(incoming);
      if (await file.exists()) {
        await _loadFile(
          PickedFile(incoming, incoming.split('/').last, await file.length()),
        );
      }
    }
    if (!mounted) return;
    if (preset != null) {
      await _openToolById(preset.toolId, preset: preset);
    } else if (focusTool != null && isImageToolId(focusTool)) {
      await _openToolById(focusTool);
    }
  }

  // Session loading / history

  Future<StudioSnapshot> _snapshot(Uint8List bytes) async {
    final size = await compute(opImageSize, {'bytes': bytes});
    return (
      bytes: bytes,
      width: size['width']! as int,
      height: size['height']! as int,
    );
  }

  Future<void> _loadFile(PickedFile file) async {
    setState(() => _busy = true);
    try {
      final bytes = await file.file.readAsBytes();
      final snapshot = await _snapshot(bytes);
      if (!mounted) return;
      setState(() {
        _original = bytes;
        _current = snapshot;
        _sourceName = file.name;
        _history.clear();
        _sessionFilePath = file.path;
        _sessionFileFor = bytes;
      });
    } catch (e) {
      if (mounted) {
        showSnack(context, imageErrorText(e, 'فتح الصورة'), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick({required bool camera}) async {
    try {
      final file = await pickImage(camera: camera);
      if (file != null) await _loadFile(file);
    } catch (e) {
      if (mounted) {
        showSnack(context, imageErrorText(e, 'اختيار الصورة'), error: true);
      }
    }
  }

  /// Adopts a finished tool result as the session's current image.
  Future<void> _commitFromTool(String outputPath, String inputPath) async {
    try {
      final outBytes = await File(outputPath).readAsBytes();
      final snapshot = await _snapshot(outBytes);
      Uint8List? newOriginal;
      if (_current != null && inputPath != _sessionFilePath) {
        // Tool worked on a different image than the session's: that
        // image becomes the new "before".
        newOriginal = await File(inputPath).readAsBytes();
      }
      if (!mounted) return;
      setState(() {
        if (_current != null) _history.pushUndo(_current!);
        _current = snapshot;
        _original = newOriginal ?? _original ?? outBytes;
        _sourceName = outputPath.split('/').last;
        _sessionFilePath = outputPath;
        _sessionFileFor = outBytes;
      });
    } catch (e) {
      debugPrint('[ImageScreen] commit: $e');
    }
  }

  void _undo() {
    final current = _current;
    if (current == null) return;
    final prev = _history.undo(current);
    if (prev == null) return;
    AppState.instance.tap();
    setState(() {
      _current = prev;
      _sessionFileFor = null;
    });
  }

  void _redo() {
    final current = _current;
    if (current == null) return;
    final next = _history.redo(current);
    if (next == null) return;
    AppState.instance.tap();
    setState(() {
      _current = next;
      _sessionFileFor = null;
    });
  }

  /// Materializes the current image as a file tool screens can open.
  Future<List<PickedFile>> _sessionFiles() async {
    final current = _current;
    if (current == null) return const [];
    if (_sessionFilePath != null &&
        identical(_sessionFileFor, current.bytes) &&
        await File(_sessionFilePath!).exists()) {
      return [
        PickedFile(
          _sessionFilePath!,
          _sourceName ?? 'الصورة الحالية',
          current.bytes.length,
        ),
      ];
    }
    final tmp = await getTemporaryDirectory();
    final file = File(
      '${tmp.path}/image_session_${DateTime.now().millisecondsSinceEpoch}'
      '.${sniffImageExt(current.bytes)}',
    );
    await file.writeAsBytes(current.bytes, flush: true);
    _sessionFilePath = file.path;
    _sessionFileFor = current.bytes;
    return [
      PickedFile(
        file.path,
        _sourceName ?? 'الصورة الحالية',
        current.bytes.length,
      ),
    ];
  }

  Future<void> _openToolById(String id, {ImageToolPreset? preset}) async {
    final initial = await _sessionFiles();
    if (!mounted) return;
    final page = buildImageTool(
      id,
      initialFiles: initial,
      onCommit: _commitFromTool,
      preset: preset,
    );
    if (page == null) return;
    AppState.instance.tap();
    await Navigator.of(context).push(fadeThroughRoute(page));
  }

  Future<void> _save() async {
    final current = _current;
    if (current == null || _busy) return;
    final format = _format;
    final quality = _quality.round();
    await runImageJob(
      context,
      toolId: 'img_resize',
      markToolUsed: false,
      title: 'حفظ الصورة',
      resultTitle: 'تم حفظ الصورة',
      originalSizeBytes: current.bytes.length,
      runner: (ctx) => runOpToFile(
        ctx,
        op: opApplyFilter,
        args: {
          'bytes': current.bytes,
          'filter': ImageFilter.none.index,
          'format': format,
          'quality': quality,
        },
        prefix: 'image',
        ext: format,
        stage: 'جارٍ حفظ الصورة…',
      ),
    );
  }

  // Build

  @override
  Widget build(BuildContext context) {
    final tools = toolsOf(StudioTab.image);
    final step = !_hasImage ? 0 : (_history.canUndo ? 2 : 1);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LuxuryBackground(
      accent: studioGradient(StudioTab.image),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 110),
        children: [
          const SectionTitle(
            title: 'استوديو الصور',
            subtitle: 'فلاتر، قص، كتابة، رسم وكولاج — كله على جهازك',
          ),
          const SizedBox(height: 18),
          StepHeader(step: step),
          const SizedBox(height: 20),
          if (!_hasImage) ...[
            EmptyState(
              icon: Icons.photo_library_rounded,
              title: 'اختار صورة وابدأ التعديل',
              subtitle: 'من المعرض أو صوّر واحدة جديدة بالكاميرا',
              actionLabel: 'اختيار من المعرض',
              colors: studioGradient(StudioTab.image),
              onAction: _busy ? null : () => _pick(camera: false),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(camera: true),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('تصوير بالكاميرا'),
            ),
          ] else ...[
            StudioPreviewCard(
              current: _current!,
              original: _original,
              sourceName: _sourceName,
              undoDepth: _history.undoDepth,
              canUndo: _history.canUndo,
              canRedo: _history.canRedo,
              busy: _busy,
              onUndo: _undo,
              onRedo: _redo,
            ),
            const SizedBox(height: 12),
            StudioPickButtons(
              busy: _busy,
              hasImage: true,
              onGallery: () => _pick(camera: false),
              onCamera: () => _pick(camera: true),
            ),
          ],
          const SizedBox(height: 16),
          EmailPresetCard(
            onTap: () => _openToolById(
              'img_target_size',
              preset: ImageToolPreset.emailSmall,
            ),
          ),
          const SizedBox(height: 22),
          const SectionTitle(
            title: 'الأدوات',
            subtitle: 'اضغط مطولًا على أي أداة لشرحها',
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 176 * textScale.clamp(1.0, 1.5),
            ),
            itemBuilder: (context, i) => FadeSlideIn(
              index: i,
              child: ToolTile(
                tool: tools[i],
                onTap: () => _openToolById(tools[i].id),
              ),
            ),
          ),
          if (_hasImage) ...[
            const SizedBox(height: 20),
            StudioExportCard(
              format: _format,
              quality: _quality,
              busy: _busy,
              onFormat: (f) => setState(() => _format = f),
              onQuality: (v) => setState(() => _quality = v),
              onSave: _save,
            ),
          ],
        ],
      ),
    );
  }
}
