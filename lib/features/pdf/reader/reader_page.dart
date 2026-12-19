import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../annotation/annotation_engine.dart';
import '../annotation/annotation_models.dart';
import '../annotation/annotation_overlay.dart';
import 'page_renderer.dart';
import 'reader_sheets.dart';
import 'reader_state.dart';

/// One rendered page: aspect-correct placeholder while loading, theme
/// ColorFilter on the image only (annotations/highlights stay true-color),
/// search highlight rects, and the annotation overlay on top.
class ReaderPage extends StatelessWidget {
  const ReaderPage({
    super.key,
    required this.renderer,
    required this.page,
    required this.theme,
    required this.engine,
    required this.onTextTap,
    this.highlights = const [],
  });

  final PageRenderer renderer;
  final int page;
  final ReadingTheme theme;
  final AnnotationEngine engine;
  final void Function(int page, NormPoint anchor) onTextTap;

  /// Search highlight rects (display-normalized l,t,r,b) for this page.
  final List<(double, double, double, double)> highlights;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: renderer,
      builder: (context, _) {
        final cached = renderer.cached(page);
        return AspectRatio(
          aspectRatio: renderer.aspectOf(page),
          child: Container(
            decoration: BoxDecoration(
              color: theme == ReadingTheme.night
                  ? const Color(0xFF101014)
                  : Colors.white,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: cached != null
                ? _content(cached)
                : FutureBuilder<Uint8List?>(
                    future: renderer.page(page),
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }
                      final bytes = snap.data;
                      if (bytes == null) return _error(context);
                      return _content(bytes);
                    },
                  ),
          ),
        );
      },
    );
  }

  Widget _content(Uint8List bytes) {
    final matrix = readingThemeMatrix(theme);
    Widget image = Image.memory(
      bytes,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
    if (matrix != null) {
      image = ColorFiltered(
        colorFilter: ColorFilter.matrix(matrix),
        child: image,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        if (highlights.isNotEmpty)
          IgnorePointer(
            child: CustomPaint(painter: _HighlightPainter(highlights)),
          ),
        AnnotationOverlay(page: page, engine: engine, onTextTap: onTextTap),
      ],
    );
  }

  Widget _error(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_rounded,
            color: AppColors.muted,
            size: 36,
          ),
          const SizedBox(height: 8),
          Text(
            'تعذر عرض الصفحة ${page + 1}',
            style: TextStyle(color: AppColors.muted),
          ),
          TextButton(
            onPressed: () {
              renderer.evict(page);
              // Rebuild via renderer notification path.
              renderer.page(page);
            },
            child: const Text('حاول تاني'),
          ),
        ],
      ),
    );
  }
}

class _HighlightPainter extends CustomPainter {
  _HighlightPainter(this.rects);

  final List<(double, double, double, double)> rects;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.45);
    for (final r in rects) {
      canvas.drawRect(
        Rect.fromLTRB(
          r.$1 * size.width,
          r.$2 * size.height,
          r.$3 * size.width,
          r.$4 * size.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HighlightPainter old) => old.rects != rects;
}

/// Pinch zoom + double-tap zoom wrapper for paged modes. Single tap is
/// forwarded (toggle chrome). While annotating, zoom gestures are disabled
/// so the overlay receives clean pan events.
class ZoomablePage extends StatefulWidget {
  const ZoomablePage({
    super.key,
    required this.annotating,
    required this.onTap,
    required this.child,
    this.panOnlyWhenZoomed = false,
  });

  final bool annotating;

  /// For the vertical list: single-finger drags must scroll the list at
  /// scale 1 and only pan the zoomed viewport above that.
  final bool panOnlyWhenZoomed;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<ZoomablePage>
    with SingleTickerProviderStateMixin {
  final _controller = TransformationController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Animation<Matrix4>? _zoomAnim;
  TapDownDetails? _doubleTapAt;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final zoomed = _controller.value.getMaxScaleOnAxis() > 1.05;
      if (zoomed != _zoomed && mounted) setState(() => _zoomed = zoomed);
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    final scale = _controller.value.getMaxScaleOnAxis();
    final Matrix4 target;
    if (scale > 1.05) {
      target = Matrix4.identity();
    } else {
      final at = _doubleTapAt?.localPosition ?? Offset.zero;
      const zoom = 2.4;
      target = Matrix4.identity()
        ..translateByDouble(-at.dx * (zoom - 1), -at.dy * (zoom - 1), 0, 1)
        ..scaleByDouble(zoom, zoom, zoom, 1);
    }
    _zoomAnim = Matrix4Tween(begin: _controller.value, end: target).animate(
      CurvedAnimation(parent: _anim, curve: Curves.easeOut),
    )..addListener(() => _controller.value = _zoomAnim!.value);
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: widget.annotating ? null : widget.onTap,
      onDoubleTapDown: widget.annotating ? null : (d) => _doubleTapAt = d,
      onDoubleTap: widget.annotating ? null : _toggleZoom,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 5,
        panEnabled: !widget.annotating && (!widget.panOnlyWhenZoomed || _zoomed),
        scaleEnabled: !widget.annotating,
        child: widget.child,
      ),
    );
  }
}
