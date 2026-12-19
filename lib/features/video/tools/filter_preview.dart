import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../core/progress_widgets.dart';
import 'thumb_cache.dart';

/// One-frame preview with the tool's filter chain applied, shown before
/// running the full operation (cinema filters, enhance, crop).
///
/// [vf] must be the exact `-vf` chain the real job will use (extract it
/// with `vfFromArgs` from the `FfmpegArgs` output). Regeneration is
/// debounced while sliders move; the previous frame stays visible with
/// a shimmer overlay, and failures degrade to an Arabic note.
class FilterPreview extends StatefulWidget {
  const FilterPreview({
    super.key,
    required this.path,
    required this.atSec,
    required this.vf,
    this.label = 'معاينة قبل التنفيذ',
  });

  final String path;
  final double atSec;
  final String? vf;
  final String label;

  @override
  State<FilterPreview> createState() => _FilterPreviewState();
}

class _FilterPreviewState extends State<FilterPreview> {
  File? _image;
  bool _loading = true;
  bool _failed = false;
  Timer? _debounce;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void didUpdateWidget(FilterPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path ||
        widget.vf != oldWidget.vf ||
        (widget.atSec - oldWidget.atSec).abs() > 0.05) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 350), _generate);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _token++;
    super.dispose();
  }

  Future<void> _generate() async {
    final token = ++_token;
    if (mounted) setState(() => _loading = true);
    final file = await MediaThumbCache.filteredPreview(
      widget.path,
      atSec: widget.atSec,
      vf: widget.vf,
    );
    if (!mounted || token != _token) return;
    setState(() {
      _loading = false;
      _failed = file == null;
      if (file != null) _image = file;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_image != null)
                  Image.file(
                    _image!,
                    // Key forces a reload when the cached file changes.
                    key: ValueKey(_image!.path),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => _placeholder(),
                  )
                else
                  _placeholder(),
                if (_loading)
                  Shimmer(
                    child: ColoredBox(
                      color: AppColors.surface.withValues(alpha: 0.45),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_failed && !_loading)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'المعاينة غير متاحة للملف ده، بس التنفيذ هيشتغل عادي.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _placeholder() {
    return ColoredBox(
      color: AppColors.surface,
      child: Icon(Icons.image_outlined, color: AppColors.muted, size: 40),
    );
  }
}
