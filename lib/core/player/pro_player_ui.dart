part of 'pro_player.dart';

/// UI faces/controls for [_ProPlayerState] (split out to keep files
/// small). Sheets/menus live in player_sheets.dart and
/// player_tracks_sheets.dart; gesture overlays in player_gestures.dart.
extension _ProPlayerUi on _ProPlayerState {
  Widget _videoFace(VideoPlayerController c) {
    final size = c.value.size;
    final videoW = size.width <= 0 ? 1280.0 : size.width;
    final videoH = size.height <= 0 ? 720.0 : size.height;
    return ValueListenableBuilder<PlayerSettings>(
      valueListenable: _settings,
      builder: (context, s, _) => ValueListenableBuilder<(double, Offset)>(
        valueListenable: _zoom,
        builder: (context, zoom, _) {
          final (scale, offset) = zoom;
          return ClipRect(
            child: Transform.translate(
              offset: offset,
              child: Transform.scale(
                scale: scale,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final surface = constraints.biggest;
                    // Box the video is stretched into, per fit mode.
                    final box = switch (s.fitMode) {
                      PlayerFitMode.fit => _containBox(
                        surface,
                        videoW / videoH,
                      ),
                      PlayerFitMode.fill => _coverBox(surface, videoW / videoH),
                      PlayerFitMode.stretch => surface,
                      PlayerFitMode.ratio16x9 => _containBox(surface, 16 / 9),
                      PlayerFitMode.ratio4x3 => _containBox(surface, 4 / 3),
                    };
                    return Center(
                      child: SizedBox(
                        width: box.width,
                        height: box.height,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox(
                            width: videoW,
                            height: videoH,
                            child: VideoPlayer(c),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Size _containBox(Size surface, double aspect) {
    var w = surface.width;
    var h = w / aspect;
    if (h > surface.height) {
      h = surface.height;
      w = h * aspect;
    }
    return Size(w, h);
  }

  Size _coverBox(Size surface, double aspect) {
    var w = surface.width;
    var h = w / aspect;
    if (h < surface.height) {
      h = surface.height;
      w = h * aspect;
    }
    return Size(w, h);
  }

  Widget _audioFace(VideoPlayerController c) {
    final colors = studioGradient(StudioTab.video);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            colors.first.withValues(alpha: 0.85),
            const Color(0xFF0B0E1A),
          ],
        ),
      ),
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: c,
        builder: (context, v, _) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: widget.compact ? 44 : 58,
              height: widget.compact ? 44 : 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: colors),
                boxShadow: [
                  BoxShadow(
                    color: colors.first.withValues(alpha: 0.55),
                    blurRadius: 22,
                  ),
                ],
              ),
              child: const Icon(
                Icons.music_note_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            SizedBox(height: widget.compact ? 10 : 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: AudioWaveBars(playing: v.isPlaying),
            ),
            if (!widget.compact) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  _fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _flashLayer() => ValueListenableBuilder<(bool, int, int)?>(
    valueListenable: _flash,
    builder: (context, flash, _) {
      if (flash == null) return const SizedBox.shrink();
      return Align(
        alignment: flash.$1
            ? const Alignment(0.55, 0)
            : const Alignment(-0.55, 0),
        child: SeekFlash(
          key: ValueKey(flash.$2),
          forward: flash.$1,
          seconds: flash.$3,
        ),
      );
    },
  );

  Widget _boostBadge() => ValueListenableBuilder<bool>(
    valueListenable: _boost,
    builder: (context, boost, _) => boost
        ? const Align(
            alignment: Alignment(0, -0.78),
            child: Chip(
              label: Text('2x'),
              visualDensity: VisualDensity.compact,
            ),
          )
        : const SizedBox.shrink(),
  );

  Widget _noteChip() => ValueListenableBuilder<String?>(
    valueListenable: _note,
    builder: (context, note, _) => note == null
        ? const SizedBox.shrink()
        : Align(
            alignment: const Alignment(0, 0.72),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                note,
                style: const TextStyle(color: Colors.white, fontSize: 12.5),
              ),
            ),
          ),
  );

  /// Glass volume/brightness indicator shown during a vertical drag.
  Widget _levelIndicator() => ValueListenableBuilder<(bool, double)?>(
    valueListenable: _level,
    builder: (context, level, _) {
      if (level == null) return const SizedBox.shrink();
      final (isVolume, value) = level;
      final percent = (value * 100).round();
      return Center(
        child: Container(
          width: 132,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isVolume
                    ? (value <= 0
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded)
                    : Icons.brightness_6_rounded,
                color: Colors.white,
                size: 28,
              ),
              const SizedBox(height: 8),
              Text(
                isVolume ? 'الصوت $percent٪' : 'السطوع $percent٪',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: value.clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: Colors.white.withValues(alpha: 0.25),
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _iconBtn(
    IconData icon, {
    required String tooltip,
    required VoidCallback onPressed,
    Color color = Colors.white,
    double size = 24,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, color: color, size: size),
    visualDensity: VisualDensity.compact,
  );

  String _trimSpeed(double s) => s == s.roundToDouble() ? '${s.round()}' : '$s';

  Widget _controlsLayer(
    BuildContext context,
    VideoPlayerController c,
    bool fullscreen,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.45),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.65),
          ],
          stops: const [0, 0.28, 0.62, 1],
        ),
      ),
      child: Column(
        children: [
          if (!widget.compact) _topBar(context, c, fullscreen),
          const Spacer(),
          _centerControls(c),
          const Spacer(),
          _bottomBar(context, c, fullscreen),
        ],
      ),
    );
  }

  Widget _topBar(
    BuildContext context,
    VideoPlayerController c,
    bool fullscreen,
  ) {
    return ValueListenableBuilder<PlayerSettings>(
      valueListenable: _settings,
      builder: (context, s, _) => Row(
        children: [
          TextButton(
            onPressed: () => _pickSpeed(context),
            child: Text(
              '${_trimSpeed(s.speed)}x',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const Spacer(),
          if (_isPlaylist)
            _iconBtn(
              Icons.queue_music_rounded,
              tooltip: 'قائمة التشغيل',
              onPressed: () => _openPlaylistSheet(context),
            ),
          if (widget.onEditRequested != null)
            _iconBtn(
              Icons.content_cut_rounded,
              tooltip: 'تعديل',
              onPressed: () {
                AppState.instance.tap();
                widget.onEditRequested!(_currentPath);
              },
            ),
          _iconBtn(
            s.repeatMode == PlayerRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            tooltip: 'التكرار: ${s.repeatMode.label}',
            color: s.repeatMode == PlayerRepeatMode.off
                ? Colors.white
                : const Color(0xFF00D4FF),
            onPressed: () {
              final next = s.repeatMode.next;
              _updateSettings(_s.copyWith(repeatMode: next));
              _showNote('التكرار: ${next.label}');
              _armHideTimer();
            },
          ),
          if (!_isAudio)
            _iconBtn(
              Icons.aspect_ratio_rounded,
              tooltip: 'أبعاد العرض: ${s.fitMode.label}',
              onPressed: () {
                final next = s.fitMode.next;
                _updateSettings(_s.copyWith(fitMode: next));
                _showNote('أبعاد العرض: ${next.label}');
                _armHideTimer();
              },
            ),
          _iconBtn(
            Icons.lock_outline_rounded,
            tooltip: 'قفل الأزرار',
            onPressed: () {
              AppState.instance.tap();
              _locked.value = true;
              _controls.value = false;
              _hideTimer?.cancel();
              _showNote('اتقفلت الأزرار — اضغط مطولًا على القفل للفتح');
            },
          ),
          _iconBtn(
            Icons.more_vert_rounded,
            tooltip: 'المزيد',
            onPressed: () => _openMoreSheet(context),
          ),
          _iconBtn(
            fullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            tooltip: fullscreen ? 'خروج من ملء الشاشة' : 'ملء الشاشة',
            onPressed: () => fullscreen
                ? Navigator.of(context).pop()
                : _openFullscreen(context),
          ),
        ],
      ),
    );
  }

  Widget _centerControls(VideoPlayerController c) {
    final big = widget.compact ? 54.0 : 68.0;
    final prev = _isPlaylist
        ? playlistPreviousIndex(
            current: _queueIndex,
            order: _order,
            repeat: _s.repeatMode,
          )
        : null;
    final next = _isPlaylist
        ? playlistNextIndex(
            current: _queueIndex,
            order: _order,
            repeat: _s.repeatMode,
          )
        : null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (!widget.compact && _isPlaylist) ...[
          _iconBtn(
            Icons.skip_previous_rounded,
            tooltip: 'السابق',
            size: 32,
            color: prev == null ? Colors.white38 : Colors.white,
            onPressed: prev == null ? () {} : () => _loadItem(prev),
          ),
          const SizedBox(width: 10),
        ],
        if (!widget.compact) ...[
          _iconBtn(
            Icons.replay_10_rounded,
            tooltip: 'رجوع ${_s.doubleTapSeconds} ثواني',
            size: 34,
            onPressed: () => _seekBy(-_s.doubleTapSeconds),
          ),
          const SizedBox(width: 22),
        ],
        GestureDetector(
          onTap: _togglePlay,
          child: Container(
            width: big,
            height: big,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.5),
              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            ),
            child: Center(
              child: AnimatedIcon(
                icon: AnimatedIcons.play_pause,
                progress: _playAnim,
                color: Colors.white,
                size: big * 0.52,
              ),
            ),
          ),
        ),
        if (!widget.compact) ...[
          const SizedBox(width: 22),
          _iconBtn(
            Icons.forward_10_rounded,
            tooltip: 'تقديم ${_s.doubleTapSeconds} ثواني',
            size: 34,
            onPressed: () => _seekBy(_s.doubleTapSeconds),
          ),
        ],
        if (!widget.compact && _isPlaylist) ...[
          const SizedBox(width: 10),
          _iconBtn(
            Icons.skip_next_rounded,
            tooltip: 'التالي',
            size: 32,
            color: next == null ? Colors.white38 : Colors.white,
            onPressed: next == null ? () {} : () => _loadItem(next),
          ),
        ],
      ],
    );
  }

  Widget _bottomBar(
    BuildContext context,
    VideoPlayerController c,
    bool fullscreen,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: c,
        builder: (context, v, _) => Row(
          children: [
            _iconBtn(
              v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              tooltip: v.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
              onPressed: _togglePlay,
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                '${formatDuration(v.position)} / ${formatDuration(v.duration)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<List<PlayerBookmark>>(
                valueListenable: _bookmarks,
                builder: (context, bookmarks, _) =>
                    ValueListenableBuilder<(Duration?, Duration?)>(
                      valueListenable: _ab,
                      builder: (context, ab, _) => SeekBarWithBubble(
                        position: v.position,
                        duration: v.duration,
                        markers: [
                          for (final b in bookmarks)
                            SeekMarker(
                              Duration(milliseconds: b.positionMs),
                              Color(
                                kBookmarkColorOptions[b.colorIndex.clamp(
                                  0,
                                  kBookmarkColorOptions.length - 1,
                                )],
                              ),
                            ),
                        ],
                        regionStart: ab.$1,
                        regionEnd: ab.$2,
                        onSeek: (d) {
                          c.seekTo(d);
                          _endHandled = false;
                        },
                        onDragStart: () => _hideTimer?.cancel(),
                        onDragEnd: _armHideTimer,
                      ),
                    ),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _muted,
              builder: (context, muted, _) => _iconBtn(
                muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                tooltip: muted ? 'إلغاء الكتم' : 'كتم',
                onPressed: () {
                  _muted.value = !muted;
                  c.setVolume(muted ? 1 : 0);
                  _armHideTimer();
                },
              ),
            ),
            if (widget.compact)
              _iconBtn(
                fullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                tooltip: 'ملء الشاشة',
                onPressed: () => fullscreen
                    ? Navigator.of(context).pop()
                    : _openFullscreen(context),
              ),
          ],
        ),
      ),
    );
  }

  Widget _errorFace() {
    return ColoredBox(
      color: const Color(0xFF171D33),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.white70,
                size: 40,
              ),
              const SizedBox(height: 10),
              const Text(
                'مش قادر أشغّل الملف ده',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'ممكن يكون الملف تالف أو الترميز بتاعه غير مدعوم '
                'على الجهاز ده.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('حاول تاني'),
                  ),
                  OutlinedButton.icon(
                    // No FileProvider is declared for the app, so the
                    // system share sheet is the safe way to hand the
                    // file to another player app.
                    onPressed: () =>
                        shareFile(_currentPath, text: 'افتح الملف بتطبيق آخر'),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('افتح بتطبيق آخر'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
