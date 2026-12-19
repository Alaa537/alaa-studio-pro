/// تايم لاين الاستوديو: إطارات مكاشة (MediaThumbCache) مع Shimmer أثناء
/// التحميل، مقاطع قابلة للتحديد والقص بمقبضين مغناطيسيين، إعادة ترتيب
/// بالسحب المطوّل، زوم، مسطرة وقت دقيق وعلامات وخط تشغيل.
/// اتجاه الزمن شمال→يمين كأغلب محررات الفيديو حتى داخل واجهة RTL.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/progress_widgets.dart';
import '../video/tools/thumb_cache.dart';
import '../video/tools/timeline_logic.dart';
import 'edit_ops.dart';
import 'edit_project_doc.dart';

part 'edit_timeline_clips.dart';

class EditTimeline extends StatefulWidget {
  const EditTimeline({
    super.key,
    required this.project,
    required this.playheadSec,
    required this.selectedClipId,
    required this.onSelectClip,
    required this.onSeek,
    required this.onTrimClip,
    required this.onTrimEnd,
    required this.onMoveClip,
  });

  final EditProject project;
  final double playheadSec;
  final String? selectedClipId;
  final ValueChanged<String> onSelectClip;
  final ValueChanged<double> onSeek;

  /// قصّ حي أثناء سحب المقبض (يُدمج في خطوة تراجع واحدة بالشاشة).
  final void Function(EditClip clip, double startSec, double endSec)
      onTrimClip;
  final VoidCallback onTrimEnd;
  final void Function(int from, int to) onMoveClip;

  @override
  State<EditTimeline> createState() => _EditTimelineState();
}

class _EditTimelineState extends State<EditTimeline> {
  final _scroll = ScrollController();
  double _pxPerSec = 42;
  Future<List<File>>? _frames;
  double _scaleStartPx = 42;

  @override
  void initState() {
    super.initState();
    _loadFrames();
  }

  @override
  void didUpdateWidget(EditTimeline old) {
    super.didUpdateWidget(old);
    if (old.project.sourcePath != widget.project.sourcePath) _loadFrames();
    _followPlayhead();
  }

  void _loadFrames() {
    _frames = MediaThumbCache.filmstrip(
      widget.project.sourcePath,
      widget.project.sourceDurationSec,
    );
  }

  void _followPlayhead() {
    if (!_scroll.hasClients) return;
    final x = widget.playheadSec * _pxPerSec;
    final view = _scroll.position.viewportDimension;
    final offset = _scroll.offset;
    if (x < offset || x > offset + view - 40) {
      _scroll.animateTo(
        math.max(0, x - view * 0.3),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final project = widget.project;
    final totalWidth = math.max(
      200.0,
      project.outputDurationSec * _pxPerSec + 24,
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'تصغير التايم لاين',
                icon: const Icon(Icons.zoom_out_rounded, size: 20),
                onPressed: () => setState(
                  () => _pxPerSec = (_pxPerSec / 1.4).clamp(10, 220),
                ),
              ),
              IconButton(
                tooltip: 'تكبير التايم لاين',
                icon: const Icon(Icons.zoom_in_rounded, size: 20),
                onPressed: () => setState(
                  () => _pxPerSec = (_pxPerSec * 1.4).clamp(10, 220),
                ),
              ),
              const Spacer(),
              Text(
                '${formatPrecise(widget.playheadSec)} / '
                '${formatPrecise(project.outputDurationSec)}',
                style: TextStyle(
                  color: palette.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          GestureDetector(
            onScaleStart: (_) => _scaleStartPx = _pxPerSec,
            onScaleUpdate: (details) {
              if (details.pointerCount < 2) return;
              setState(
                () => _pxPerSec =
                    (_scaleStartPx * details.scale).clamp(10, 220),
              );
            },
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ruler(palette),
                        const SizedBox(height: 6),
                        _clipsRow(palette),
                        const SizedBox(height: 4),
                        _elementsRow(palette),
                      ],
                    ),
                    Positioned(
                      left: 12 + widget.playheadSec * _pxPerSec,
                      top: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Container(
                          width: 2,
                          color: palette.gold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ruler(AppPalette palette) {
    final project = widget.project;
    final step = _pxPerSec > 90
        ? 1.0
        : _pxPerSec > 40
        ? 2.0
        : _pxPerSec > 18
        ? 5.0
        : 10.0;
    final marks = <Widget>[];
    for (var t = 0.0; t <= project.outputDurationSec; t += step) {
      marks.add(
        Positioned(
          left: 12 + t * _pxPerSec,
          top: 0,
          child: Text(
            formatPrecise(t),
            style: TextStyle(color: palette.muted, fontSize: 10),
          ),
        ),
      );
    }
    for (final marker in project.markers) {
      marks.add(
        Positioned(
          left: 12 + marker.atSec * _pxPerSec - 6,
          top: 14,
          child: GestureDetector(
            onTap: () => widget.onSeek(marker.atSec),
            child: Icon(
              Icons.bookmark_rounded,
              size: 14,
              color: palette.gold,
            ),
          ),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) => _seekAt(d.localPosition.dx),
      onHorizontalDragUpdate: (d) => _seekAt(d.localPosition.dx),
      child: SizedBox(
        height: 30,
        width: double.infinity,
        child: Stack(children: marks),
      ),
    );
  }

  void _seekAt(double dx) {
    final sec = (dx - 12) / _pxPerSec;
    widget.onSeek(
      sec.clamp(0, widget.project.outputDurationSec).toDouble(),
    );
  }
}
