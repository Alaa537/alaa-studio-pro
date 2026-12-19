import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// Reader chrome: top bar and bottom page bar (sheets live in
/// reader_sheets.dart).
/// All state lives in PdfReaderPro; these widgets are callback-driven.

class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({
    super.key,
    required this.title,
    required this.bookmarked,
    required this.annotating,
    required this.onBack,
    required this.onSearch,
    required this.onToggleBookmark,
    required this.onBookmarks,
    required this.onDisplaySettings,
    required this.onToggleAnnotate,
    required this.onShare,
  });

  final String title;
  final bool bookmarked;
  final bool annotating;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onToggleBookmark;
  final VoidCallback onBookmarks;
  final VoidCallback onDisplaySettings;
  final VoidCallback onToggleAnnotate;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bg.withValues(alpha: 0.92),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            IconButton(
              tooltip: 'رجوع',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: onBack,
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            IconButton(
              tooltip: 'بحث داخل الملف',
              icon: const Icon(Icons.search_rounded),
              onPressed: onSearch,
            ),
            IconButton(
              tooltip: bookmarked ? 'إزالة العلامة' : 'علامة للصفحة دي',
              icon: Icon(
                bookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: bookmarked ? AppColors.gold : null,
              ),
              onPressed: onToggleBookmark,
            ),
            IconButton(
              tooltip: 'التعليق والرسم',
              icon: Icon(
                Icons.draw_rounded,
                color: annotating ? AppColors.gold : null,
              ),
              onPressed: onToggleAnnotate,
            ),
            PopupMenuButton<String>(
              tooltip: 'المزيد',
              onSelected: (v) {
                switch (v) {
                  case 'bookmarks':
                    onBookmarks();
                  case 'display':
                    onDisplaySettings();
                  default:
                    onShare();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'bookmarks',
                  child: ListTile(
                    leading: Icon(Icons.bookmarks_rounded),
                    title: Text('العلامات'),
                  ),
                ),
                PopupMenuItem(
                  value: 'display',
                  child: ListTile(
                    leading: Icon(Icons.tune_rounded),
                    title: Text('وضع العرض والثيم'),
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: ListTile(
                    leading: Icon(Icons.share_rounded),
                    title: Text('مشاركة الملف'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom bar: prev/next, slider and the «12 / 80» indicator (tap = go to).
class ReaderBottomBar extends StatelessWidget {
  const ReaderBottomBar({
    super.key,
    required this.page,
    required this.pageCount,
    required this.onPageSelected,
    required this.onSliderPage,
    required this.onIndicatorTap,
  });

  /// Zero-based current page.
  final int page;
  final int pageCount;
  final ValueChanged<int> onPageSelected;

  /// Slider drags jump instantly instead of animating page by page.
  final ValueChanged<int> onSliderPage;
  final VoidCallback onIndicatorTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bg.withValues(alpha: 0.92),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'الصفحة اللي قبلها',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: page > 0 ? () => onPageSelected(page - 1) : null,
              ),
              Expanded(
                child: Directionality(
                  // Slider grows left->right like page numbers.
                  textDirection: TextDirection.ltr,
                  child: Slider(
                    value: pageCount <= 1
                        ? 0
                        : page.clamp(0, pageCount - 1).toDouble(),
                    min: 0,
                    max: (pageCount - 1).clamp(1, 1 << 30).toDouble(),
                    divisions: pageCount > 1 ? pageCount - 1 : null,
                    onChanged: (v) => onSliderPage(v.round()),
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onIndicatorTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.stroke),
                  ),
                  child: Text(
                    '${page + 1} / $pageCount',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'الصفحة اللي بعدها',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: page < pageCount - 1
                    ? () => onPageSelected(page + 1)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
