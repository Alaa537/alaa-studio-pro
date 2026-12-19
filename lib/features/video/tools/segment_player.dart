import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../app/tokens.dart';
import 'timeline_logic.dart';
import 'tool_widgets.dart';

/// Preview player for the trim tools: plays only the selected slice and
/// loops between its two handles («شغّل الجزء المحدد»).
///
/// This is a small dedicated player because `ProPlayer` (core/player)
/// does not expose its controller, so seeking/looping a sub-range from
/// outside is not possible without modifying it. If ProPlayer gains an
/// external controller API, this widget can be replaced by it.
class SegmentPlayer extends StatefulWidget {
  const SegmentPlayer({
    super.key,
    required this.path,
    required this.selection,
    this.isAudio = false,
  });

  final String path;
  final TrimSelection selection;
  final bool isAudio;

  @override
  State<SegmentPlayer> createState() => _SegmentPlayerState();
}

class _SegmentPlayerState extends State<SegmentPlayer> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _loopingSegment = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(SegmentPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path) {
      _loopingSegment = false;
      _ready = false;
      _failed = false;
      final old = _controller;
      _controller = null;
      old?.removeListener(_onTick);
      unawaited(old?.dispose());
      _init();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    unawaited(_controller?.dispose());
    super.dispose();
  }

  Future<void> _init() async {
    final controller = VideoPlayerController.file(File(widget.path));
    _controller = controller;
    try {
      await controller.initialize();
    } catch (_) {
      if (mounted && _controller == controller) {
        setState(() => _failed = true);
      }
      return;
    }
    if (!mounted || _controller != controller) {
      await controller.dispose();
      return;
    }
    controller.addListener(_onTick);
    setState(() => _ready = true);
  }

  void _onTick() {
    final c = _controller;
    if (c == null || !_loopingSegment || !c.value.isPlaying) return;
    final posSec = c.value.position.inMilliseconds / 1000;
    if (posSec >= widget.selection.endSec - 0.03 ||
        posSec < widget.selection.startSec - 0.5) {
      unawaited(
        c.seekTo(
          Duration(milliseconds: (widget.selection.startSec * 1000).round()),
        ),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleSegment() async {
    final c = _controller;
    if (c == null || !_ready) return;
    if (_loopingSegment && c.value.isPlaying) {
      await c.pause();
      if (mounted) setState(() => _loopingSegment = false);
      return;
    }
    await c.seekTo(
      Duration(milliseconds: (widget.selection.startSec * 1000).round()),
    );
    await c.play();
    if (mounted) setState(() => _loopingSegment = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _controller;
    final playing = _loopingSegment && (c?.value.isPlaying ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.isAudio)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: (_ready && c != null)
                  ? c.value.aspectRatio.clamp(0.4, 2.4)
                  : 16 / 9,
              child: ColoredBox(
                color: Colors.black,
                child: _failed
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'المعاينة غير متاحة للصيغة دي، بس القص هيشتغل عادي',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ),
                      )
                    : (_ready && c != null)
                    ? VideoPlayer(c)
                    : const Center(child: CircularProgressIndicator()),
              ),
            ),
          ),
        if (widget.isAudio && _failed)
          const WarningText(
            'المعاينة الصوتية غير متاحة للصيغة دي، بس القص هيشتغل عادي.',
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: (_ready && !_failed) ? _toggleSegment : null,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(playing ? 'إيقاف الجزء' : 'شغّل الجزء المحدد'),
              style: FilledButton.styleFrom(
                backgroundColor: videoColors.last,
                foregroundColor: Colors.white,
              ),
            ),
            if (_ready && c != null)
              Text(
                'الموضع: ${formatPrecise(c.value.position.inMilliseconds / 1000)}',
                style: theme.textTheme.bodySmall,
              ),
            Text(
              'هيتكرر بين المقبضين (${formatPrecise(math.max(0, widget.selection.durationSec))})',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ],
    );
  }
}
