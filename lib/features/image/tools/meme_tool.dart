import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/tool_scaffold.dart';
import 'composite.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'tool_widgets.dart';

/// img_meme — top/bottom captions, each draggable by finger over the
/// preview (normalized center). Compositing at natural resolution
/// inside the job, then re-encode to the export format.

class MemeTool extends StatefulWidget {
  const MemeTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<MemeTool> createState() => _MemeToolState();
}

class _MemeToolState extends State<MemeTool> {
  final TextEditingController _topCtrl = TextEditingController();
  final TextEditingController _bottomCtrl = TextEditingController();
  Offset _topCenter = const Offset(0.5, 0.10);
  Offset _bottomCenter = const Offset(0.5, 0.90);

  ToolDef get _tool => toolById('img_meme')!;

  @override
  void initState() {
    super.initState();
    _topCtrl.addListener(_onTextChanged);
    _bottomCtrl.addListener(_onTextChanged);
  }

  void _onTextChanged() => setState(() {});

  @override
  void dispose() {
    _topCtrl.removeListener(_onTextChanged);
    _bottomCtrl.removeListener(_onTextChanged);
    _topCtrl.dispose();
    _bottomCtrl.dispose();
    super.dispose();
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
      runLabel: 'إنشاء الميم',
      runIcon: Icons.sentiment_very_satisfied_rounded,
      defaultSettings: const {'sizePct': 9.0, ...kExportDefaults},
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
    final sizePct = s.getDouble('sizePct', 9);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey:
              'meme|${_topCtrl.text}|${_bottomCtrl.text}|$sizePct|'
              '$_topCenter|$_bottomCenter',
          compare: PreviewCompare.longPress,
          viewerTitle: 'معاينة الميم',
          overlayBuilder: (context, rect, _) => Stack(
            children: [
              draggableTextOverlay(
                imageRect: rect,
                text: _topCtrl.text,
                center: _topCenter,
                sizePct: sizePct,
                color: Colors.white,
                memeStyle: true,
              ),
              draggableTextOverlay(
                imageRect: rect,
                text: _bottomCtrl.text,
                center: _bottomCenter,
                sizePct: sizePct,
                color: Colors.white,
                memeStyle: true,
              ),
            ],
          ),
          // Drag moves whichever caption is nearer to the finger.
          onPanUpdateNormalized: (pos, delta) => setState(() {
            Offset moved(Offset c) => Offset(
              (c.dx + delta.dx).clamp(0.0, 1.0),
              (c.dy + delta.dy).clamp(0.0, 1.0),
            );
            if ((pos - _topCenter).distance <= (pos - _bottomCenter).distance) {
              _topCenter = moved(_topCenter);
            } else {
              _bottomCenter = moved(_bottomCenter);
            }
          }),
        ),
        const SizedBox(height: 8),
        Text(
          'اسحب أي نص بإصبعك لتغيير مكانه.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _topCtrl,
          decoration: const InputDecoration(
            labelText: 'النص اللي فوق',
            hintText: 'مثال: لما الكود يشتغل من أول مرة',
            prefixIcon: Icon(Icons.vertical_align_top_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bottomCtrl,
          decoration: const InputDecoration(
            labelText: 'النص اللي تحت',
            hintText: 'مثال: أنا: مستحيل',
            prefixIcon: Icon(Icons.vertical_align_bottom_rounded),
          ),
        ),
        const SizedBox(height: 8),
        ImageSliderRow(
          label: 'حجم الخط',
          value: sizePct,
          min: 4,
          max: 16,
          display: '${sizePct.round()}%',
          onChanged: (v) => s.set('sizePct', v),
        ),
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final top = _topCtrl.text.trim();
    final bottom = _bottomCtrl.text.trim();
    if (top.isEmpty && bottom.isEmpty) {
      showSnack(context, 'اكتب نص فوق أو تحت الأول', error: true);
      return;
    }
    final input = files.first;
    final sizePct = s.getDouble('sizePct', 9);
    final topCenter = _topCenter;
    final bottomCenter = _bottomCenter;
    final export = readExport(s);
    await runImageJob(
      context,
      toolId: 'img_meme',
      title: 'صانع ميم',
      resultTitle: 'تم إنشاء الميم',
      originalSizeBytes: input.sizeBytes,
      onCommit: widget.onCommit,
      commitInputPath: input.path,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إنشاء الميم…');
        final png = await compositeOnImage(await imageBytes(input.path), (
          canvas,
          size,
        ) {
          paintMemeText(
            canvas,
            size,
            text: top,
            center: topCenter,
            sizePct: sizePct,
          );
          paintMemeText(
            canvas,
            size,
            text: bottom,
            center: bottomCenter,
            sizePct: sizePct,
          );
        });
        if (ctx.isCancelled) throw const JobCancelledException();
        final out = await maybeConvert(
          png,
          format: export.format,
          quality: export.quality,
        );
        return writeJobOutput(ctx, out, 'image_meme', export.format);
      },
    );
  }
}
