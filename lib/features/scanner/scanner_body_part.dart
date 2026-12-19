part of 'scanner_screen.dart';

/// Scanner screen body: capture buttons, reorderable page list,
/// output settings (v5 part 3).
extension _ScannerBody on _ScannerScreenState {
Widget _body(BuildContext context, ScanDraft draft) {
  final theme = Theme.of(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_resumable != null) ...[
        Card(
          child: ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(
              'عندك مسودة محفوظة: ${_resumable!.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text('${_resumable!.pages.length} صفحة'),
            trailing: FilledButton(
              onPressed: _resumeDraft,
              child: const Text('استئناف'),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _addFromCamera,
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(
                draft.pages.isEmpty ? 'تصوير صفحة' : 'أضف صفحات',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _addFromGallery,
              icon: const Icon(Icons.photo_library_rounded),
              label: const Text('من المعرض'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      if (draft.pages.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text(
            'لسه مفيش صفحات. صوّر المستند صفحة بعد صفحة، أو '
            'اختر صورًا من المعرض، وبعدها اقتصص وحسّن كل صفحة.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        )
      else
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: draft.pages.length,
          onReorderItem: (oldIndex, newIndex) {
            final page = draft.pages.removeAt(oldIndex);
            draft.pages.insert(newIndex, page);
            _refresh();
            _autosave();
          },
          itemBuilder: (context, i) => _pageRow(context, draft, i),
        ),
      const SizedBox(height: 16),
      TextField(
        controller: _titleCtrl,
        decoration: const InputDecoration(
          labelText: 'اسم المستند',
          prefixIcon: Icon(Icons.drive_file_rename_outline_rounded),
        ),
        onChanged: (v) {
          draft.title = v;
          _autosave();
        },
      ),
      const SizedBox(height: 14),
      Text('مقاس الصفحة', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final size in ScanPageSize.values)
            ChoiceChip(
              label: Text(size.label),
              selected: draft.pageSize == size,
              onSelected: (_) {
                draft.pageSize = size;
                _changed();
              },
            ),
        ],
      ),
      if (draft.pageSize == ScanPageSize.a4)
        sliderRow(
          context: context,
          label: 'الهوامش',
          value: draft.marginPt,
          min: 0,
          max: 72,
          display: '${draft.marginPt.round()} نقطة',
          divisions: 12,
          onChanged: (v) {
            draft.marginPt = v;
            _changed();
          },
        ),
      const SizedBox(height: 6),
      Text('الجودة', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (var i = 0; i < kScanQualityTiers.length; i++)
            ChoiceChip(
              label: Text(kScanQualityTiers[i].$1),
              selected: draft.qualityIndex == i,
              onSelected: (_) {
                draft.qualityIndex = i;
                _changed();
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      hintText(
        context,
        'المسودة بتتحفظ تلقائيًا على الجهاز، وتقدر تقفل وترجع '
        'تكملها. بعد إنشاء PDF تقدر تفتحه في القارئ من شاشة '
        'النتيجة، أو ترجع هنا وتضيف صفحات.',
      ),
      if (draft.exportedPath != null) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            fadeThroughRoute(
              PdfViewerScreen(
                path: draft.exportedPath!,
                name: draft.exportedPath!.split('/').last,
              ),
            ),
          ),
          icon: const Icon(Icons.menu_book_rounded),
          label: const Text('افتح آخر نسخة في القارئ'),
        ),
      ],
    ],
  );
}

Widget _pageRow(BuildContext context, ScanDraft draft, int i) {
  final page = draft.pages[i];
  return Card(
    key: ValueKey(page.id),
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: FutureBuilder<File>(
        future: ScanDraftStore.instance.pageFile(draft.id, page),
        builder: (context, snap) => ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 44,
            height: 56,
            child: snap.hasData
                ? Image.file(snap.data!, fit: BoxFit.cover)
                : const ColoredBox(color: Colors.black12),
          ),
        ),
      ),
      title: Text('صفحة ${i + 1}'),
      subtitle: Text(
        '${page.mode.label}'
        '${page.isCropped ? ' • مقصوصة' : ''}'
        '${page.rotationTurns != 0 ? ' • مدوّرة' : ''}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'تدوير',
            icon: const Icon(Icons.rotate_right_rounded),
            onPressed: () {
              draft.pages[i] = page.copyWith(
                rotationTurns: page.rotationTurns + 1,
              );
              _changed();
            },
          ),
          IconButton(
            tooltip: 'اقتصاص وتحسين',
            icon: const Icon(Icons.crop_rounded),
            onPressed: () => _editPage(i),
          ),
          IconButton(
            tooltip: 'حذف الصفحة',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await ScanDraftStore.instance.removePage(draft, page);
              if (mounted) _changed();
            },
          ),
          const Icon(Icons.drag_handle_rounded),
        ],
      ),
      onTap: () => _editPage(i),
    ),
  );
}
}
