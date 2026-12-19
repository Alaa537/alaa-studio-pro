import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../reader/page_renderer.dart';
import 'pdf_placement.dart';

/// Live placement editor over a real rendered page: drag to move,
/// pinch to resize, two-finger twist to rotate (when allowed).
///
/// The widget is controlled: it renders exactly [placement] (already
/// snapped by the tool through pdf_placement.dart, so the preview is
/// the landing zone the existing PdfService settings will produce)
/// and reports raw gesture results through [onChanged]; the tool
/// converts/snaps and rebuilds. [elementBuilder] draws the element
/// inside a box of the computed size; [elementAspect] is its
/// width / height in page space.
class PlacementEditor extends StatefulWidget {
  const PlacementEditor({
    super.key,
    required this.path,
    required this.page,
    required this.placement,
    required this.elementAspect,
    required this.elementBuilder,
    required this.onChanged,
    this.allowMove = true,
    this.allowScale = true,
    this.allowRotate = false,
    this.showCorners = false,
    this.onCorner,
    this.hint,
    this.maxHeight = 360,
  });

  final String path;

  /// Zero-based page shown as the preview background.
  final int page;
  final Placement placement;
  final double elementAspect;
  final Widget Function(BuildContext context, Size elementSize) elementBuilder;
  final ValueChanged<Placement> onChanged;
  final bool allowMove;
  final bool allowScale;
  final bool allowRotate;

  /// Corner shortcut chips under the page (stamp / signature).
  final bool showCorners;
  final ValueChanged<String>? onCorner;
  final String? hint;
  final double maxHeight;

  @override
  State<PlacementEditor> createState() => _PlacementEditorState();
}

class _PlacementEditorState extends State<PlacementEditor> {
  late PageRenderer _renderer;
  double _pageAspect = PageRenderer.defaultAspect;

  // Raw pointer tracking: a GestureDetector scale recognizer loses
  // single-finger drags to the surrounding ListView's scroll, so the
  // editor tracks pointers itself and holds the scroll position
  // still while a finger is on the page.
  final Map<int, Offset> _pointers = {};
  Offset? _lastCentroid;
  double? _lastDistance;
  double? _lastAngle;
  double? _scrollPixels;
  double? _rotationRaw;

  @override
  void initState() {
    super.initState();
    _renderer = PageRenderer(widget.path, widthPx: 900, cacheSize: 4);
    _loadAspect();
  }

  @override
  void didUpdateWidget(PlacementEditor old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _renderer.dispose();
      _renderer = PageRenderer(widget.path, widthPx: 900, cacheSize: 4);
      _loadAspect();
    } else if (old.page != widget.page) {
      _loadAspect();
    }
  }

  Future<void> _loadAspect() async {
    await _renderer.page(widget.page);
    if (mounted) {
      setState(() => _pageAspect = _renderer.aspectOf(widget.page));
    }
  }

  @override
  void dispose() {
    _renderer.dispose();
    super.dispose();
  }

  Offset _centroid() {
    var sum = Offset.zero;
    for (final p in _pointers.values) {
      sum += p;
    }
    return sum / _pointers.length.toDouble();
  }

  double? _distance() {
    if (_pointers.length < 2) return null;
    final pts = _pointers.values.toList();
    return (pts[0] - pts[1]).distance;
  }

  double? _angle() {
    if (_pointers.length < 2) return null;
    final pts = _pointers.values.toList();
    final d = pts[1] - pts[0];
    return math.atan2(d.dy, d.dx);
  }

  void _resetGestureFrame() {
    _lastCentroid = _pointers.isEmpty ? null : _centroid();
    _lastDistance = _distance();
    _lastAngle = _angle();
  }

  void _onPointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 1) {
      final scrollable = Scrollable.maybeOf(context);
      _scrollPixels = scrollable?.position.pixels;
    }
    _resetGestureFrame();
  }

  void _onPointerMove(PointerMoveEvent e, Size pageSize) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    // Hold the surrounding list still while placing the element.
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable != null && _scrollPixels != null) {
      final pos = scrollable.position;
      if (pos.hasPixels && pos.pixels != _scrollPixels) {
        pos.jumpTo(_scrollPixels!);
      }
    }
    var next = widget.placement;
    final centroid = _centroid();
    if (widget.allowMove && _lastCentroid != null && pageSize.width > 0) {
      final delta = centroid - _lastCentroid!;
      next = next.copyWith(
        centerX: next.centerX + delta.dx / pageSize.width,
        centerY: next.centerY + delta.dy / pageSize.height,
      );
    }
    final distance = _distance();
    if (widget.allowScale &&
        distance != null &&
        _lastDistance != null &&
        _lastDistance! > 0) {
      next = next.copyWith(
        widthFrac: next.widthFrac * distance / _lastDistance!,
      );
    }
    final angle = _angle();
    if (widget.allowRotate && angle != null && _lastAngle != null) {
      // Accumulate unsnapped, report snapped to 15-degree steps.
      _rotationRaw =
          (_rotationRaw ?? next.rotationDeg) +
          (angle - _lastAngle!) * 180 / math.pi;
      next = next.copyWith(rotationDeg: snapAngle(_rotationRaw!));
    }
    _resetGestureFrame();
    if (next != widget.placement) widget.onChanged(next.clamped());
  }

  void _onPointerEnd(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      _scrollPixels = null;
      _rotationRaw = null;
    }
    _resetGestureFrame();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            var pageW = maxW;
            var pageH = pageW / _pageAspect;
            if (pageH > widget.maxHeight) {
              pageH = widget.maxHeight;
              pageW = pageH * _pageAspect;
            }
            final pageSize = Size(pageW, pageH);
            final p = widget.placement;
            final elemW = (p.widthFrac.clamp(0.02, 1.0) * pageW).toDouble();
            final aspect = widget.elementAspect <= 0
                ? 1.0
                : widget.elementAspect;
            final elemH = elemW / aspect;
            return Center(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onPointerDown,
                onPointerMove: (e) => _onPointerMove(e, pageSize),
                onPointerUp: _onPointerEnd,
                onPointerCancel: _onPointerEnd,
                child: Container(
                  width: pageW,
                  height: pageH,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.stroke),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(child: _pageImage()),
                      Positioned(
                        left: p.centerX * pageW - elemW / 2,
                        top: p.centerY * pageH - elemH / 2,
                        width: elemW,
                        height: elemH,
                        child: Transform.rotate(
                          angle: p.rotationDeg * math.pi / 180,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.gold.withValues(alpha: 0.85),
                                width: 1.4,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: widget.elementBuilder(
                              context,
                              Size(elemW, elemH),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          widget.hint ??
              'اسحب العنصر بإصبعك، وكبّره أو صغّره بإصبعين'
                  '${widget.allowRotate ? '، ودوّره بلف إصبعين' : ''}. '
                  'المعاينة دي هي مكان النتيجة الحقيقي.',
          style: theme.textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        if (widget.showCorners) ...[
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final corner in kStampCorners)
                ActionChip(
                  avatar: Icon(_cornerIcon(corner), size: 17),
                  label: Text(cornerLabel(corner)),
                  onPressed: widget.onCorner == null
                      ? null
                      : () => widget.onCorner!(corner),
                ),
            ],
          ),
        ],
      ],
    );
  }

  IconData _cornerIcon(String corner) => switch (corner) {
    'topRight' => Icons.north_east_rounded,
    'topLeft' => Icons.north_west_rounded,
    'bottomLeft' => Icons.south_west_rounded,
    'center' => Icons.center_focus_strong_rounded,
    _ => Icons.south_east_rounded,
  };

  Widget _pageImage() {
    final cached = _renderer.cached(widget.page);
    if (cached != null) return _image(cached);
    return FutureBuilder<Uint8List?>(
      future: _renderer.page(widget.page),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const ColoredBox(
            color: Colors.white,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final bytes = snap.data;
        if (bytes == null) {
          return ColoredBox(
            color: Colors.white,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'مش قادر أعرض معاينة الصفحة (ممكن الملف محمي). '
                  'تقدر تظبط المكان من الخيارات اللي تحت.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ),
            ),
          );
        }
        return _image(bytes);
      },
    );
  }

  Widget _image(Uint8List bytes) => Image.memory(
    bytes,
    fit: BoxFit.fill,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => const ColoredBox(color: Colors.white),
  );
}
