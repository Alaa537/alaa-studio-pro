import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'op_tool_shell.dart';
import 'tool_widgets.dart';

/// img_auto, img_effects, img_selective, img_mirror — one-tap looks.
/// Each keeps every v3 option, previews live on the proxy, and runs the
/// untouched image_ops wrapper at full resolution inside a job.

class AutoEnhanceTool extends StatelessWidget {
  const AutoEnhanceTool({
    super.key,
    this.initialFiles = const [],
    this.onCommit,
  });

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_auto',
      runLabel: 'تحسين تلقائي',
      runIcon: Icons.auto_fix_normal_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {'strength': 0.7, ...kExportDefaults},
      op: opAutoEnhance,
      prefix: 'image_enhanced',
      resultTitle: 'تم التحسين التلقائي',
      stage: 'جارٍ تحليل الصورة وتحسينها…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'strength': s.getDouble('strength', 0.7),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: (context, s, files) {
        final strength = s.getDouble('strength', 0.7);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'auto|$strength',
              viewerTitle: 'معاينة التحسين',
              render: (proxy) => compute(opAutoEnhance, {
                'bytes': proxy.bytes,
                'strength': strength,
                'format': 'jpg',
                'quality': 85,
              }),
            ),
            const SizedBox(height: 12),
            Text(
              'هنحلّل إضاءة الصورة ونظبط المستويات والألوان والحدة '
              'تلقائيًا — مثالي للصور الباهتة أو الغامقة.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            ImageSliderRow(
              label: 'قوة التحسين',
              value: strength,
              min: 0.1,
              max: 1,
              display: '${(strength * 100).round()}%',
              onChanged: (v) => s.set('strength', v),
            ),
          ],
        );
      },
    );
  }
}

class EffectsTool extends StatelessWidget {
  const EffectsTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_effects',
      runLabel: 'تطبيق التأثير',
      runIcon: Icons.auto_awesome_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {'effect': 0, 'strength': 0.6, ...kExportDefaults},
      op: opArtEffect,
      prefix: 'image_effect',
      resultTitle: 'تم تطبيق التأثير',
      stage: 'جارٍ تطبيق التأثير…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'effect': s.getInt('effect', 0),
        'strength': s.getDouble('strength', 0.6),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: (context, s, files) {
        final effect = ArtEffect.values[s.getInt('effect', 0).clamp(0, 4)];
        final strength = s.getDouble('strength', 0.6);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'fx|${effect.index}|$strength',
              viewerTitle: 'معاينة التأثير',
              render: (proxy) => compute(opArtEffect, {
                'bytes': proxy.bytes,
                'effect': effect.index,
                'strength': strength,
                'format': 'jpg',
                'quality': 85,
              }),
            ),
            const SizedBox(height: 14),
            const ToolSectionLabel('التأثير'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in ArtEffect.values)
                  ChoiceChip(
                    label: Text(e.label),
                    selected: effect == e,
                    onSelected: (_) => s.set('effect', e.index),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ImageSliderRow(
              label: 'قوة التأثير',
              value: strength,
              min: 0.1,
              max: 1,
              display: '${(strength * 100).round()}%',
              onChanged: (v) => s.set('strength', v),
            ),
          ],
        );
      },
    );
  }
}

class SelectiveColorTool extends StatelessWidget {
  const SelectiveColorTool({
    super.key,
    this.initialFiles = const [],
    this.onCommit,
  });

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  static const _hues = <(String, double, Color)>[
    ('أحمر', 0, Color(0xFFE53935)),
    ('برتقالي', 30, Color(0xFFFB8C00)),
    ('أصفر', 55, Color(0xFFFDD835)),
    ('أخضر', 130, Color(0xFF43A047)),
    ('أزرق', 220, Color(0xFF1E88E5)),
    ('بنفسجي', 275, Color(0xFF8E24AA)),
    ('وردي', 330, Color(0xFFD81B60)),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_selective',
      runLabel: 'تطبيق اللون الواحد',
      runIcon: Icons.color_lens_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {'hue': 0.0, 'tolerance': 35.0, ...kExportDefaults},
      op: opSelectiveColor,
      prefix: 'image_selective',
      resultTitle: 'تم تطبيق اللون الواحد',
      stage: 'جارٍ عزل اللون…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'hue': s.getDouble('hue', 0),
        'tolerance': s.getDouble('tolerance', 35),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: (context, s, files) {
        final hue = s.getDouble('hue', 0);
        final tolerance = s.getDouble('tolerance', 35);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'sel|$hue|$tolerance',
              viewerTitle: 'معاينة اللون الواحد',
              render: (proxy) => compute(opSelectiveColor, {
                'bytes': proxy.bytes,
                'hue': hue,
                'tolerance': tolerance,
                'format': 'jpg',
                'quality': 85,
              }),
            ),
            const SizedBox(height: 14),
            const ToolSectionLabel('اللون اللي يفضل ملون'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (label, h, color) in _hues)
                  ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: color, radius: 9),
                    label: Text(label),
                    selected: hue == h,
                    onSelected: (_) => s.set('hue', h),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ImageSliderRow(
              label: 'قوة التحديد',
              value: tolerance,
              min: 15,
              max: 80,
              display: '${tolerance.round()}°',
              onChanged: (v) => s.set('tolerance', v),
            ),
          ],
        );
      },
    );
  }
}

class MirrorTool extends StatelessWidget {
  const MirrorTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  static const _modes = <(String, String)>[
    ('الشمال ينعكس يمين', 'leftToRight'),
    ('اليمين ينعكس شمال', 'rightToLeft'),
    ('فوق ينعكس تحت', 'topToBottom'),
    ('تحت ينعكس فوق', 'bottomToTop'),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_mirror',
      runLabel: 'تطبيق المرآة',
      runIcon: Icons.flip_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {'mode': 'leftToRight', ...kExportDefaults},
      op: opMirrorEffect,
      prefix: 'image_mirror',
      resultTitle: 'تم تطبيق المرآة',
      stage: 'جارٍ تطبيق المرآة…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'mode': s.getString('mode', 'leftToRight'),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: (context, s, files) {
        final mode = s.getString('mode', 'leftToRight');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'mirror|$mode',
              viewerTitle: 'معاينة المرآة',
              render: (proxy) => compute(opMirrorEffect, {
                'bytes': proxy.bytes,
                'mode': mode,
                'format': 'jpg',
                'quality': 85,
              }),
            ),
            const SizedBox(height: 14),
            const ToolSectionLabel('اتجاه المرآة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, m) in _modes)
                  ChoiceChip(
                    label: Text(label),
                    selected: mode == m,
                    onSelected: (_) => s.set('mode', m),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
