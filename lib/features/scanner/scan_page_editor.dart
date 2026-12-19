import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import 'crop_overlay.dart';
import 'scan_image_ops.dart';
import 'scan_models.dart';

/// Per-page scanner editor (v5 part 3): crop handles over a live
/// processed preview (rotation + enhancement mode applied, crop
/// shown by the dimmed overlay), rotate button and mode chips.
/// Returns the edited [ScanPageData] via Navigator.pop, or null when
/// the user backs out. Edits are non-destructive (fractions + mode
/// in the draft JSON; the original image is never touched).
class ScanPageEditor extends StatefulWidget {
  const ScanPageEditor({
    super.key,
    required this.page,
    required this.imagePath,
    required this.pageNumber,
  });

  final ScanPageData page;
  final String imagePath;
  final int pageNumber;

  @override
  State<ScanPageEditor> createState() => _ScanPageEditorState();
}

class _ScanPageEditorState extends State<ScanPageEditor> {
  late ScanPageData _page = widget.page;
  Uint8List? _preview;
  double _aspect = 210 / 297;
  bool _busy = false;
  Timer? _debounce;

  CropRect get _crop => (
    left: _page.cropLeft,
    top: _page.cropTop,
    right: _page.cropRight,
    bottom: _page.cropBottom,
  );

  @override
  void initState() {
    super.initState();
    _refreshPreview();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Re-renders the preview with rotation + mode applied and the
  /// crop reset, so the handles overlay maps 1:1 onto it.
  Future<void> _refreshPreview() async {
    setState(() => _busy = true);
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final previewPage = _page.copyWith(
        cropLeft: 0,
        cropTop: 0,
        cropRight: 1,
        cropBottom: 1,
      );
      final processed = await compute(opProcessScanPage, {
        'bytes': bytes,
        'page': previewPage.toJson(),
        'maxWidth': 900,
        'jpegQuality': 78,
      });
      final codec = await ui.instantiateImageCodec(processed);
    final frame = await codec.getNextFrame();
    final image = frame.image;
      if (!mounted) return;
      setState(() {
        _preview = processed;
        _aspect = image.width / image.height;
        _busy = false;
      });
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _schedulePreview() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _refreshPreview);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('تعديل صفحة ${widget.pageNumber}'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(context, _page),
            icon: const Icon(Icons.check_rounded),
            label: const Text('تم'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 460),
                child: AspectRatio(
                  aspectRatio: _aspect,
                  child: _preview == null
                      ? const Center(child: CircularProgressIndicator())
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(_preview!, fit: BoxFit.fill),
                            CropHandlesOverlay(
                              rect: _crop,
                              onChanged: (r) => setState(() {
                                _page = _page.copyWith(
                                  cropLeft: r.left,
                                  cropTop: r.top,
                                  cropRight: r.right,
                                  cropBottom: r.bottom,
                                );
                              }),
                            ),
                            if (_busy)
                              const Positioned(
                                top: 10,
                                left: 10,
                                child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'اسحب المقابض لاقتصاص الصفحة، واسحب من جوه المستطيل '
              'لتحريكه. المعاينة حية بوضع المعالجة المختار.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _page = _page.copyWith(
                          rotationTurns: _page.rotationTurns + 1,
                          cropLeft: 0,
                          cropTop: 0,
                          cropRight: 1,
                          cropBottom: 1,
                        );
                      });
                      _schedulePreview();
                    },
                    icon: const Icon(Icons.rotate_right_rounded),
                    label: const Text('تدوير 90°'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _page = _page.copyWith(
                        cropLeft: 0,
                        cropTop: 0,
                        cropRight: 1,
                        cropBottom: 1,
                      );
                    }),
                    icon: const Icon(Icons.crop_free_rounded),
                    label: const Text('إلغاء الاقتصاص'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('وضع المعالجة', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in ScanMode.values)
                  ChoiceChip(
                    label: Text(mode.label),
                    selected: _page.mode == mode,
                    onSelected: (_) {
                      setState(() => _page = _page.copyWith(mode: mode));
                      _schedulePreview();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_page.mode.hint, style: theme.textTheme.bodySmall),
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'حفظ تعديل الصفحة',
              icon: Icons.check_rounded,
              onPressed: () => Navigator.pop(context, _page),
            ),
          ],
        ),
      ),
    );
  }
}
