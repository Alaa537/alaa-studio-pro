part of 'pro_player.dart';

/// Bookmarks / subtitle / audio-track sheets for
/// [_ProPlayerState].
extension _ProPlayerTracksSheets on _ProPlayerState {
  // ------------------------------------------------------------ bookmarks
  Future<void> _openBookmarksSheet(BuildContext context) {
    var colorIndex = 0;
    return _sheet(
      context,
      'العلامات',
      (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('لون العلامة الجديدة:'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < kBookmarkColorLabels.length; i++)
                    ChoiceChip(
                      label: Text(kBookmarkColorLabels[i]),
                      avatar: CircleAvatar(
                        backgroundColor: Color(kBookmarkColorOptions[i]),
                        radius: 7,
                      ),
                      selected: colorIndex == i,
                      onSelected: (_) => setSheetState(() => colorIndex = i),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () {
                  _addBookmark(colorIndex);
                  setSheetState(() {});
                },
                icon: const Icon(Icons.bookmark_add_rounded),
                label: Text(
                  'علّم الموضع الحالي '
                  '(${formatDuration(_c?.value.position ?? Duration.zero)})',
                ),
              ),
              const SizedBox(height: 8),
              if (_bookmarks.value.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('لسه مفيش علامات للملف ده.'),
                ),
              for (final b in _bookmarks.value)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.bookmark_rounded,
                    color: Color(kBookmarkColorOptions[b.colorIndex]),
                  ),
                  title: Text(
                    formatDuration(Duration(milliseconds: b.positionMs)),
                  ),
                  subtitle: Text(kBookmarkColorLabels[b.colorIndex]),
                  trailing: IconButton(
                    tooltip: 'حذف العلامة',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () {
                      _removeBookmark(b);
                      setSheetState(() {});
                    },
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _c?.seekTo(Duration(milliseconds: b.positionMs));
                    _endHandled = false;
                    _armHideTimer();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ subtitles
  Future<void> _openSubtitleSheet(BuildContext context) {
    return _sheet(
      context,
      'الترجمة',
      (ctx) => ValueListenableBuilder<PlayerSettings>(
        valueListenable: _settings,
        builder: (ctx, s, _) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.subtitles_rounded),
                title: Text(_subtitleName.value ?? 'مفيش ترجمة مختارة'),
                subtitle: const Text(
                  'الصيغ المدعومة: SRT و VTT. '
                  'ASS/SSA غير مدعومة في المشغل.',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      final picked = await pickOne(
                        extensions: const ['srt', 'vtt', 'ass', 'ssa'],
                        title: 'اختر ملف الترجمة',
                      );
                      if (picked == null || !ctx.mounted) return;
                      final ok = await _loadSubtitleFile(picked.path);
                      if (ok && ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.folder_open_rounded),
                    label: const Text('اختر ملف ترجمة'),
                  ),
                  if (_subtitleName.value != null)
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _clearSubtitle();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.clear_rounded),
                      label: const Text('شيل الترجمة'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('حجم الخط'),
              Wrap(
                spacing: 8,
                children: [
                  for (final size in [14.0, 18.0, 22.0, 28.0])
                    ChoiceChip(
                      label: Text('${size.round()}'),
                      selected: s.captionFontSize == size,
                      onSelected: (_) =>
                          _updateSettings(_s.copyWith(captionFontSize: size)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('لون الخط'),
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < kCaptionColorLabels.length; i++)
                    ChoiceChip(
                      label: Text(kCaptionColorLabels[i]),
                      selected: s.captionColorIndex == i,
                      onSelected: (_) =>
                          _updateSettings(_s.copyWith(captionColorIndex: i)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('خلفية الترجمة'),
              Wrap(
                spacing: 8,
                children: [
                  for (final (label, value) in [
                    ('بدون', 0.0),
                    ('خفيفة', 0.35),
                    ('متوسطة', 0.65),
                    ('غامقة', 0.9),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: s.captionBackgroundOpacity == value,
                      onSelected: (_) => _updateSettings(
                        _s.copyWith(captionBackgroundOpacity: value),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('موضع الترجمة'),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('تحت'),
                    selected: !s.captionAtTop,
                    onSelected: (_) =>
                        _updateSettings(_s.copyWith(captionAtTop: false)),
                  ),
                  ChoiceChip(
                    label: const Text('فوق'),
                    selected: s.captionAtTop,
                    onSelected: (_) =>
                        _updateSettings(_s.copyWith(captionAtTop: true)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(child: Text('إزاحة التوقيت')),
                  IconButton(
                    tooltip: 'الترجمة بدري نص ثانية',
                    icon: const Icon(Icons.remove_rounded),
                    onPressed: () => _updateSettings(
                      _s.copyWith(captionOffsetMs: s.captionOffsetMs - 500),
                    ),
                  ),
                  Text(
                    '${s.captionOffsetMs >= 0 ? '+' : ''}'
                    '${(s.captionOffsetMs / 1000).toStringAsFixed(1)} ث',
                  ),
                  IconButton(
                    tooltip: 'الترجمة متأخر نص ثانية',
                    icon: const Icon(Icons.add_rounded),
                    onPressed: () => _updateSettings(
                      _s.copyWith(captionOffsetMs: s.captionOffsetMs + 500),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- tracks
  /// Embedded audio tracks (switchable via video_player 2.14.1 on
  /// Android) + embedded subtitle streams (information only: the
  /// plugin has no embedded-subtitle switching API).
  Future<void> _openTracksSheet(BuildContext context) async {
    final c = _c;
    await _fetchProbeDetail(_currentPath);
    if (!context.mounted || _disposed) return;
    Future<List<VideoAudioTrack>> loadTracks() async {
      if (c == null || !c.isAudioTrackSupportAvailable()) {
        return <VideoAudioTrack>[];
      }
      try {
        return await c.getAudioTracks();
      } catch (e) {
        debugPrint('[ProPlayer] audio tracks: $e');
        return <VideoAudioTrack>[];
      }
    }

    var tracksFuture = loadTracks();
    final supported = c?.isAudioTrackSupportAvailable() ?? false;
    final embeddedSubs = _detail?.subtitleStreams ?? const <String>[];
    await _sheet(
      context,
      'مسارات الصوت والترجمة المدمجة',
      (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('مسارات الصوت', style: Theme.of(ctx).textTheme.titleMedium),
              if (!supported)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('تبديل مسارات الصوت غير مدعوم على الجهاز ده'),
                )
              else
                FutureBuilder<List<VideoAudioTrack>>(
                  future: tracksFuture,
                  builder: (ctx, snap) {
                    if (!snap.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final tracks = snap.data!;
                    if (tracks.isEmpty) {
                      return const ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('مفيش مسارات صوت مدمجة في الملف ده'),
                      );
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < tracks.length; i++)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              tracks[i].isSelected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                            ),
                            title: Text(
                              tracks[i].label ??
                                  tracks[i].language ??
                                  'مسار صوت ${i + 1}',
                            ),
                            subtitle: Text(
                              [
                                if (tracks[i].language != null)
                                  tracks[i].language!,
                                if (tracks[i].codec != null) tracks[i].codec!,
                                if (tracks[i].channelCount != null)
                                  '${tracks[i].channelCount} قناة',
                              ].join(' • '),
                            ),
                            onTap: () async {
                              try {
                                await c!.selectAudioTrack(tracks[i].id);
                                _showNote('اتبدّل مسار الصوت');
                              } catch (e) {
                                debugPrint('[ProPlayer] select track: $e');
                                _showNote('تبديل مسار الصوت فشل');
                              }
                              if (!ctx.mounted) return;
                              setSheetState(() {
                                tracksFuture = loadTracks();
                              });
                            },
                          ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 16),
              Text(
                'الترجمة المدمجة',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              if (embeddedSubs.isEmpty)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('مفيش ترجمة مدمجة في الملف ده'),
                )
              else ...[
                for (final sub in embeddedSubs)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.subtitles_rounded),
                    title: Text(sub.isEmpty ? 'ترجمة مدمجة' : sub),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'المشغل الحالي ما يقدرش يعرض الترجمة المدمجة — '
                    'اختر ملف SRT أو VTT خارجي من قائمة الترجمة.',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
