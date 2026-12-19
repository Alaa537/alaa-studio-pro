import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import 'reader_state.dart';

/// Reader sheets/dialogs: go-to page, bookmarks, display settings, and the
/// reading-theme color matrices.

/// «اذهب إلى صفحة» dialog. Returns a zero-based page or null.
Future<int?> showGoToPageDialog(
  BuildContext context, {
  required int pageCount,
  required int current,
}) {
  final controller = TextEditingController(text: '${current + 1}');
  return showDialog<int>(
    context: context,
    builder: (context) {
      String? error;
      return StatefulBuilder(
        builder: (context, setState) {
          void submit() {
            final value = int.tryParse(controller.text.trim());
            if (value == null || value < 1 || value > pageCount) {
              setState(() => error = 'اكتب رقم بين 1 و $pageCount');
              return;
            }
            Navigator.pop(context, value - 1);
          }

          return AlertDialog(
            title: const Text('اذهب إلى صفحة'),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'رقم الصفحة (1 – $pageCount)',
                errorText: error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء'),
              ),
              FilledButton(onPressed: submit, child: const Text('اذهب')),
            ],
          );
        },
      );
    },
  );
}

/// Bookmarks sheet. Returns the chosen zero-based page or null.
Future<int?> showBookmarksSheet(
  BuildContext context, {
  required Set<int> bookmarks,
  required void Function(int page) onRemove,
}) {
  final sorted = bookmarks.toList()..sort();
  return showModalBottomSheet<int>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'العلامات',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (sorted.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'مفيش علامات لسه. اضغط أيقونة العلامة فوق عشان تحفظ مكانك.',
                  style: TextStyle(color: AppColors.muted),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: sorted.length,
                  itemBuilder: (context, i) {
                    final page = sorted[i];
                    return ListTile(
                      leading: Icon(
                        Icons.bookmark_rounded,
                        color: AppColors.gold,
                      ),
                      title: Text('صفحة ${page + 1}'),
                      trailing: IconButton(
                        tooltip: 'حذف العلامة',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () {
                          onRemove(page);
                          Navigator.pop(context);
                        },
                      ),
                      onTap: () => Navigator.pop(context, page),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Display settings sheet: layout mode, reading theme, internal brightness.
/// Changes apply live through the callbacks.
Future<void> showDisplaySettingsSheet(
  BuildContext context, {
  required ReaderFileState state,
  required void Function(ReaderFileState next) onChanged,
}) {
  var current = state;
  return showModalBottomSheet<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void update(ReaderFileState next) {
          setState(() => current = next);
          onChanged(next);
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'وضع العرض والثيم',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    _choice(
                      'تمرير عمودي',
                      Icons.swap_vert_rounded,
                      current.mode == ReaderMode.vertical,
                      () => update(current.copyWith(mode: ReaderMode.vertical)),
                    ),
                    _choice(
                      'صفحة صفحة',
                      Icons.swap_horiz_rounded,
                      current.mode == ReaderMode.horizontal,
                      () =>
                          update(current.copyWith(mode: ReaderMode.horizontal)),
                    ),
                    _choice(
                      'صفحتين (أفقي)',
                      Icons.menu_book_rounded,
                      current.mode == ReaderMode.spread,
                      () => update(current.copyWith(mode: ReaderMode.spread)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [
                    _choice(
                      'عادي',
                      Icons.light_mode_rounded,
                      current.theme == ReadingTheme.normal,
                      () =>
                          update(current.copyWith(theme: ReadingTheme.normal)),
                    ),
                    _choice(
                      'ليلي',
                      Icons.dark_mode_rounded,
                      current.theme == ReadingTheme.night,
                      () => update(current.copyWith(theme: ReadingTheme.night)),
                    ),
                    _choice(
                      'سيبيا',
                      Icons.coffee_rounded,
                      current.theme == ReadingTheme.sepia,
                      () => update(current.copyWith(theme: ReadingTheme.sepia)),
                    ),
                    _choice(
                      'رمادي',
                      Icons.contrast_rounded,
                      current.theme == ReadingTheme.gray,
                      () => update(current.copyWith(theme: ReadingTheme.gray)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(Icons.brightness_6_rounded),
                    const SizedBox(width: 8),
                    const Text('سطوع القراءة'),
                    Expanded(
                      child: Slider(
                        value: current.brightness,
                        min: 0.25,
                        max: 1,
                        onChanged: (v) =>
                            update(current.copyWith(brightness: v)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Widget _choice(
  String label,
  IconData icon,
  bool selected,
  VoidCallback onTap,
) {
  return ChoiceChip(
    avatar: Icon(icon, size: 18),
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );
}

/// ColorFilter matrix per reading theme (null = untouched).
List<double>? readingThemeMatrix(ReadingTheme theme) => switch (theme) {
  ReadingTheme.normal => null,
  // Invert with a soft warm tint: white page -> near-black, text -> warm
  // off-white. Simple inversion is the reliable night mode for scans too.
  ReadingTheme.night => const [
    -0.92, 0, 0, 0, 238, //
    0, -0.88, 0, 0, 228, //
    0, 0, -0.80, 0, 210, //
    0, 0, 0, 1, 0, //
  ],
  ReadingTheme.sepia => const [
    0.393, 0.769, 0.189, 0, 0, //
    0.349, 0.686, 0.168, 0, 0, //
    0.272, 0.534, 0.131, 0, 0, //
    0, 0, 0, 1, 0, //
  ],
  ReadingTheme.gray => const [
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ],
};
