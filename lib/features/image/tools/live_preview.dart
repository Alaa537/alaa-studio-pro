import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/widgets.dart';
import 'image_common.dart';
import 'image_viewer.dart';
import 'preview_painters.dart';

enum PreviewCompare { slider, longPress, none }

/// Clamps a before/after divider fraction to a usable range.
double clampDivider(double fraction) => fraction.clamp(0.04, 0.96);

/// Live preview of an image tool on a downscaled proxy (max 720px,
/// 220ms debounce); the final job re-runs the same image_ops wrapper at
/// full resolution. [cacheKey] must change with any render-affecting
/// setting. Overlay tools draw [overlayBuilder] over the original and
/// get normalized (0..1) pan/tap callbacks — a simplified take on the
/// PDF AnnotationEngine, which is bound to PDF pages. Direct mode
/// ([directOriginal]/[directPreview]) shows in-memory bytes (studio).
class LivePreview extends StatefulWidget {
  const LivePreview({
    super.key,
    required this.cacheKey,
    this.originalKey,
    this.loadOriginal,
    this.render,
    this.directOriginal,
    this.directPreview,
    this.aspectRatio,
    this.compare = PreviewCompare.slider,
    this.overlayBuilder,
    this.onTapNormalized,
    this.onPanStartNormalized,
    this.onPanUpdateNormalized,
    this.onPanEnd,
    this.viewerTitle = 'معاينة الصورة',
    this.showExpand = true,
  });

  final String cacheKey;
  final String? originalKey;
  final Future<ProxyImage> Function()? loadOriginal;

  /// Renders the preview from the proxy; return null to show the original.
  final Future<Uint8List?> Function(ProxyImage original)? render;
  final Uint8List? directOriginal;
  final Uint8List? directPreview;
  final double? aspectRatio;
  final PreviewCompare compare;

  /// Drawn over the image rect (for draggable overlays).
  final Widget Function(
    BuildContext context,
    Rect imageRect,
    ProxyImage? original,
  )?
  overlayBuilder;
  final void Function(Offset normalized)? onTapNormalized;
  final void Function(Offset normalized)? onPanStartNormalized;

  /// (normalized position, normalized delta since last update).
  final void Function(Offset normalized, Offset delta)? onPanUpdateNormalized;
  final VoidCallback? onPanEnd;
  final String viewerTitle;
  final bool showExpand;

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  ProxyImage? _original;
  Uint8List? _preview;
  bool _loading = false;
  bool _rendering = false;
  String? _error;
  double _divider = 0.5;
  bool _holdingOriginal = false;
  Timer? _debounce;
  int _seq = 0;

  bool get _direct => widget.directOriginal != null;
  Uint8List? get _beforeBytes => widget.directOriginal ?? _original?.bytes;
  Uint8List? get _afterBytes =>
      widget.directPreview ?? _preview ?? _beforeBytes;
  bool get _hasOverlayGestures =>
      widget.onPanUpdateNormalized != null ||
      widget.onPanStartNormalized != null;

  @override
  void initState() {
    super.initState();
    if (!_direct) _loadOriginal();
  }

  @override
  void didUpdateWidget(LivePreview old) {
    super.didUpdateWidget(old);
    if (_direct) return;
    if (widget.originalKey != old.originalKey) {
      _preview = null;
      _loadOriginal();
    } else if (widget.cacheKey != old.cacheKey) {
      if (widget.render == null) {
        _preview = null;
      } else {
        _scheduleRender();
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _seq++;
    super.dispose();
  }

  Future<void> _loadOriginal() async {
    final loader = widget.loadOriginal;
    if (loader == null) return;
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final original = await loader();
      if (!mounted || seq != _seq) return;
      setState(() {
        _original = original;
        _loading = false;
      });
      _scheduleRender(immediate: true);
    } catch (e) {
      debugPrint('[LivePreview] load: $e');
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = 'مش قادر أقرأ الصورة دي للمعاينة. جرّب صورة تانية.';
      });
    }
  }

  void _scheduleRender({bool immediate = false}) {
    _debounce?.cancel();
    if (widget.render == null || _original == null) return;
    final seq = ++_seq;
    void run() async {
      if (!mounted || seq != _seq) return;
      setState(() => _rendering = true);
      try {
        final out = await widget.render!(_original!);
        if (!mounted || seq != _seq) return;
        setState(() {
          _preview = out;
          _rendering = false;
          _error = null;
        });
      } catch (e) {
        debugPrint('[LivePreview] render: $e');
        if (!mounted || seq != _seq) return;
        setState(() {
          _rendering = false;
          _error = 'المعاينة مش متاحة للإعدادات دي، بس التنفيذ هيشتغل عادي.';
        });
      }
    }

    if (immediate) {
      run();
    } else {
      _debounce = Timer(const Duration(milliseconds: 220), run);
    }
  }

  double get _aspect {
    if (widget.aspectRatio != null) return widget.aspectRatio!;
    final o = _original;
    if (o == null || o.height == 0) return 4 / 3;
    return o.width / o.height;
  }

  Rect _imageRect(Size box) {
    final aspect = _aspect;
    var w = box.width;
    var h = w / aspect;
    if (h > box.height) {
      h = box.height;
      w = h * aspect;
    }
    return Rect.fromCenter(
      center: Offset(box.width / 2, box.height / 2),
      width: w,
      height: h,
    );
  }

  Offset _normalized(Offset local, Rect rect) => Offset(
    ((local.dx - rect.left) / rect.width).clamp(0.0, 1.0),
    ((local.dy - rect.top) / rect.height).clamp(0.0, 1.0),
  );

  @override
  Widget build(BuildContext context) {
    if (!_direct && _loading && _original == null) {
      return const PreviewLoading();
    }
    if (!_direct && _error != null && _original == null) {
      return PreviewError(message: _error!, onRetry: _loadOriginal);
    }
    final before = _beforeBytes;
    final after = _afterBytes;
    if (before == null || after == null) return const SizedBox(height: 200);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = (width / _aspect).clamp(170.0, 380.0);
            final box = Size(width, height);
            final rect = _imageRect(box);
            return SizedBox(
              height: height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: widget.onTapNormalized == null
                      ? null
                      : (d) => widget.onTapNormalized!(
                          _normalized(d.localPosition, rect),
                        ),
                  onPanStart: _hasOverlayGestures
                      ? (d) => widget.onPanStartNormalized?.call(
                          _normalized(d.localPosition, rect),
                        )
                      : null,
                  onPanUpdate: _hasOverlayGestures
                      ? (d) => widget.onPanUpdateNormalized?.call(
                          _normalized(d.localPosition, rect),
                          Offset(
                            d.delta.dx / rect.width,
                            d.delta.dy / rect.height,
                          ),
                        )
                      : (widget.compare == PreviewCompare.slider
                            ? (d) => setState(
                                () => _divider = clampDivider(
                                  d.localPosition.dx / box.width,
                                ),
                              )
                            : null),
                  onPanEnd: _hasOverlayGestures
                      ? (_) => widget.onPanEnd?.call()
                      : null,
                  onLongPressStart: widget.compare == PreviewCompare.none
                      ? null
                      : (_) => setState(() => _holdingOriginal = true),
                  onLongPressEnd: widget.compare == PreviewCompare.none
                      ? null
                      : (_) => setState(() => _holdingOriginal = false),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const CustomPaint(painter: CheckerboardPainter()),
                      _image(_holdingOriginal ? before : after),
                      if (widget.compare == PreviewCompare.slider &&
                          !_holdingOriginal) ...[
                        ClipRect(
                          clipper: RightClipper(_divider),
                          child: _image(before),
                        ),
                        _dividerLine(box),
                        _compareLabel('بعد', Alignment.topLeft),
                        _compareLabel('قبل', Alignment.topRight),
                      ],
                      if (_holdingOriginal)
                        _compareLabel('قبل', Alignment.topRight),
                      if (widget.overlayBuilder != null && !_holdingOriginal)
                        widget.overlayBuilder!(context, rect, _original),
                      if (widget.showExpand)
                        PositionedDirectional(
                          bottom: 8,
                          end: 8,
                          child: IconButton.filledTonal(
                            tooltip: 'معاينة بملء الشاشة',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              AppState.instance.tap();
                              Navigator.of(context).push(
                                fadeThroughRoute(
                                  ImageViewerScreen(
                                    bytes: after,
                                    title: widget.viewerTitle,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.fullscreen_rounded),
                          ),
                        ),
                      if (_rendering)
                        const PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: PreviewChip(
                            icon: null,
                            label: 'جارٍ تحديث المعاينة…',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        if (_error != null && _original != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: context.palette.warning, fontSize: 12.5),
          ),
        ],
        if (widget.compare != PreviewCompare.none) ...[
          const SizedBox(height: 6),
          Text(
            widget.compare == PreviewCompare.slider
                ? 'اسحب الخط للمقارنة قبل/بعد، أو اضغط مطولًا لرؤية الأصل'
                : 'اضغط مطولًا على الصورة لرؤية الأصل قبل التعديل',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  Widget _image(Uint8List bytes) => Image.memory(
    bytes,
    fit: BoxFit.contain,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) =>
        const Center(child: Icon(Icons.broken_image_rounded, size: 44)),
  );

  Widget _dividerLine(Size box) {
    final x = _divider * box.width;
    return Positioned(
      left: x - 1,
      top: 0,
      bottom: 0,
      width: 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(color: Colors.white.withValues(alpha: 0.9)),
          Positioned(
            left: -15,
            top: box.height / 2 - 16,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: AppShadows.glow(Colors.black, alpha: 0.25),
              ),
              child: const Icon(
                Icons.swap_horiz_rounded,
                size: 19,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compareLabel(String label, Alignment alignment) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: PreviewChip(icon: null, label: label),
      ),
    );
  }
}
