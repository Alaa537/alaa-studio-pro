part of 'pro_player.dart';

/// Unified gesture handling for [_ProPlayerState] plus the overlays
/// those gestures drive (seek bubble, lock, captions, next badge).
///
/// One scale recognizer handles everything drag-like:
/// - 2 pointers: pinch zoom + pan (if enabled),
/// - 1 pointer while zoomed: pan,
/// - 1 pointer, mostly horizontal: seek drag with target/delta bubble,
/// - 1 pointer, mostly vertical: volume (right half) / brightness
///   (left half), as before.
/// Tap / double-tap / long-press stay on the same GestureDetector.
/// The detector sits UNDER the controls layer, so the seek slider and
/// buttons always win their own touches.
extension _ProPlayerGestures on _ProPlayerState {
  void _onScaleStart(ScaleStartDetails d) {
    _gestureMode = 0;
    if (widget.compact || _locked.value || !_ready) return;
    _gestureStartFocal = d.localFocalPoint;
    _gestureStartPosition = _c?.value.position ?? Duration.zero;
    _pinchStartScale = _zoom.value.$1;
    _pinchStartOffset = _zoom.value.$2;
    _pinchStartFocal = d.localFocalPoint;
    _hideTimer?.cancel();
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (widget.compact || _locked.value || !_ready) return;
    final c = _c;
    if (c == null) return;

    // Pinch zoom (2+ pointers).
    if (d.pointerCount >= 2) {
      if (!_s.pinchZoomGesture || _isAudio) return;
      _gestureMode = 3;
      final scale = (_pinchStartScale * d.scale).clamp(1.0, 4.0);
      final pan = d.localFocalPoint - _pinchStartFocal;
      _zoom.value = (scale, _clampZoomOffset(_pinchStartOffset + pan, scale));
      return;
    }

    final delta = d.localFocalPoint - _gestureStartFocal;

    // Pan while zoomed in.
    if (_zoom.value.$1 > 1.01 && _s.pinchZoomGesture && !_isAudio) {
      if (_gestureMode == 0 && delta.distance > 6) {
        _gestureMode = 4;
        _pinchStartOffset = _zoom.value.$2;
        _pinchStartFocal = d.localFocalPoint;
      }
      if (_gestureMode == 4) {
        final pan = d.localFocalPoint - _pinchStartFocal;
        _zoom.value = (
          _zoom.value.$1,
          _clampZoomOffset(_pinchStartOffset + pan, _zoom.value.$1),
        );
      }
      return;
    }

    // Classify a fresh 1-pointer drag by its dominant axis.
    if (_gestureMode == 0) {
      if (delta.distance < 14) return;
      if (delta.dx.abs() >= delta.dy.abs()) {
        if (!_s.horizontalSeekGesture) return;
        _gestureMode = 1;
      } else {
        if (!_s.verticalLevelGesture) return;
        _gestureMode = 2;
        _gestureLevelIsVolume = _gestureStartFocal.dx >= _surfaceWidth / 2;
        // Refresh from the system so the gesture starts from reality.
        if (_gestureLevelIsVolume) {
          NativeBridge.getVolume().then((v) {
            if (v >= 0 && !_disposed) _volume = v;
          });
        } else {
          NativeBridge.getBrightness().then((v) {
            if (!_disposed) _brightness = v >= 0 ? v : 0.5;
          });
        }
        _showLevel();
      }
    }

    if (_gestureMode == 1) {
      final durationSec = c.value.duration.inMilliseconds / 1000.0;
      final deltaSec = seekDeltaSecondsForDrag(
        dxPx: delta.dx,
        widthPx: _surfaceWidth,
        durationSec: durationSec,
      );
      var target =
          _gestureStartPosition +
          Duration(milliseconds: (deltaSec * 1000).round());
      if (target < Duration.zero) target = Duration.zero;
      if (target > c.value.duration) target = c.value.duration;
      final shownDelta =
          (target - _gestureStartPosition).inMilliseconds ~/ 1000;
      _seekDrag.value = (target, shownDelta);
    } else if (_gestureMode == 2) {
      // Vertical movement since the last update event.
      final step = -d.focalPointDelta.dy / 220; // ~220px = full range
      if (_gestureLevelIsVolume) {
        _volume = (_volume + step).clamp(0.0, 1.0);
        NativeBridge.setVolume(_volume);
      } else {
        _brightness = (_brightness + step).clamp(0.01, 1.0);
        NativeBridge.setBrightness(_brightness);
      }
      _showLevel();
    }
  }

  void _onScaleEnd(ScaleEndDetails d) {
    final mode = _gestureMode;
    _gestureMode = 0;
    if (mode == 1) {
      final drag = _seekDrag.value;
      _seekDrag.value = null;
      if (drag != null && _c != null) {
        _c!.seekTo(drag.$1);
        _endHandled = false;
      }
    } else if (mode == 2) {
      _levelTimer?.cancel();
      _levelTimer = Timer(const Duration(milliseconds: 800), () {
        if (!_disposed) _level.value = null;
      });
    } else if (mode == 3 && _zoom.value.$1 <= 1.01) {
      _zoom.value = (1, Offset.zero);
    }
    _armHideTimer();
  }

  Offset _clampZoomOffset(Offset offset, double scale) {
    if (scale <= 1) return Offset.zero;
    final maxX = _surfaceSize.width * (scale - 1) / 2;
    final maxY = _surfaceSize.height * (scale - 1) / 2;
    return Offset(offset.dx.clamp(-maxX, maxX), offset.dy.clamp(-maxY, maxY));
  }

  void _showLevel() {
    _level.value = (
      _gestureLevelIsVolume,
      _gestureLevelIsVolume ? _volume : _brightness,
    );
  }

  // ------------------------------------------------------------ overlays
  /// Center bubble while horizontal-drag seeking: target time + delta.
  Widget _seekDragBubble() => ValueListenableBuilder<(Duration, int)?>(
    valueListenable: _seekDrag,
    builder: (context, drag, _) {
      if (drag == null) return const SizedBox.shrink();
      final (target, deltaSec) = drag;
      final sign = deltaSec > 0 ? '+' : '';
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  formatDuration(target),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                deltaSec == 0 ? 'نفس الموضع' : '$sign$deltaSec ثانية',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    },
  );

  /// Locked state: only a lock button; a long press unlocks, a tap
  /// explains. Everything else is inert.
  Widget _lockOverlay() {
    return Align(
      alignment: const Alignment(0, -0.72),
      child: GestureDetector(
        onTap: () => _showNote('الأزرار مقفولة — اضغط مطولًا على القفل للفتح'),
        onLongPress: () {
          AppState.instance.tap();
          _locked.value = false;
          _controls.value = true;
          _armHideTimer();
          _showNote('اتفتح قفل الأزرار');
        },
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.5),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: const Icon(Icons.lock_rounded, color: Colors.white, size: 26),
        ),
      ),
    );
  }

  /// Styled closed-caption text (SRT/VTT) over the video.
  Widget _captionLayer(VideoPlayerController c) {
    return ValueListenableBuilder<PlayerSettings>(
      valueListenable: _settings,
      builder: (context, s, _) => ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: c,
        builder: (context, v, _) {
          final text = stripCaptionTags(v.caption.text);
          if (text.isEmpty) return const SizedBox.shrink();
          return Align(
            alignment: s.captionAtTop
                ? const Alignment(0, -0.82)
                : const Alignment(0, 0.78),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(
                    alpha: s.captionBackgroundOpacity,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(
                      kCaptionColorOptions[s.captionColorIndex.clamp(
                        0,
                        kCaptionColorOptions.length - 1,
                      )],
                    ),
                    fontSize: s.captionFontSize,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// «التالي» badge in the last 10 seconds of a playlist item.
  /// Tapping it skips to the next item immediately.
  Widget _nextBadge(VideoPlayerController c) {
    if (!_isPlaylist || widget.compact) return const SizedBox.shrink();
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (context, v, _) {
        final next = playlistNextIndex(
          current: _queueIndex,
          order: _order,
          repeat: _s.repeatMode,
        );
        if (next == null || next == _queueIndex) {
          return const SizedBox.shrink();
        }
        final remaining = v.duration - v.position;
        if (v.duration <= Duration.zero ||
            remaining > const Duration(seconds: 10) ||
            remaining < Duration.zero ||
            _sleep.value == PlayerSleepOption.endOfFile) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: const Alignment(0.92, 0.55),
          child: Material(
            color: Colors.black.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _loadItem(next),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.skip_next_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        'التالي: ${_queue[next].displayName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
