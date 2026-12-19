import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import '../../../core/widgets.dart';
import '../page_picker.dart';

/// Result of the visual page picker: ordered selection plus the
/// per-page rotations / deletions made with the page action buttons.
class PagePickerResult {
  const PagePickerResult({
    required this.selected,
    this.rotations = const {},
    this.deleted = const {},
  });

  /// Ordered zero-based page indices (output order).
  final List<int> selected;

  /// Quarter turns per page index (only non-zero entries).
  final Map<int, int> rotations;

  /// Pages marked deleted (excluded from [selected]).
  final Set<int> deleted;
}

/// Visual page picker: thumbnail grid, tap to select, badge shows
/// the position in the chosen order. Long-press a selected page and
/// drag it onto another selected page to reorder (there is no
/// ReorderableGridView in Flutter, so this uses LongPressDraggable +
/// DragTarget). «تحديد بالسحب» mode selects a contiguous group by
/// dragging across pages. With [showPageActions], every page gets
/// rotate / delete buttons above it (organize tool). [singleSelect]
/// keeps at most one page chosen (insertion point).
///
/// [PagePickerScreen] pops with a [PagePickerResult];
/// [PagePickerView] is the embeddable version for tool screens.
class PagePickerScreen extends StatefulWidget {
  const PagePickerScreen({
    super.key,
    required this.path,
    this.initialSelected = const [],
    this.initialRotations = const {},
    this.initialDeleted = const {},
    this.showPageActions = false,
    this.singleSelect = false,
    this.title = 'اختيار الصفحات',
  });

  final String path;
  final List<int> initialSelected;
  final Map<int, int> initialRotations;
  final Set<int> initialDeleted;
  final bool showPageActions;
  final bool singleSelect;
  final String title;

  @override
  State<PagePickerScreen> createState() => _PagePickerScreenState();
}

class _PagePickerScreenState extends State<PagePickerScreen> {
  late PagePickerResult _result = PagePickerResult(
    selected: List.of(widget.initialSelected),
    rotations: Map.of(widget.initialRotations),
    deleted: Set.of(widget.initialDeleted),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _result),
            child: Text('تأكيد (${_result.selected.length})'),
          ),
        ],
      ),
      body: LuxuryBackground(
        accent: studioGradient(StudioTab.pdf),
        child: SafeArea(
          child: PagePickerView(
            path: widget.path,
            initialSelected: widget.initialSelected,
            initialRotations: widget.initialRotations,
            initialDeleted: widget.initialDeleted,
            showPageActions: widget.showPageActions,
            singleSelect: widget.singleSelect,
            onChanged: (_) {},
            onResultChanged: (r) => setState(() => _result = r),
          ),
        ),
      ),
    );
  }
}
