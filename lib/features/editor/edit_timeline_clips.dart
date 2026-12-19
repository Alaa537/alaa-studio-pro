part of 'edit_timeline.dart';

/// كتل المقاطع وشريط الإطارات والمقابض وصف العناصر/الموسيقى.
extension _EditTimelineClips on _EditTimelineState {
  Widget _clipsRow(AppPalette palette) {
    final project = widget.project;
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < project.clips.length; i++)
            _clipBlock(palette, project.clips[i], i),
        ],
      ),
    );
  }

  Widget _clipBlock(AppPalette palette, EditClip clip, int index) {
    final width = math.max(28.0, clip.outputDurationSec * _pxPerSec);
    final selected = clip.id == widget.selectedClipId;
    final block = Container(
      width: width,
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected ? palette.gold : palette.stroke,
          width: selected ? 2.4 : 1,
        ),
        color: palette.surface,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _filmstrip(clip),
          Positioned(
            left: 4,
            bottom: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${formatPrecise(clip.outputDurationSec)}'
                '${clip.speed != 1 ? ' • ${clip.speed}x' : ''}'
                '${clip.reversed ? ' • عكس' : ''}'
                '${clip.freezeSec > 0 ? ' • تجميد' : ''}',
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
            ),
          ),
          if (selected) ...[
            _handle(palette, clip, isStart: true),
            _handle(palette, clip, isStart: false),
          ],
        ],
      ),
    );
    return DragTarget<int>(
      onAcceptWithDetails: (details) =>
          widget.onMoveClip(details.data, index),
      builder: (context, candidate, _) => LongPressDraggable<int>(
        data: index,
        feedback: Material(
          color: Colors.transparent,
          child: Opacity(opacity: 0.85, child: block),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: block),
        child: GestureDetector(
          onTap: () => widget.onSelectClip(clip.id),
          child: block,
        ),
      ),
    );
  }

  Widget _filmstrip(EditClip clip) {
    return FutureBuilder<List<File>>(
      future: _frames,
      builder: (context, snapshot) {
        final frames = snapshot.data;
        if (frames == null) {
          return const Shimmer(
            child: ColoredBox(color: Color(0xFF2A3358)),
          );
        }
        if (frames.isEmpty) {
          return const ColoredBox(color: Color(0xFF2A3358));
        }
        final duration = widget.project.sourceDurationSec;
        final times = frameTimes(duration, frames.length);
        final inClip = <File>[
          for (var i = 0; i < frames.length; i++)
            if (times[i] >= clip.sourceStartSec &&
                times[i] <= clip.sourceEndSec)
              frames[i],
        ];
        final shown = inClip.isEmpty ? [frames.first] : inClip;
        return Row(
          children: [
            for (final frame in shown)
              Expanded(
                child: Image.file(
                  frame,
                  fit: BoxFit.cover,
                  height: 64,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: Color(0xFF2A3358)),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _handle(AppPalette palette, EditClip clip, {required bool isStart}) {
    return Positioned(
      left: isStart ? 0 : null,
      right: isStart ? null : 0,
      top: 0,
      bottom: 0,
      width: 18,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) {
          // تحويل حركة الإصبع على خط الإخراج إلى زمن مصدر.
          final deltaSource =
              details.delta.dx / _pxPerSec * clip.speed;
          final duration = widget.project.sourceDurationSec;
          if (isStart) {
            var start = clip.sourceStartSec + deltaSource;
            start = snapSeconds(start, duration);
            start = start.clamp(
              0,
              math.max(0, clip.sourceEndSec - kMinClipSec),
            );
            if ((start - clip.sourceStartSec).abs() > 0.001) {
              HapticFeedback.selectionClick();
              widget.onTrimClip(clip, start.toDouble(), clip.sourceEndSec);
            }
          } else {
            var end = clip.sourceEndSec + deltaSource;
            end = snapSeconds(end, duration);
            end = end.clamp(
              clip.sourceStartSec + kMinClipSec,
              math.max(clip.sourceStartSec + kMinClipSec, duration),
            );
            if ((end - clip.sourceEndSec).abs() > 0.001) {
              HapticFeedback.selectionClick();
              widget.onTrimClip(clip, clip.sourceStartSec, end.toDouble());
            }
          }
        },
        onHorizontalDragEnd: (_) => widget.onTrimEnd(),
        child: Container(
          color: palette.gold.withValues(alpha: 0.9),
          child: const Icon(
            Icons.drag_indicator_rounded,
            size: 14,
            color: Colors.black,
          ),
        ),
      ),
    );
  }

  Widget _elementsRow(AppPalette palette) {
    final project = widget.project;
    if (project.elements.isEmpty && project.music == null) {
      return const SizedBox(height: 8);
    }
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: SizedBox(
        height: 22,
        child: Stack(
          children: [
            for (final element in project.elements)
              Positioned(
                left: element.startSec * _pxPerSec,
                width: math.max(
                  14.0,
                  (element.endSec - element.startSec) * _pxPerSec,
                ),
                top: 0,
                height: 10,
                child: Container(
                  decoration: BoxDecoration(
                    color: palette.info.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            if (project.music != null)
              Positioned(
                left: project.music!.timelineStartSec * _pxPerSec,
                right: 12,
                top: 12,
                height: 10,
                child: Container(
                  decoration: BoxDecoration(
                    color: palette.success.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
