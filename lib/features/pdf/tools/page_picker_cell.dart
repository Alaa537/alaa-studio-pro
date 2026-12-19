import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart' show StudioTab;
import '../reader/page_renderer.dart';

/// One page cell in the visual page picker: thumbnail, selection
/// order badge, page number, optional rotate/delete buttons above
/// the page, deleted overlay, and thumbnail rotation preview.
class PagePickerCell extends StatelessWidget {
  const PagePickerCell({
    super.key,
    required this.renderer,
    required this.page,
    required this.orderIndex,
    required this.rotation,
    required this.deleted,
    required this.showActions,
    required this.highlighted,
    required this.onTap,
    required this.onRotate,
    required this.onToggleDelete,
  });

  final PageRenderer renderer;
  final int page;

  /// Position in the chosen order, or -1 when not selected.
  final int orderIndex;

  /// Quarter turns (0..3) previewed on the thumbnail.
  final int rotation;
  final bool deleted;
  final bool showActions;

  /// Drag-target highlight while reordering.
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback onRotate;
  final VoidCallback onToggleDelete;

  bool get _selected => orderIndex >= 0;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.gold;
    final borderColor = highlighted
        ? accent
        : deleted
        ? Colors.redAccent
        : _selected
        ? studioGradient(StudioTab.pdf).first
        : AppColors.stroke;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: borderColor,
            width: _selected || highlighted || deleted ? 3 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RotatedBox(
              quarterTurns: rotation % 4,
              child: PageThumb(renderer: renderer, page: page),
            ),
            if (deleted)
              ColoredBox(
                color: Colors.black.withValues(alpha: 0.55),
                child: const Center(
                  child: Icon(
                    Icons.delete_rounded,
                    color: Colors.redAccent,
                    size: 30,
                  ),
                ),
              ),
            if (_selected)
              PositionedDirectional(
                top: 6,
                start: 6,
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: studioGradient(StudioTab.pdf).first,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${orderIndex + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              bottom: 6,
              end: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${page + 1}',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
            if (showActions)
              PositionedDirectional(
                top: 4,
                end: 4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _actionButton(
                      tooltip: 'تدوير الصفحة',
                      icon: Icons.rotate_right_rounded,
                      onPressed: onRotate,
                    ),
                    const SizedBox(width: 4),
                    _actionButton(
                      tooltip: deleted ? 'استرجاع الصفحة' : 'حذف الصفحة',
                      icon: deleted
                          ? Icons.restore_from_trash_rounded
                          : Icons.delete_outline_rounded,
                      color: deleted ? Colors.greenAccent : Colors.redAccent,
                      onPressed: onToggleDelete,
                    ),
                  ],
                ),
              ),
            if (rotation % 4 != 0)
              PositionedDirectional(
                bottom: 6,
                start: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${(rotation % 4) * 90}°',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    Color color = Colors.white,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: EdgeInsets.zero,
        iconSize: 17,
        color: color,
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }
}

/// Page thumbnail with loading / error placeholders.
class PageThumb extends StatelessWidget {
  const PageThumb({super.key, required this.renderer, required this.page});

  final PageRenderer renderer;
  final int page;

  @override
  Widget build(BuildContext context) {
    final cached = renderer.cached(page);
    if (cached != null) return _image(cached);
    return FutureBuilder<Uint8List?>(
      future: renderer.page(page),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return ColoredBox(
            color: AppColors.card,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final bytes = snap.data;
        if (bytes == null) {
          return ColoredBox(
            color: AppColors.card,
            child: Icon(Icons.broken_image_rounded, color: AppColors.muted),
          );
        }
        return _image(bytes);
      },
    );
  }

  Widget _image(Uint8List bytes) =>
      Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
}
