part of 'pro_player.dart';

/// Playlist sheet for [_ProPlayerState]: drag-reorder, shuffle,
/// add/remove items. Queue order logic is in player_logic.dart.
extension _ProPlayerPlaylistSheet on _ProPlayerState {
  // ------------------------------------------------------------- playlist
  /// Remaps play-order + current index after the queue changed shape.
  /// [oldToNew] maps each old queue index to its new index (or -1).
  void _remapQueue(List<int> oldToNew) {
    _order = [
      for (final o in _order)
        if (o < oldToNew.length && oldToNew[o] >= 0) oldToNew[o],
    ];
    if (_queueIndex < oldToNew.length && oldToNew[_queueIndex] >= 0) {
      _queueIndex = oldToNew[_queueIndex];
    }
  }

  Future<void> _openPlaylistSheet(BuildContext context) {
    return _sheet(
      context,
      'قائمة التشغيل',
      (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.shuffle_rounded, size: 20),
                const SizedBox(width: 8),
                const Expanded(child: Text('تشغيل عشوائي')),
                Switch(
                  value: _shuffle.value,
                  onChanged: (v) {
                    _shuffle.value = v;
                    _order = v
                        ? shuffledOrder(_queue.length, _queueIndex)
                        : [for (var i = 0; i < _queue.length; i++) i];
                    setSheetState(() {});
                  },
                ),
              ],
            ),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                itemCount: _queue.length,
                onReorderItem: (oldIndex, newIndex) {
                  if (oldIndex == newIndex) return;
                  final order = [for (var i = 0; i < _queue.length; i++) i];
                  final moved = order.removeAt(oldIndex);
                  order.insert(newIndex, moved);
                  final oldToNew = List.filled(_queue.length, -1);
                  for (var i = 0; i < order.length; i++) {
                    oldToNew[order[i]] = i;
                  }
                  final item = _queue.removeAt(oldIndex);
                  _queue.insert(newIndex, item);
                  _remapQueue(oldToNew);
                  setSheetState(() {});
                },
                itemBuilder: (ctx, i) {
                  final item = _queue[i];
                  final current = i == _queueIndex;
                  return ListTile(
                    key: ValueKey('pl_${item.path}_$i'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      current
                          ? Icons.play_circle_fill_rounded
                          : item.isAudio
                          ? Icons.music_note_rounded
                          : Icons.movie_rounded,
                      color: current ? const Color(0xFF00D4FF) : null,
                    ),
                    title: Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: current ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                    subtitle: current ? const Text('شغال دلوقتي') : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!current && _queue.length > 1)
                          IconButton(
                            tooltip: 'شيل من القائمة',
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () {
                              final oldToNew = [
                                for (var j = 0; j < _queue.length; j++)
                                  j == i ? -1 : (j < i ? j : j - 1),
                              ];
                              _queue.removeAt(i);
                              _remapQueue(oldToNew);
                              setSheetState(() {});
                            },
                          ),
                        const Icon(Icons.drag_handle_rounded),
                      ],
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (!current) _loadItem(i);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await pickMany(title: 'زوّد ملفات للقائمة');
                if (!ctx.mounted) return;
                const audioExt = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac'};
                const videoExt = {'mp4', 'mkv', 'mov', 'webm', 'avi', '3gp'};
                var added = 0;
                for (final f in picked) {
                  final ext = f.path.split('.').last.toLowerCase();
                  if (!audioExt.contains(ext) && !videoExt.contains(ext)) {
                    continue;
                  }
                  _queue.add(
                    ProPlayerItem(
                      f.path,
                      name: f.name,
                      isAudio: audioExt.contains(ext),
                    ),
                  );
                  _order.add(_queue.length - 1);
                  added++;
                }
                if (added > 0) setSheetState(() {});
                _showNote(
                  added > 0
                      ? 'اتزود $added ملف للقائمة'
                      : 'مفيش ملفات صوت أو فيديو في الاختيار',
                );
              },
              icon: const Icon(Icons.playlist_add_rounded),
              label: const Text('زوّد ملفات'),
            ),
          ],
        ),
      ),
    );
  }
}
