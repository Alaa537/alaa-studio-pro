part of 'pro_player.dart';

/// Bottom sheets for [_ProPlayerState]: more menu, speed, sleep
/// timer, file info. Playlist/bookmarks/subtitle/audio-track sheets
/// live in player_tracks_sheets.dart.
extension _ProPlayerSheets on _ProPlayerState {
  Future<void> _sheet(
    BuildContext context,
    String title,
    Widget Function(BuildContext sheetContext) body,
  ) async {
    AppState.instance.tap();
    _hideTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 10),
              Flexible(child: body(ctx)),
            ],
          ),
        ),
      ),
    );
    _armHideTimer();
  }

  Widget _menuTile(
    BuildContext sheetContext, {
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    onTap: () {
      Navigator.pop(sheetContext);
      onTap();
    },
  );

  Future<void> _openMoreSheet(BuildContext context) {
    final ab = _ab.value;
    return _sheet(
      context,
      'المزيد',
      (ctx) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.onEditRequested != null)
              _menuTile(
                ctx,
                icon: Icons.content_cut_rounded,
                title: 'تعديل',
                subtitle: 'افتح الملف في استوديو التعديل',
                onTap: () => widget.onEditRequested!(_currentPath),
              ),
            if (!_isAudio)
              _menuTile(
                ctx,
                icon: Icons.picture_in_picture_alt_rounded,
                title: 'نافذة مصغرة',
                subtitle: 'كمّل المشاهدة فوق التطبيقات التانية',
                onTap: _enterPip,
              ),
            if (!_isAudio)
              _menuTile(
                ctx,
                icon: Icons.photo_camera_rounded,
                title: 'لقطة فريم',
                subtitle: 'احفظ الصورة الحالية في المكتبة',
                onTap: _snapshotFrame,
              ),
            if (!_isAudio) ...[
              _menuTile(
                ctx,
                icon: Icons.skip_next_rounded,
                title: 'خطوة إطار لقدام',
                onTap: () => _stepFrame(1),
              ),
              _menuTile(
                ctx,
                icon: Icons.skip_previous_rounded,
                title: 'خطوة إطار لورا',
                onTap: () => _stepFrame(-1),
              ),
            ],
            _menuTile(
              ctx,
              icon: Icons.repeat_rounded,
              title: 'تكرار مقطع A-B',
              subtitle: ab.$1 == null
                  ? 'حدّد بداية المقطع ونهايته وهيتكرر لوحده'
                  : ab.$2 == null
                  ? 'البداية A عند ${formatDuration(ab.$1!)} — حدّد النهاية B'
                  : 'من ${formatDuration(ab.$1!)} لـ ${formatDuration(ab.$2!)}',
              onTap: () => _openAbSheet(context),
            ),
            _menuTile(
              ctx,
              icon: Icons.bookmark_rounded,
              title: 'العلامات',
              subtitle: _bookmarks.value.isEmpty
                  ? 'علّم لحظات مهمة وارجعلها بسرعة'
                  : '${_bookmarks.value.length} علامة محفوظة للملف ده',
              onTap: () => _openBookmarksSheet(context),
            ),
            _menuTile(
              ctx,
              icon: Icons.subtitles_rounded,
              title: 'الترجمة',
              subtitle: _subtitleName.value ?? 'اختر ملف SRT أو VTT',
              onTap: () => _openSubtitleSheet(context),
            ),
            _menuTile(
              ctx,
              icon: Icons.audiotrack_rounded,
              title: 'مسارات الصوت والترجمة المدمجة',
              onTap: () => _openTracksSheet(context),
            ),
            _menuTile(
              ctx,
              icon: Icons.bedtime_rounded,
              title: 'مؤقت النوم',
              subtitle: _sleep.value == PlayerSleepOption.off
                  ? 'وقف التشغيل بعد وقت معين'
                  : 'شغال: ${_sleep.value.label}',
              onTap: () => _pickSleep(context),
            ),
            _menuTile(
              ctx,
              icon: Icons.info_outline_rounded,
              title: 'معلومات الملف',
              onTap: () => _openInfoSheet(context),
            ),
            _menuTile(
              ctx,
              icon: Icons.settings_rounded,
              title: 'إعدادات المشغل',
              subtitle: 'الإيماءات، الترجمة، النافذة المصغرة',
              onTap: () => _openPlayerSettings(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAbSheet(BuildContext context) {
    return _sheet(context, 'تكرار مقطع A-B', (ctx) {
      final pos = _c?.value.position ?? Duration.zero;
      final ab = _ab.value;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _menuTile(
            ctx,
            icon: Icons.flag_rounded,
            title: 'تحديد البداية A هنا (${formatDuration(pos)})',
            onTap: () {
              _ab.value = (pos, null);
              _showNote('اتحددت بداية المقطع A — روح لنهايته وحدّد B');
            },
          ),
          _menuTile(
            ctx,
            icon: Icons.flag_circle_rounded,
            title: 'تحديد النهاية B هنا (${formatDuration(pos)})',
            subtitle: ab.$1 == null ? 'حدّد البداية A الأول' : null,
            onTap: () {
              final a = _ab.value.$1;
              if (a == null) {
                _showNote('حدّد البداية A الأول');
              } else if (pos <= a) {
                _showNote('النهاية B لازم تكون بعد البداية A');
              } else {
                _ab.value = (a, pos);
                _c?.seekTo(a);
                _c?.play();
                _showNote(
                  'المقطع هيتكرر من ${formatDuration(a)} لـ ${formatDuration(pos)}',
                );
              }
            },
          ),
          if (ab.$1 != null)
            _menuTile(
              ctx,
              icon: Icons.clear_rounded,
              title: 'إلغاء تكرار المقطع',
              onTap: () {
                _ab.value = (null, null);
                _showNote('اتلغى تكرار المقطع');
              },
            ),
        ],
      );
    });
  }

  Future<void> _pickSpeed(BuildContext context) {
    return _sheet(
      context,
      'سرعة التشغيل',
      (ctx) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in kPlayerSpeeds)
            ChoiceChip(
              label: Text(s == 1 ? 'عادية 1x' : '${_trimSpeed(s)}x'),
              selected: _s.speed == s,
              onSelected: (_) {
                _updateSettings(_s.copyWith(speed: s));
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _pickSleep(BuildContext context) {
    return _sheet(
      context,
      'مؤقت النوم',
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_sleepEndsAt != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'هيقف الساعة '
                '${_sleepEndsAt!.hour.toString().padLeft(2, '0')}:'
                '${_sleepEndsAt!.minute.toString().padLeft(2, '0')}',
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in PlayerSleepOption.values)
                ChoiceChip(
                  label: Text(option.label),
                  selected: _sleep.value == option,
                  onSelected: (_) {
                    _setSleep(option);
                    Navigator.pop(ctx);
                    _showNote(
                      option == PlayerSleepOption.off
                          ? 'اتلغى مؤقت النوم'
                          : 'مؤقت النوم: ${option.label}',
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openPlayerSettings(BuildContext context) async {
    AppState.instance.tap();
    _hideTimer?.cancel();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PlayerSettingsScreen(settings: _s, onChanged: _updateSettings),
      ),
    );
    _armHideTimer();
  }

  /// File info: base facts from VideoService.probe, plus fps /
  /// bitrate / channels from the FFprobe stream detail (probe does
  /// not expose those), plus the file's modified date.
  Future<void> _openInfoSheet(BuildContext context) async {
    final path = _currentPath;
    AppState.instance.tap();
    _hideTimer?.cancel();
    MediaInfo? info;
    String? error;
    try {
      info = await VideoService.probe(path);
    } on VideoException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'مش قادر أقرأ بيانات الملف ده.';
    }
    await _fetchProbeDetail(path);
    DateTime? modified;
    try {
      modified = (await File(path).stat()).modified;
    } catch (_) {
      modified = null;
    }
    if (!context.mounted || _disposed) return;
    final detail = _detailPath == path ? _detail : null;
    final bitrate = detail?.formatBitrate ?? detail?.videoBitrate;
    final rows = <(String, String)>[
      ('الاسم', _fileName),
      if (info != null) ...[
        ('الدقة', info.resolutionLabel),
        ('المدة', formatDuration(info.duration)),
        ('الحجم', formatBytes(info.sizeBytes)),
        if (info.videoCodec != null) ('ترميز الفيديو', info.videoCodec!),
        if (info.audioCodec != null) ('ترميز الصوت', info.audioCodec!),
      ],
      (
        'معدل البت',
        bitrate != null && bitrate > 0
            ? '${(bitrate / 1000).round()} كيلوبت/ثانية'
            : 'غير معروف',
      ),
      (
        'الإطارات',
        detail?.fps != null
            ? '${detail!.fps!.toStringAsFixed(detail.fps! % 1 == 0 ? 0 : 2)} إطار/ثانية'
            : 'غير معروف',
      ),
      (
        'قنوات الصوت',
        detail?.channels != null ? '${detail!.channels}' : 'غير معروف',
      ),
      if (detail?.sampleRate != null)
        ('معدل العينة', '${detail!.sampleRate} هرتز'),
      if (modified != null)
        ('تاريخ التعديل', formatDate(modified.millisecondsSinceEpoch)),
    ];
    await _sheet(
      context,
      'معلومات الملف',
      (ctx) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.error_outline_rounded),
                title: Text(error),
              ),
            for (final (label, value) in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(label),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
