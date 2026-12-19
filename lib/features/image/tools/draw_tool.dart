import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'composite.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'op_tool_shell.dart';
import 'tool_widgets.dart';

/// img_draw — freehand drawing over the preview with multi-step
/// undo/redo of strokes; img_censor — draggable/resizable region that
/// maps to image_ops.censorRegion fractions (sliders kept in advanced).

class DrawTool extends StatefulWidget {
  const DrawTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<DrawTool> createState() => _DrawToolState();
}

class _DrawToolState extends State<DrawTool> {
  final List<DrawStroke> _strokes = [];
  final List<DrawStroke> _redoStrokes = [];
  DrawStroke? _active;
  String? _strokesForPath;

  ToolDef get _tool => toolById('img_draw')!;

  void _syncFile(List<PickedFile> files) {
    final path = files.isEmpty ? null : files.first.path;
    if (path != _strokesForPath) {
      _strokesForPath = path;
      _strokes.clear();
      _redoStrokes.clear();
      _active = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: _tool,
      fileType: FileType.image,
      extensions: kImageExtensions,
      initialFiles: widget.initialFiles,
      fileStepTitle: 'اختر الصورة',
      pickLabel: 'اضغط لاختيار صورة',
      runLabel: 'حفظ الرسم',
      runIcon: Icons.brush_rounded,
      defaultSettings: const {
        'colorArgb': 0xFFFF4D8D,
        'width': 6.0,
        ...kExportDefaults,
      },
      settingsBuilder: _settings,
      advancedBuilder: (context, s, files) =>
          ExportSettingsSection(settings: s),
      onRun: _run,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    _syncFile(files);
    final color = Color(s.getInt('colorArgb', 0xFFFF4D8D));
    final width = s.getDouble('width', 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey: 'draw|${_strokes.length}|${_active?.points.length ?? 0}',
          compare: PreviewCompare.none,
          viewerTitle: 'معاينة الرسم',
          overlayBuilder: (context, rect, _) => Positioned.fromRect(
            rect: rect,
            child: CustomPaint(painter: StrokesPainter(List.of(_strokes))),
          ),
          onPanStartNormalized: (pos) => setState(() {
            // Width stored as fraction of image width (~360px preview in
            // v3); normalized here so it scales to natural resolution.
            _active = DrawStroke(color, width / 360)..points.add(pos);
            _strokes.add(_active!);
            _redoStrokes.clear();
          }),
          onPanUpdateNormalized: (pos, delta) =>
              setState(() => _active?.points.add(pos)),
          onPanEnd: () => _active = null,
          onTapNormalized: (pos) => setState(() {
            _strokes.add(DrawStroke(color, width / 360)..points.add(pos));
            _redoStrokes.clear();
          }),
        ),
        const SizedBox(height: 8),
        Text(
          'ارسم بإصبعك على الصورة.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        ImageColorRow(
          selected: color,
          onPick: (c) => s.set('colorArgb', c.toARGB32()),
        ),
        const SizedBox(height: 8),
        ImageSliderRow(
          label: 'سماكة القلم',
          value: width,
          min: 2,
          max: 24,
          display: '${width.round()}',
          onChanged: (v) => s.set('width', v),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _strokes.isEmpty
                  ? null
                  : () =>
                        setState(() => _redoStrokes.add(_strokes.removeLast())),
              icon: const Icon(Icons.undo_rounded),
              label: const Text('تراجع عن آخر خط'),
            ),
            OutlinedButton.icon(
              onPressed: _redoStrokes.isEmpty
                  ? null
                  : () =>
                        setState(() => _strokes.add(_redoStrokes.removeLast())),
              icon: const Icon(Icons.redo_rounded),
              label: const Text('إعادة الخط'),
            ),
            OutlinedButton.icon(
              onPressed: _strokes.isEmpty
                  ? null
                  : () => setState(() {
                      _redoStrokes.addAll(_strokes.reversed);
                      _strokes.clear();
                    }),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('مسح الرسم كله'),
            ),
          ],
        ),
        if (_strokes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '${_strokes.length} خط مرسوم — اضغط «حفظ الرسم» تحت للتطبيق.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    if (_strokes.isEmpty) {
      showSnack(context, 'ارسم حاجة الأول', error: true);
      return;
    }
    final input = files.first;
    final strokes = _strokes.map((e) => e.copy()).toList();
    final export = readExport(s);
    await runImageJob(
      context,
      toolId: 'img_draw',
      title: 'رسم وتوقيع',
      resultTitle: 'تم حفظ الرسم',
      originalSizeBytes: input.sizeBytes,
      onCommit: widget.onCommit,
      commitInputPath: input.path,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ حفظ الرسم…');
        final png = await compositeOnImage(
          await imageBytes(input.path),
          (canvas, size) => paintStrokes(canvas, strokes, size),
        );
        if (ctx.isCancelled) throw const JobCancelledException();
        final out = await maybeConvert(
          png,
          format: export.format,
          quality: export.quality,
        );
        return writeJobOutput(ctx, out, 'image_drawn', export.format);
      },
    );
  }
}

class CensorTool extends StatefulWidget {
  const CensorTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<CensorTool> createState() => _CensorToolState();
}

class _CensorToolState extends State<CensorTool> {
  bool _resizing = false;

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_censor',
      runLabel: 'إخفاء الجزء',
      runIcon: Icons.blur_on_rounded,
      initialFiles: widget.initialFiles,
      onCommit: widget.onCommit,
      defaults: const {
        'mode': 0,
        'x': 0.25,
        'y': 0.2,
        'w': 0.5,
        'h': 0.35,
        'strength': 16.0,
        ...kExportDefaults,
      },
      op: opCensorRegion,
      prefix: 'image_censored',
      resultTitle: 'تم إخفاء الجزء الحساس',
      stage: 'جارٍ إخفاء الجزء…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'xFrac': s.getDouble('x', 0.25),
        'yFrac': s.getDouble('y', 0.2),
        'wFrac': s.getDouble('w', 0.5),
        'hFrac': s.getDouble('h', 0.35),
        'mode': s.getInt('mode', 0),
        'strength': s.getDouble('strength', 16).round(),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: _settings,
      advancedExtraBuilder: _advanced,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final mode = CensorMode.values[s.getInt('mode', 0).clamp(0, 1)];
    final x = s.getDouble('x', 0.25);
    final y = s.getDouble('y', 0.2);
    final w = s.getDouble('w', 0.5);
    final h = s.getDouble('h', 0.35);
    final strength = s.getDouble('strength', 16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey: 'censor|${mode.index}|$x|$y|$w|$h|$strength',
          compare: PreviewCompare.longPress,
          viewerTitle: 'معاينة الإخفاء',
          render: (proxy) => compute(opCensorRegion, {
            'bytes': proxy.bytes,
            'xFrac': x,
            'yFrac': y,
            'wFrac': w,
            'hFrac': h,
            'mode': mode.index,
            'strength': strength.round(),
            'format': 'jpg',
            'quality': 85,
          }),
          overlayBuilder: (context, rect, _) => Positioned(
            left: rect.left + x * rect.width,
            top: rect.top + y * rect.height,
            width: w * rect.width,
            height: h * rect.height,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: context.palette.gold, width: 2.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: context.palette.gold,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(8),
                      bottomRight: Radius.circular(4),
                    ),
                  ),
                  child: const Icon(
                    Icons.open_in_full_rounded,
                    size: 14,
                    color: Colors.black87,
                  ),
                ),
              ),
            ),
          ),
          onPanStartNormalized: (pos) {
            // Near the bottom-right corner = resize, elsewhere = move.
            _resizing =
                (pos.dx - (x + w)).abs() < 0.09 &&
                (pos.dy - (y + h)).abs() < 0.09;
          },
          onPanUpdateNormalized: (pos, delta) {
            if (_resizing) {
              s.set('w', (pos.dx - x).clamp(0.05, 1 - x));
              s.set('h', (pos.dy - y).clamp(0.05, 1 - y));
            } else {
              s.set('x', (x + delta.dx).clamp(0.0, 1 - w));
              s.set('y', (y + delta.dy).clamp(0.0, 1 - h));
            }
          },
        ),
        const SizedBox(height: 8),
        Text(
          'اسحب المستطيل لمكانه، واسحب ركنه الذهبي لتغيير حجمه.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('موزاييك (بكسلة)'),
              selected: mode == CensorMode.pixelate,
              onSelected: (_) => s.set('mode', CensorMode.pixelate.index),
            ),
            ChoiceChip(
              label: const Text('تمويه قوي'),
              selected: mode == CensorMode.blur,
              onSelected: (_) => s.set('mode', CensorMode.blur.index),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ImageSliderRow(
          label: 'قوة الإخفاء',
          value: strength,
          min: 4,
          max: 40,
          display: '${strength.round()}',
          onChanged: (v) => s.set('strength', v),
        ),
      ],
    );
  }

  Widget _advanced(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    String pct(double v) => '${(v * 100).round()}%';
    Widget row(String label, String key, double fallback, double max) {
      final v = s.getDouble(key, fallback);
      return ImageSliderRow(
        label: label,
        value: v,
        min: key == 'w' || key == 'h' ? 0.05 : 0,
        max: max,
        display: pct(v),
        onChanged: (nv) => s.set(key, nv),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToolSectionLabel('مكان وحجم المنطقة بدقة'),
        row('من الشمال', 'x', 0.25, 0.9),
        row('من فوق', 'y', 0.2, 0.9),
        row('العرض', 'w', 0.5, 1),
        row('الارتفاع', 'h', 0.35, 1),
      ],
    );
  }
}
