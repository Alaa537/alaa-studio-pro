import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../core/progress_widgets.dart';
import 'thumb_cache.dart';
import 'timeline_logic.dart';
import 'tool_widgets.dart';

/// Trim timeline: a filmstrip (video) or waveform strip (audio) with two
/// draggable handles.
///
/// * The strip is generated once with FFmpeg and cached
///   ([MediaThumbCache]); a shimmer skeleton shows while it is made and
///   a plain gradient strip is the fallback if generation fails.
/// * Handles snap magnetically to half-second marks (and to the file
///   edges) with a light haptic tick when they land on a snap point.
/// * Start/end/duration are shown with tenth-of-a-second precision.
/// * RTL aware: in Arabic layout the start handle sits on the right.
class TrimTimeline extends StatefulWidget {
  const TrimTimeline({
    super.key,
    required this.path,
    required this.durationSec,
    required this.selection,
    required this.onChanged,
    this.isAudio = false,
    this.enabled = true,
  });

  final String path;
  final double durationSec;
  final TrimSelection selection;
  final ValueChanged<TrimSelection> onChanged;
  final bool isAudio;
  final bool enabled;

  @override
  State<TrimTimeline> createState() => _TrimTimelineState();
}

class _TrimTimelineState extends State<TrimTimeline> {
  Future<List<File>>? _frames;
  Future<File?>? _waveform;
  bool? _draggingStart;
  double? _lastSnapped;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TrimTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path ||
        widget.durationSec != oldWidget.durationSec ||
        widget.isAudio != oldWidget.isAudio) {
      _load();
    }
  }

  void _load() {
    if (widget.isAudio) {
      _waveform = MediaThumbCache.waveform(widget.path);
      _frames = null;
    } else {
      _frames = MediaThumbCache.filmstrip(widget.path, widget.durationSec);
      _waveform = null;
    }
  }

  double _fractionAt(double dx, double width, bool rtl) {
    final f = (dx / width).clamp(0.0, 1.0).toDouble();
    return rtl ? 1 - f : f;
  }

  void _dragTo(double dx, double width, bool rtl) {
    final dur = widget.durationSec;
    if (dur <= 0 || !widget.enabled) return;
    final seconds = _fractionAt(dx, width, rtl) * dur;
    final sel = widget.selection;
    _draggingStart ??=
        (seconds - sel.startSec).abs() <= (seconds - sel.endSec).abs();
    final next = _draggingStart!
        ? moveStart(sel, seconds, dur)
        : moveEnd(sel, seconds, dur);
    final handleValue = _draggingStart! ? next.startSec : next.endSec;
    final snapped = snapSeconds(seconds, dur);
    if ((snapped - handleValue).abs() < 0.001 && _lastSnapped != snapped) {
      _lastSnapped = snapped;
      HapticFeedback.selectionClick();
    }
    if (next != sel) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dur = widget.durationSec;
    final sel = dur > 0
        ? clampSelection(
            widget.selection.startSec,
            widget.selection.endSec,
            dur,
          )
        : widget.selection;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final startFrac = dur > 0 ? sel.startSec / dur : 0.0;
            final endFrac = dur > 0 ? sel.endSec / dur : 1.0;
            double xOf(double frac) => rtl ? (1 - frac) * width : frac * width;
            final left = math.min(xOf(startFrac), xOf(endFrac));
            final right = math.max(xOf(startFrac), xOf(endFrac));
            return Semantics(
              label:
                  'شريط القص. البداية ${formatPrecise(sel.startSec)}، '
                  'النهاية ${formatPrecise(sel.endSec)}، '
                  'المدة ${formatPrecise(sel.durationSec)}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: widget.enabled
                    ? (d) {
                        _draggingStart = null;
                        _lastSnapped = null;
                        _dragTo(d.localPosition.dx, width, rtl);
                      }
                    : null,
                onHorizontalDragUpdate: widget.enabled
                    ? (d) => _dragTo(d.localPosition.dx, width, rtl)
                    : null,
                onHorizontalDragEnd: (_) => _draggingStart = null,
                onTapDown: widget.enabled
                    ? (d) {
                        _draggingStart = null;
                        _dragTo(d.localPosition.dx, width, rtl);
                        _draggingStart = null;
                      }
                    : null,
                child: SizedBox(
                  height: 68,
                  child: Stack(
                    children: [
                      Positioned.fill(child: _strip(rtl)),
                      // Dim the parts outside the selection.
                      Positioned(
                        left: 0,
                        width: left,
                        top: 0,
                        bottom: 0,
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                      Positioned(
                        left: right,
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                      // Selection frame.
                      Positioned(
                        left: left,
                        width: math.max(0, right - left),
                        top: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: videoColors.last,
                              width: 2.5,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      _handle(xOf(startFrac), width),
                      _handle(xOf(endFrac), width),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            _timeLabel(theme, 'البداية', sel.startSec),
            _timeLabel(theme, 'النهاية', sel.endSec),
            _timeLabel(theme, 'مدة المقطع', sel.durationSec),
            if (dur > 0) _timeLabel(theme, 'الكل', dur),
          ],
        ),
      ],
    );
  }

  Widget _timeLabel(ThemeData theme, String label, double seconds) {
    return Text.rich(
      TextSpan(
        text: '$label: ',
        style: theme.textTheme.bodySmall,
        children: [
          TextSpan(
            text: formatPrecise(seconds),
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: videoColors.last,
            ),
          ),
        ],
      ),
    );
  }

  Widget _handle(double centerX, double width) {
    const handleWidth = 20.0;
    final left = (centerX - handleWidth / 2).clamp(0.0, width - handleWidth);
    return Positioned(
      left: left.toDouble(),
      top: 0,
      bottom: 0,
      width: handleWidth,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: videoColors),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
        ),
        child: const Icon(
          Icons.drag_indicator_rounded,
          size: 16,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _strip(bool rtl) {
    final radius = BorderRadius.circular(10);
    if (widget.isAudio) {
      return FutureBuilder<File?>(
        future: _waveform,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return SkeletonBox(height: 68, radius: 10);
          }
          final file = snap.data;
          if (file == null) return _fallbackStrip(radius);
          return ClipRRect(
            borderRadius: radius,
            // Waveform reads start→end; mirror it in RTL so the start
            // handle (right side) matches the waveform start.
            child: Transform.scale(
              scaleX: rtl ? -1 : 1,
              child: Image.file(
                file,
                fit: BoxFit.fill,
                width: double.infinity,
                height: 68,
                errorBuilder: (_, _, _) => _fallbackStrip(radius),
              ),
            ),
          );
        },
      );
    }
    return FutureBuilder<List<File>>(
      future: _frames,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SkeletonBox(height: 68, radius: 10);
        }
        final frames = snap.data ?? const <File>[];
        if (frames.isEmpty) return _fallbackStrip(radius);
        final ordered = rtl ? frames.reversed.toList() : frames;
        return ClipRRect(
          borderRadius: radius,
          child: Row(
            children: [
              for (final frame in ordered)
                Expanded(
                  child: Image.file(
                    frame,
                    height: 68,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        ColoredBox(color: AppColors.surface),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _fallbackStrip(BorderRadius radius) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            videoColors.first.withValues(alpha: 0.35),
            videoColors.last.withValues(alpha: 0.35),
          ],
        ),
        borderRadius: radius,
        border: Border.all(color: AppColors.stroke),
      ),
      child: Icon(
        widget.isAudio ? Icons.graphic_eq_rounded : Icons.movie_rounded,
        color: AppColors.muted,
      ),
    );
  }
}
