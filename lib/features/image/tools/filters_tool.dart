import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'tool_widgets.dart';

/// img_filters — ready-made filters + brightness/contrast/saturation/blur.
/// Live preview renders opApplyFilter on the proxy; the job re-runs it at
/// full resolution. All v3 options preserved (7 filters, 4 sliders,
/// reset, export format/quality in advanced options).
class FiltersTool extends StatefulWidget {
  const FiltersTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  State<FiltersTool> createState() => _FiltersToolState();
}

class _FiltersToolState extends State<FiltersTool> {
  ToolDef get _tool => toolById('img_filters')!;

  static const _defaults = <String, Object?>{
    'filter': 0,
    'brightness': 0.0,
    'contrast': 1.0,
    'saturation': 1.0,
    'blur': 0.0,
    ...kExportDefaults,
  };

  Map<String, Object?> _args(Uint8List bytes, ToolSettingsController s) => {
    'bytes': bytes,
    'filter': s.getInt('filter', 0),
    'brightness': s.getDouble('brightness', 0),
    'contrast': s.getDouble('contrast', 1),
    'saturation': s.getDouble('saturation', 1),
    'blur': s.getDouble('blur', 0),
    'format': readExport(s).format,
    'quality': readExport(s).quality,
  };

  String _cacheKey(ToolSettingsController s) =>
      '${s.getInt('filter', 0)}|${s.getDouble('brightness', 0)}|'
      '${s.getDouble('contrast', 1)}|${s.getDouble('saturation', 1)}|'
      '${s.getDouble('blur', 0)}';

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: _tool,
      fileType: FileType.image,
      extensions: kImageExtensions,
      initialFiles: widget.initialFiles,
      fileStepTitle: 'اختر الصورة',
      pickLabel: 'اضغط لاختيار صورة',
      runLabel: 'تطبيق التعديلات',
      runIcon: Icons.check_rounded,
      defaultSettings: _defaults,
      settingsBuilder: _settings,
      advancedBuilder: _advanced,
      onRun: _run,
    );
  }

  Widget _settings(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final filter = ImageFilter.values[s.getInt('filter', 0).clamp(0, 6)];
    final brightness = s.getDouble('brightness', 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPreview(
          filePath: files.isEmpty ? null : files.first.path,
          cacheKey: _cacheKey(s),
          viewerTitle: 'معاينة الفلتر',
          render: (proxy) => compute(opApplyFilter, {
            ..._args(proxy.bytes, s),
            'format': 'jpg',
            'quality': 85,
          }),
        ),
        const SizedBox(height: 14),
        const ToolSectionLabel('الفلتر'),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final f in ImageFilter.values)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: filter == f,
                    onSelected: (_) => s.set('filter', f.index),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ImageSliderRow(
          label: 'السطوع',
          value: brightness,
          min: -1,
          max: 1,
          display: '${(brightness * 100).round()}',
          onChanged: (v) => s.set('brightness', v),
        ),
      ],
    );
  }

  Widget _advanced(
    BuildContext context,
    ToolSettingsController s,
    List<PickedFile> files,
  ) {
    final contrast = s.getDouble('contrast', 1);
    final saturation = s.getDouble('saturation', 1);
    final blur = s.getDouble('blur', 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ImageSliderRow(
          label: 'التباين',
          value: contrast,
          min: 0,
          max: 2,
          display: contrast.toStringAsFixed(2),
          onChanged: (v) => s.set('contrast', v),
        ),
        ImageSliderRow(
          label: 'التشبع',
          value: saturation,
          min: 0,
          max: 2,
          display: saturation.toStringAsFixed(2),
          onChanged: (v) => s.set('saturation', v),
        ),
        ImageSliderRow(
          label: 'التمويه',
          value: blur,
          min: 0,
          max: 10,
          display: '${blur.round()}',
          onChanged: (v) => s.set('blur', v),
        ),
        const Divider(height: 28),
        ExportSettingsSection(settings: s),
      ],
    );
  }

  Future<void> _run(List<PickedFile> files, ToolSettingsController s) async {
    final export = readExport(s);
    await runSingleOpTool(
      context,
      toolId: 'img_filters',
      title: 'تطبيق الفلتر',
      input: files.first,
      op: opApplyFilter,
      argsFor: (bytes) => _args(bytes, s),
      prefix: 'image_filtered',
      ext: export.format,
      resultTitle: 'تم تطبيق التعديلات',
      onCommit: widget.onCommit,
      stage: 'جارٍ تطبيق الفلتر…',
    );
  }
}
