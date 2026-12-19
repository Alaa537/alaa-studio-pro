import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

/// img_color_picker and img_palette — analysis tools. Results show
/// inline (tap to sample / auto-extracted palette, copy hex like v3);
/// the run button saves a shareable color card through JobManager +
/// ResultScreen, so they follow the same v4 flow as every other tool.

typedef _PickedColor = ({int r, int g, int b, String hex});

class ColorPickerTool extends StatefulWidget {
  const ColorPickerTool({
    super.key,
    this.initialFiles = const [],
    this.onCommit,
  });

  final List<PickedFile> initialFiles;

  /// Unused: analysis tools do not replace the session image.
  final ImageSessionCommit? onCommit;

  @override
  State<ColorPickerTool> createState() => _ColorPickerToolState();
}

class _ColorPickerToolState extends State<ColorPickerTool> {
  _PickedColor? _picked;
  Offset? _pickedAt;
  String? _pickedForPath;
  bool _sampling = false;

  ToolDef get _tool => toolById('img_color_picker')!;

  Future<void> _sample(String path, Offset normalized) async {
    if (_sampling) return;
    setState(() => _sampling = true);
    try {
      // Sample the full-resolution original for an exact hex (v3 did too).
      final res = await compute(opPixelColor, {
        'bytes': await imageBytes(path),
        'fx': normalized.dx,
        'fy': normalized.dy,
      });
      if (!mounted) return;
      setState(() {
        _picked = (
          r: res['r']! as int,
          g: res['g']! as int,
          b: res['b']! as int,
          hex: res['hex']! as String,
        );
        _pickedAt = normalized;
        _pickedForPath = path;
      });
      AppState.instance.tap();
      AppState.instance.markToolUsed('img_color_picker');
    } catch (e) {
      if (mounted) {
        showSnack(context, imageErrorText(e, 'قراءة اللون'), error: true);
      }
    } finally {
      if (mounted) setState(() => _sampling = false);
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
      runLabel: 'حفظ بطاقة اللون',
      runIcon: Icons.colorize_rounded,
      settingsBuilder: _settings,
      onRun: _run,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final path = files.isEmpty ? null : files.first.path;
    final picked = _pickedForPath == path ? _picked : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: path,
          cacheKey: 'picker|$_pickedAt',
          compare: PreviewCompare.none,
          viewerTitle: 'الصورة',
          overlayBuilder: (context, rect, _) {
            final at = _pickedForPath == path ? _pickedAt : null;
            if (at == null || picked == null) return const SizedBox.shrink();
            return Positioned(
              left: rect.left + at.dx * rect.width - 14,
              top: rect.top + at.dy * rect.height - 14,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Color.fromARGB(255, picked.r, picked.g, picked.b),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: AppShadows.glow(Colors.black, alpha: 0.35),
                ),
              ),
            );
          },
          onTapNormalized: path == null ? null : (pos) => _sample(path, pos),
        ),
        const SizedBox(height: 10),
        Text(
          _sampling
              ? 'جارٍ قراءة اللون…'
              : 'المس أي نقطة في الصورة عشان تعرف لونها.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        if (picked != null) ...[
          const SizedBox(height: 14),
          ColorResultRow(
            color: Color.fromARGB(255, picked.r, picked.g, picked.b),
            hex: picked.hex,
            sub: 'RGB(${picked.r}, ${picked.g}, ${picked.b})',
          ),
          const SizedBox(height: 8),
          Text(
            'اضغط «حفظ بطاقة اللون» تحت لو عايز تحفظ اللون كبطاقة '
            'تتشاركها.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final picked = _pickedForPath == files.first.path ? _picked : null;
    if (picked == null) {
      showSnack(
        context,
        'المس نقطة في الصورة الأول عشان نعرف اللون',
        error: true,
      );
      return;
    }
    await runImageJob(
      context,
      toolId: 'img_color_picker',
      title: 'بطاقة لون',
      resultTitle: 'تم حفظ بطاقة اللون',
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إنشاء بطاقة اللون…');
        final png = await renderSwatchCard(
          title: 'لون من صورتك',
          colors: [
            (
              color: Color.fromARGB(255, picked.r, picked.g, picked.b),
              hex: picked.hex,
              sub: 'RGB(${picked.r}, ${picked.g}, ${picked.b})',
            ),
          ],
        );
        return writeJobOutput(ctx, png, 'color_card', 'png');
      },
    );
  }
}

/// Swatch + hex + subtitle + copy button (shared by both color tools).
class ColorResultRow extends StatelessWidget {
  const ColorResultRow({
    super.key,
    required this.color,
    required this.hex,
    required this.sub,
  });

  final Color color;
  final String hex;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.palette.stroke),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(hex, style: Theme.of(context).textTheme.titleSmall),
              Text(sub, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: hex));
            if (context.mounted) showSnack(context, 'تم نسخ $hex');
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('نسخ'),
        ),
      ],
    );
  }
}
