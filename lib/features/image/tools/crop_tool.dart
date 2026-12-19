import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'tool_widgets.dart';

/// img_crop — native crop UI (same presets as v3) plus rotate/flip.
/// The user picks a transform and/or enables cropping; running opens the
/// native cropper first (when enabled), then a job applies the transform
/// at full resolution and saves the result. Cancelling the cropper
/// cancels the whole run with nothing saved.
class CropTool extends StatefulWidget {
  const CropTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<CropTool> createState() => _CropToolState();
}

class _CropToolState extends State<CropTool> {
  ToolDef get _tool => toolById('img_crop')!;

  // transform: none | rotL | rotR | flipH | flipV
  static const _transforms = <(String, String, IconData)>[
    ('بدون تحويل', 'none', Icons.crop_rounded),
    ('تدوير شمال', 'rotL', Icons.rotate_left_rounded),
    ('تدوير يمين', 'rotR', Icons.rotate_right_rounded),
    ('قلب أفقي', 'flipH', Icons.flip_rounded),
    ('قلب رأسي', 'flipV', Icons.swap_vert_rounded),
  ];

  Map<String, Object?> _transformArgs(
    Uint8List bytes,
    String transform,
    ToolSettingsController s,
  ) => {
    'bytes': bytes,
    'quarterTurns': switch (transform) {
      'rotL' => -1,
      'rotR' => 1,
      _ => 0,
    },
    'flipH': transform == 'flipH',
    'flipV': transform == 'flipV',
    'format': readExport(s).format,
    'quality': readExport(s).quality,
  };

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: _tool,
      fileType: FileType.image,
      extensions: kImageExtensions,
      initialFiles: widget.initialFiles,
      fileStepTitle: 'اختر الصورة',
      pickLabel: 'اضغط لاختيار صورة',
      runLabel: 'تنفيذ القص والتحويل',
      runIcon: Icons.crop_rounded,
      defaultSettings: const {
        'crop': true,
        'transform': 'none',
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
    final crop = s.getBool('crop', true);
    final transform = s.getString('transform', 'none');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey: 'crop|$transform',
          viewerTitle: 'معاينة التحويل',
          render: transform == 'none'
              ? null
              : (proxy) => compute(opRotateFlip, {
                  ..._transformArgs(proxy.bytes, transform, s),
                  'format': 'jpg',
                  'quality': 85,
                }),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('قص الصورة'),
          subtitle: const Text(
            'هيفتح أداة القص عند التنفيذ، بمقاسات جاهزة أو حر',
          ),
          value: crop,
          onChanged: (v) => s.set('crop', v),
        ),
        const SizedBox(height: 6),
        const ToolSectionLabel('تدوير وقلب'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value, icon) in _transforms)
              ChoiceChip(
                avatar: Icon(icon, size: 17),
                label: Text(label),
                selected: transform == value,
                onSelected: (_) => s.set('transform', value),
              ),
          ],
        ),
        if (!crop && transform == 'none') ...[
          const SizedBox(height: 10),
          Text(
            'فعّل القص أو اختر تحويل عشان تقدر تنفذ.',
            style: TextStyle(color: context.palette.warning),
          ),
        ],
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final input = files.first;
    final crop = s.getBool('crop', true);
    final transform = s.getString('transform', 'none');
    if (!crop && transform == 'none') {
      showSnack(context, 'فعّل القص أو اختر تحويل الأول', error: true);
      return;
    }
    final export = readExport(s);

    Uint8List? croppedBytes;
    if (crop) {
      croppedBytes = await _openCropper(input, export);
      if (croppedBytes == null) {
        if (mounted) showSnack(context, 'تم إلغاء القص');
        return;
      }
    }
    if (!mounted) return;

    await runImageJob(
      context,
      toolId: 'img_crop',
      title: 'قص وتدوير الصورة',
      resultTitle: 'تم قص الصورة',
      originalSizeBytes: input.sizeBytes,
      onCommit: widget.onCommit,
      commitInputPath: input.path,
      runner: (ctx) async {
        final bytes = croppedBytes ?? await imageBytes(input.path);
        if (transform == 'none' && export.format != 'webp') {
          // Cropped bytes already use the export format/quality.
          return writeJobOutput(ctx, bytes, 'image_cropped', export.format);
        }
        if (transform == 'none') {
          // Native cropper cannot write WebP: convert in the job.
          return runOpToFile(
            ctx,
            op: opConvertFormat,
            args: {
              'bytes': bytes,
              'targetFormat': 'webp',
              'quality': export.quality,
            },
            prefix: 'image_cropped',
            ext: 'webp',
            stage: 'جارٍ التحويل إلى WebP…',
          );
        }
        return runOpToFile(
          ctx,
          op: opRotateFlip,
          args: _transformArgs(bytes, transform, s),
          prefix: 'image_cropped',
          ext: export.format,
          stage: 'جارٍ التدوير والقلب…',
        );
      },
    );
  }

  /// Opens the native cropper on a temp copy; null means user cancelled.
  Future<Uint8List?> _openCropper(
    PickedFile input,
    ({String format, int quality}) export,
  ) async {
    final tmp = await getTemporaryDirectory();
    final src = File(
      '${tmp.path}/crop_src_${DateTime.now().millisecondsSinceEpoch}'
      '.${sniffImageExt(await imageBytes(input.path))}',
    );
    await src.writeAsBytes(await imageBytes(input.path), flush: true);
    try {
      final result = await ImageCropper().cropImage(
        sourcePath: src.path,
        compressFormat: export.format == 'png'
            ? ImageCompressFormat.png
            : ImageCompressFormat.jpg,
        compressQuality: export.quality,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'قص الصورة',
            toolbarColor: AppColors.bg2,
            toolbarWidgetColor: Colors.white,
            backgroundColor: AppColors.bg,
            activeControlsWidgetColor: const Color(0xFF00B894),
            lockAspectRatio: false,
            aspectRatioPresets: [
              CropAspectRatioPreset.original,
              CropAspectRatioPreset.square,
              CropAspectRatioPreset.ratio4x3,
              CropAspectRatioPreset.ratio16x9,
            ],
          ),
        ],
      );
      if (result == null) return null;
      return await File(result.path).readAsBytes();
    } finally {
      try {
        await src.delete();
      } catch (_) {}
    }
  }
}
