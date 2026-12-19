import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart' show formatDuration;

/// Animated equalizer bars for the audio face of ProPlayer. Bars dance
/// while [playing] and freeze (dimmed) when paused. Purely decorative —
/// heights are synthetic, not a real waveform of the file.
class AudioWaveBars extends StatefulWidget {
  const AudioWaveBars({super.key, required this.playing, this.color});
  final bool playing;
  final Color? color;

  @override
  State<AudioWaveBars> createState() => _AudioWaveBarsState();
}

class _AudioWaveBarsState extends State<AudioWaveBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _anim.repeat();
  }

  @override
  void didUpdateWidget(AudioWaveBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_anim.isAnimating) {
      _anim.repeat();
    } else if (!widget.playing && _anim.isAnimating) {
      _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Colors.white;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        const bars = 27;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < bars; i++) ...[
              if (i > 0) const SizedBox(width: 3.5),
              _bar(i, bars, color),
            ],
          ],
        );
      },
    );
  }

  Widget _bar(int i, int total, Color color) {
    final t = _anim.value * 2 * math.pi;
    // Layered sines + a center-weighted envelope so it feels musical.
    final envelope = 1 - (i - total / 2).abs() / (total / 2) * 0.55;
    final wave =
        (math.sin(t + i * 0.55) * 0.5 +
                math.sin(t * 1.7 + i * 1.3) * 0.3 +
                math.sin(t * 0.6 + i * 0.2) * 0.2)
            .abs();
    final height = widget.playing
        ? 8 + wave * 52 * envelope
        : 8 + envelope * 10;
    return Container(
      width: 4,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            color.withValues(alpha: widget.playing ? 0.55 : 0.3),
            color.withValues(alpha: widget.playing ? 1 : 0.45),
          ],
        ),
        borderRadius: BorderRadius.circular(99),
      ),
    );
  }
}

/// One colored dot on the seek bar (a player bookmark).
class SeekMarker {
  const SeekMarker(this.position, this.color);
  final Duration position;
  final Color color;
}

/// Seek slider with a floating time bubble above the thumb while dragging.
/// Always laid out LTR (media timelines stay LTR even in the Arabic RTL UI).
/// Optional [markers] draw colored bookmark dots on the track, and
/// [regionStart]/[regionEnd] shade an A-B loop region.
class SeekBarWithBubble extends StatefulWidget {
  const SeekBarWithBubble({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.onDragStart,
    this.onDragEnd,
    this.markers = const [],
    this.regionStart,
    this.regionEnd,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;
  final List<SeekMarker> markers;
  final Duration? regionStart;
  final Duration? regionEnd;

  @override
  State<SeekBarWithBubble> createState() => _SeekBarWithBubbleState();
}

class _SeekBarWithBubbleState extends State<SeekBarWithBubble> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds.toDouble();
    final valueMs = (_dragMs ?? widget.position.inMilliseconds.toDouble())
        .clamp(0.0, totalMs <= 0 ? 1.0 : totalMs);
    final fraction = totalMs <= 0 ? 0.0 : valueMs / totalMs;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Slider thumb travels inside ~12px padding on each side.
          final trackWidth = constraints.maxWidth - 24;
          final bubbleX = 12 + trackWidth * fraction;
          double xFor(Duration d) => totalMs <= 0
              ? 12
              : 12 + trackWidth * (d.inMilliseconds / totalMs).clamp(0.0, 1.0);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // A-B region shading + bookmark dots, under the slider
              // thumb but over the track (slider is transparent there
              // only visually; dots sit centered on the track line).
              if (widget.regionStart != null &&
                  widget.regionEnd != null &&
                  totalMs > 0)
                Positioned(
                  left: xFor(widget.regionStart!),
                  width: (xFor(widget.regionEnd!) - xFor(widget.regionStart!))
                      .clamp(2.0, constraints.maxWidth),
                  top: 21,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00D4FF).withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              for (final marker in widget.markers)
                if (totalMs > 0)
                  Positioned(
                    left: xFor(marker.position) - 4,
                    top: 20,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: marker.color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.black54, width: 1),
                      ),
                    ),
                  ),
              if (_dragMs != null)
                Positioned(
                  left: (bubbleX - 34).clamp(0.0, constraints.maxWidth - 68),
                  top: -34,
                  child: Container(
                    width: 68,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      formatDuration(Duration(milliseconds: valueMs.round())),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3.5,
                  thumbShape: RoundSliderThumbShape(
                    enabledThumbRadius: _dragMs != null ? 9 : 6.5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 16,
                  ),
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.35),
                  thumbColor: Colors.white,
                  overlayColor: Colors.white.withValues(alpha: 0.18),
                ),
                child: Slider(
                  value: valueMs,
                  min: 0,
                  max: totalMs <= 0 ? 1 : totalMs,
                  onChangeStart: totalMs <= 0
                      ? null
                      : (v) {
                          setState(() => _dragMs = v);
                          widget.onDragStart?.call();
                        },
                  onChanged: totalMs <= 0
                      ? null
                      : (v) => setState(() => _dragMs = v),
                  onChangeEnd: totalMs <= 0
                      ? null
                      : (v) {
                          widget.onSeek(Duration(milliseconds: v.round()));
                          setState(() => _dragMs = null);
                          widget.onDragEnd?.call();
                        },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Side ripple shown after a double-tap seek.
class SeekFlash extends StatelessWidget {
  const SeekFlash({super.key, required this.forward, this.seconds = 10});
  final bool forward;
  final int seconds;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: (1 - t).clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.85 + t * 0.45, child: child),
      ),
      child: Container(
        width: 104,
        height: 104,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.45),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              forward ? Icons.forward_10_rounded : Icons.replay_10_rounded,
              color: Colors.white,
              size: 40,
            ),
            Text(
              '$seconds ثواني',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
