import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/catalog.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';
import 'reader/page_renderer.dart';
import 'tools/page_picker_cell.dart';
import 'tools/page_picker_screen.dart';

export 'tools/page_picker_screen.dart';

/// Embeddable picker. Owns selection state; reports every change
/// through [onChanged] (ordered indices) and [onResultChanged]
/// (selection + rotations + deletions).
class PagePickerView extends StatefulWidget {
  const PagePickerView({
    super.key,
    required this.path,
    this.initialSelected = const [],
    this.initialRotations = const {},
    this.initialDeleted = const {},
    this.showPageActions = false,
    this.singleSelect = false,
    required this.onChanged,
    this.onResultChanged,
  });

  final String path;
  final List<int> initialSelected;
  final Map<int, int> initialRotations;
  final Set<int> initialDeleted;
  final bool showPageActions;
  final bool singleSelect;
  final ValueChanged<List<int>> onChanged;
  final ValueChanged<PagePickerResult>? onResultChanged;

  @override
  State<PagePickerView> createState() => _PagePickerViewState();
}

class _PagePickerViewState extends State<PagePickerView> {
  late final PageRenderer _renderer = PageRenderer(
    widget.path,
    widthPx: 340,
    cacheSize: 24,
  );
  late final List<int> _order = List.of(widget.initialSelected);
  late final Map<int, int> _rotations = Map.of(widget.initialRotations);
  late final Set<int> _deleted = Set.of(widget.initialDeleted);
  int _pageCount = 0;
  String? _error;
  bool _dragSelectMode = false;
  int? _dragAnchor;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    try {
      final count = await NativeBridge.pdfPageCount(widget.path);
      if (mounted) setState(() => _pageCount = count);
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code == 'password'
            ? 'الملف محمي بكلمة مرور، فمش قادر أعرض صفحاته.'
            : 'مش قادر أفتح الملف ده.';
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'حصلت مشكلة أثناء فتح الملف.');
    }
  }

  @override
  void dispose() {
    _renderer.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(List.unmodifiable(_order));
    widget.onResultChanged?.call(
      PagePickerResult(
        selected: List.unmodifiable(_order),
        rotations: Map.unmodifiable(_rotations),
        deleted: Set.unmodifiable(_deleted),
      ),
    );
  }

  void _toggle(int page) {
    setState(() {
      if (_deleted.contains(page)) {
        _deleted.remove(page);
        if (!_order.contains(page)) _order.add(page);
      } else if (widget.singleSelect) {
        _order
          ..clear()
          ..add(page);
      } else if (!_order.remove(page)) {
        _order.add(page);
      }
    });
    _emit();
  }

  void _rotate(int page) {
    setState(() {
      final next = ((_rotations[page] ?? 0) + 1) % 4;
      if (next == 0) {
        _rotations.remove(page);
      } else {
        _rotations[page] = next;
      }
    });
    _emit();
  }

  void _toggleDelete(int page) {
    setState(() {
      if (_deleted.remove(page)) {
        if (!_order.contains(page)) _order.add(page);
      } else {
        _deleted.add(page);
        _order.remove(page);
      }
    });
    _emit();
  }

  void _selectAll() {
    setState(() {
      _deleted.clear();
      _order
        ..clear()
        ..addAll(List.generate(_pageCount, (i) => i));
    });
    _emit();
  }

  void _invert() {
    final selected = _order.toSet();
    setState(() {
      _order
        ..clear()
        ..addAll([
          for (var i = 0; i < _pageCount; i++)
            if (!selected.contains(i) && !_deleted.contains(i)) i,
        ]);
    });
    _emit();
  }

  void _clear() {
    setState(_order.clear);
    _emit();
  }

  /// Moves [dragged] to the position currently held by [target].
  void _reorder(int dragged, int target) {
    final from = _order.indexOf(dragged);
    final to = _order.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    setState(() {
      _order.removeAt(from);
      _order.insert(to, dragged);
    });
    _emit();
  }

  /// Drag-select: contiguous range anchor..[page] in document order
  /// (deleted pages stay excluded).
  void _dragSelectTo(int page) {
    final anchor = _dragAnchor;
    if (anchor == null) return;
    final lo = anchor < page ? anchor : page;
    final hi = anchor < page ? page : anchor;
    setState(() {
      _order
        ..clear()
        ..addAll([
          for (var i = lo; i <= hi; i++)
            if (!_deleted.contains(i)) i,
        ]);
    });
    _emit();
  }

  /// Grid geometry shared by the GridView and drag-select hit
  /// testing (max extent 130, spacing 12, aspect 0.72, padding 14).
  int _columnsFor(double width) {
    final usable = width - 28;
    var cols = (usable / (130 + 12)).ceil();
    if (cols < 1) cols = 1;
    while (cols > 1 && (usable - (cols - 1) * 12) / cols < 40) {
      cols--;
    }
    return cols;
  }

  int? _pageAt(Offset local, double width) {
    final cols = _columnsFor(width);
    final cellW = (width - 28 - (cols - 1) * 12) / cols;
    final cellH = cellW / 0.72;
    final x = local.dx - 14;
    final y = local.dy - 14;
    if (x < 0 || y < 0) return null;
    final col = (x / (cellW + 12)).floor();
    final row = (y / (cellH + 12)).floor();
    if (col < 0 || col >= cols || row < 0) return null;
    final page = row * cols + col;
    return page < _pageCount ? page : null;
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: EmptyState(
          icon: Icons.lock_rounded,
          title: 'مش قادر أعرض الصفحات',
          subtitle: _error!,
          colors: studioGradient(StudioTab.pdf),
        ),
      );
    }
    if (_pageCount == 0) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                avatar: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text('محدد ${_order.length} من $_pageCount'),
              ),
              if (!widget.singleSelect) ...[
                ActionChip(
                  avatar: const Icon(Icons.select_all_rounded, size: 18),
                  label: const Text('تحديد الكل'),
                  onPressed: _selectAll,
                ),
                ActionChip(
                  avatar: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('عكس التحديد'),
                  onPressed: _invert,
                ),
                ActionChip(
                  avatar: Icon(
                    _dragSelectMode
                        ? Icons.swipe_rounded
                        : Icons.swipe_outlined,
                    size: 18,
                  ),
                  label: Text(
                    _dragSelectMode ? 'إنهاء التحديد بالسحب' : 'تحديد بالسحب',
                  ),
                  onPressed: () =>
                      setState(() => _dragSelectMode = !_dragSelectMode),
                ),
              ],
              ActionChip(
                avatar: const Icon(Icons.clear_all_rounded, size: 18),
                label: const Text('مسح'),
                onPressed: _order.isEmpty ? null : _clear,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            _dragSelectMode
                ? 'اسحب إصبعك فوق الصفحات عشان تحدد مجموعة ورا بعضها. '
                      'اضغط «إنهاء التحديد بالسحب» عشان ترجع للتمرير.'
                : 'اضغط للتحديد — الرقم اللي على الصفحة هو ترتيبها في النتيجة. '
                      'اسحب صفحة محددة فوق صفحة محددة تانية عشان تغيّر الترتيب.',
            style: TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final grid = GridView.builder(
                padding: const EdgeInsets.all(14),
                physics: _dragSelectMode
                    ? const NeverScrollableScrollPhysics()
                    : null,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 130,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.72,
                ),
                itemCount: _pageCount,
                itemBuilder: (context, page) => _cell(page),
              );
              if (!_dragSelectMode) return grid;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (d) {
                  final page = _pageAt(d.localPosition, constraints.maxWidth);
                  if (page == null) return;
                  _dragAnchor = page;
                  _dragSelectTo(page);
                },
                onPanUpdate: (d) {
                  final page = _pageAt(d.localPosition, constraints.maxWidth);
                  if (page != null) _dragSelectTo(page);
                },
                onPanEnd: (_) => _dragAnchor = null,
                child: grid,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _cell(int page) {
    final orderIndex = _order.indexOf(page);
    final selected = orderIndex >= 0;
    Widget cell({bool highlighted = false}) => PagePickerCell(
      renderer: _renderer,
      page: page,
      orderIndex: orderIndex,
      rotation: _rotations[page] ?? 0,
      deleted: _deleted.contains(page),
      showActions: widget.showPageActions && !_dragSelectMode,
      highlighted: highlighted,
      onTap: () => _toggle(page),
      onRotate: () => _rotate(page),
      onToggleDelete: () => _toggleDelete(page),
    );
    if (!selected || _dragSelectMode) return cell();
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != page,
      onAcceptWithDetails: (d) => _reorder(d.data, page),
      builder: (context, candidates, _) => LongPressDraggable<int>(
        data: page,
        feedback: SizedBox(
          width: 90,
          height: 125,
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(10),
            child: PageThumb(renderer: _renderer, page: page),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: cell()),
        child: cell(highlighted: candidates.isNotEmpty),
      ),
    );
  }
}
