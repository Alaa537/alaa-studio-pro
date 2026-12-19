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

/// img_text and img_meme. Text is dragged by finger over the preview
/// (normalized center, simplified annotation overlay); the position
/// presets from v3 remain as quick chips. Compositing happens at natural
/// resolution inside the job, then re-encodes to the export format.

class TextTool extends StatefulWidget {
  const TextTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<TextTool> createState() => _TextToolState();
}

class _TextToolState extends State<TextTool> {
  final TextEditingController _textCtrl = TextEditingController();
  Offset _center = const Offset(0.5, 0.88);
  int _posPreset = 2; // 0 top, 1 center, 2 bottom, -1 dragged

  ToolDef get _tool => toolById('img_text')!;

  @override
  void initState() {
    super.initState();
    _textCtrl.addListener(_onTextChanged);
  }

  void _onTextChanged() => setState(() {});

  @override
  void dispose() {
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(int preset) {
    setState(() {
      _posPreset = preset;
      _center = switch (preset) {
        0 => const Offset(0.5, 0.10),
        1 => const Offset(0.5, 0.5),
        _ => const Offset(0.5, 0.88),
      };
    });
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
      runLabel: 'إضافة النص على الصورة',
      runIcon: Icons.text_fields_rounded,
      defaultSettings: const {
        'sizePct': 7.0,
        'colorArgb': 0xFFFFFFFF,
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
    final sizePct = s.getDouble('sizePct', 7);
    final color = Color(s.getInt('colorArgb', 0xFFFFFFFF));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey:
              'text|${_textCtrl.text}|$sizePct|${color.toARGB32()}|$_center',
          compare: PreviewCompare.longPress,
          viewerTitle: 'معاينة النص',
          overlayBuilder: (context, rect, _) => Stack(
            children: [
              draggableTextOverlay(
                imageRect: rect,
                text: _textCtrl.text,
                center: _center,
                sizePct: sizePct,
                color: color,
              ),
            ],
          ),
          onPanUpdateNormalized: (pos, delta) => setState(() {
            _center = Offset(
              (_center.dx + delta.dx).clamp(0.0, 1.0),
              (_center.dy + delta.dy).clamp(0.0, 1.0),
            );
            _posPreset = -1;
          }),
        ),
        const SizedBox(height: 8),
        Text(
          'اسحب النص بإصبعك لأي مكان على الصورة.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _textCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'النص اللي هيتكتب على الصورة',
            hintText: 'مثال: أحلى يوم في حياتي',
            prefixIcon: Icon(Icons.title_rounded),
          ),
        ),
        const SizedBox(height: 8),
        ImageSliderRow(
          label: 'حجم الخط',
          value: sizePct,
          min: 3,
          max: 16,
          display: '${sizePct.round()}%',
          onChanged: (v) => s.set('sizePct', v),
        ),
        const SizedBox(height: 6),
        const ToolSectionLabel('لون النص'),
        ImageColorRow(
          selected: color,
          onPick: (c) => s.set('colorArgb', c.toARGB32()),
        ),
        const SizedBox(height: 14),
        const ToolSectionLabel('مكان النص'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, label) in [(0, 'فوق'), (1, 'في النص'), (2, 'تحت')])
              ChoiceChip(
                label: Text(label),
                selected: _posPreset == i,
                onSelected: (_) => _applyPreset(i),
              ),
            if (_posPreset == -1) const Chip(label: Text('مكان مخصص بالسحب')),
          ],
        ),
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      showSnack(context, 'اكتب النص الأول', error: true);
      return;
    }
    final input = files.first;
    final sizePct = s.getDouble('sizePct', 7);
    final color = Color(s.getInt('colorArgb', 0xFFFFFFFF));
    final center = _center;
    final export = readExport(s);
    await runImageJob(
      context,
      toolId: 'img_text',
      title: 'كتابة على الصورة',
      resultTitle: 'تمت إضافة النص',
      originalSizeBytes: input.sizeBytes,
      onCommit: widget.onCommit,
      commitInputPath: input.path,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ كتابة النص…');
        final png = await compositeOnImage(
          await imageBytes(input.path),
          (canvas, size) => paintCenteredText(
            canvas,
            size,
            text: text,
            center: center,
            sizePct: sizePct,
            color: color,
          ),
        );
        if (ctx.isCancelled) throw const JobCancelledException();
        final out = await maybeConvert(
          png,
          format: export.format,
          quality: export.quality,
        );
        return writeJobOutput(ctx, out, 'image_text', export.format);
      },
    );
  }
}
