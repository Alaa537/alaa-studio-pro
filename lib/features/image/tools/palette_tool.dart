import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'composite.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'tool_widgets.dart';

/// img_palette — auto-extracted dominant colors inline (copy hex like
/// v3); the run button saves a shareable palette card through
/// JobManager + ResultScreen.

import 'color_tools.dart' show ColorResultRow;

class PaletteTool extends StatefulWidget {
  const PaletteTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<PaletteTool> createState() => _PaletteToolState();
}

class _PaletteToolState extends State<PaletteTool> {
  List<PaletteColor> _palette = [];
  String? _paletteKey;
  bool _extracting = false;
  String? _error;

  ToolDef get _tool => toolById('img_palette')!;

  void _maybeExtract(String? path, int count) {
    final key = path == null ? null : '$path|$count';
    if (key == null || key == _paletteKey || _extracting) return;
    _paletteKey = key;
    final filePath = path!;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      setState(() {
        _extracting = true;
        _error = null;
      });
      try {
        final result = await compute(opExtractPalette, {
          'bytes': await imageBytes(filePath),
          'count': count,
        });
        if (!mounted || _paletteKey != key) return;
        setState(() {
          _palette = [
            for (final c in (result['colors']! as List).cast<Map>())
              (
                r: c['r']! as int,
                g: c['g']! as int,
                b: c['b']! as int,
                hex: c['hex']! as String,
                share: (c['share']! as num).toDouble(),
              ),
          ];
        });
        AppState.instance.markToolUsed('img_palette');
      } catch (e) {
        if (mounted && _paletteKey == key) {
          setState(() => _error = imageErrorText(e, 'استخراج الألوان'));
        }
      } finally {
        if (mounted) setState(() => _extracting = false);
      }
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
      runLabel: 'حفظ بطاقة الألوان',
      runIcon: Icons.palette_rounded,
      defaultSettings: const {'count': 6},
      settingsBuilder: _settings,
      advancedBuilder: (context, s, files) {
        final count = s.getInt('count', 6);
        return ImageSliderRow(
          label: 'عدد الألوان',
          value: count.toDouble(),
          min: 3,
          max: 12,
          display: '$count',
          onChanged: (v) => s.set('count', v.round()),
        );
      },
      onRun: _run,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final path = files.isEmpty ? null : files.first.path;
    _maybeExtract(path, s.getInt('count', 6));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: path,
          cacheKey: 'palette',
          compare: PreviewCompare.none,
          viewerTitle: 'الصورة',
        ),
        const SizedBox(height: 14),
        if (_extracting)
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text('جارٍ استخراج ألوان الصورة…'),
            ],
          )
        else if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: context.palette.error),
            textAlign: TextAlign.center,
          )
        else if (_palette.isEmpty)
          Text(
            'ألوان صورتك الأساسية هتظهر هنا تلقائيًا.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          )
        else
          for (final c in _palette) ...[
            ColorResultRow(
              color: Color.fromARGB(255, c.r, c.g, c.b),
              hex: c.hex,
              sub:
                  'RGB(${c.r}, ${c.g}, ${c.b}) • '
                  '${(c.share * 100).round()}% من الصورة',
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    if (_palette.isEmpty) {
      showSnack(context, 'استنى استخراج الألوان يخلص الأول', error: true);
      return;
    }
    final palette = List.of(_palette);
    await runImageJob(
      context,
      toolId: 'img_palette',
      title: 'بطاقة ألوان الصورة',
      resultTitle: 'تم حفظ بطاقة الألوان',
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إنشاء بطاقة الألوان…');
        final png = await renderSwatchCard(
          title: 'ألوان صورتك',
          colors: [
            for (final c in palette)
              (
                color: Color.fromARGB(255, c.r, c.g, c.b),
                hex: c.hex,
                sub: '${(c.share * 100).round()}% من الصورة',
              ),
          ],
        );
        return writeJobOutput(ctx, png, 'palette_card', 'png');
      },
    );
  }
}
