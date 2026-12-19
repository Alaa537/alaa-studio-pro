import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../image_ops.dart';
import 'image_job.dart';
import 'live_preview.dart';
import 'op_tool_shell.dart';
import 'tool_widgets.dart';

/// img_frame, img_resize, img_rounded, img_social_pad.
/// Frame thickness can also be dragged on the preview: image_ops.addFrame
/// only takes thickness+color, so the finger drag is converted to a
/// thickness value (the slider stays the precise control).

class FrameTool extends StatelessWidget {
  const FrameTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_frame',
      runLabel: 'إضافة الإطار',
      runIcon: Icons.crop_square_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {
        'thickness': 24.0,
        'colorArgb': 0xFFFFFFFF,
        ...kExportDefaults,
      },
      op: opAddFrame,
      prefix: 'image_framed',
      resultTitle: 'تمت إضافة الإطار',
      stage: 'جارٍ إضافة الإطار…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'thickness': s.getDouble('thickness', 24).round(),
        'colorArgb': s.getInt('colorArgb', 0xFFFFFFFF),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: (context, s, files) {
        final thickness = s.getDouble('thickness', 24);
        final color = Color(s.getInt('colorArgb', 0xFFFFFFFF));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'frame|$thickness|${color.toARGB32()}',
              compare: PreviewCompare.longPress,
              viewerTitle: 'معاينة الإطار',
              render: (proxy) => compute(opAddFrame, {
                'bytes': proxy.bytes,
                'thickness': (thickness * proxy.scale).round().clamp(1, 400),
                'colorArgb': color.toARGB32(),
                'format': 'jpg',
                'quality': 85,
              }),
              // Dragging inward/outward on the preview grows/shrinks the
              // frame: normalized delta -> full-res thickness pixels.
              onPanUpdateNormalized: (pos, delta) {
                // Drag sensitivity in full-res px; slider stays exact.
                const fullW = 1200.0;
                final change = (delta.dx + delta.dy) / 2 * fullW;
                s.set('thickness', (thickness + change).clamp(4.0, 120.0));
              },
            ),
            const SizedBox(height: 8),
            Text(
              'اسحب على الصورة لتكبير أو تصغير الإطار، أو استخدم السلايدر.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            ImageSliderRow(
              label: 'سماكة الإطار',
              value: thickness,
              min: 4,
              max: 120,
              display: '${thickness.round()}px',
              onChanged: (v) => s.set('thickness', v),
            ),
            const SizedBox(height: 6),
            const ToolSectionLabel('لون الإطار'),
            ImageColorRow(
              selected: color,
              onPick: (c) => s.set('colorArgb', c.toARGB32()),
            ),
          ],
        );
      },
    );
  }
}

class ResizeTool extends StatelessWidget {
  const ResizeTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_resize',
      runLabel: 'تطبيق الحجم الجديد',
      runIcon: Icons.photo_size_select_large_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {'percent': 50.0, ...kExportDefaults},
      op: opResize,
      prefix: 'image_resized',
      resultTitle: 'تم تغيير الحجم',
      stage: 'جارٍ تغيير الحجم…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'scalePercent': s.getDouble('percent', 50),
        'format': readExport(s).format,
        'quality': readExport(s).quality,
      },
      settingsBuilder: (context, s, files) {
        final percent = s.getDouble('percent', 50);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'resize|$percent',
              viewerTitle: 'معاينة الحجم',
              render: (proxy) => compute(opResize, {
                'bytes': proxy.bytes,
                'scalePercent': percent.clamp(5, 100),
                'format': 'jpg',
                'quality': 85,
              }),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in const [25.0, 50.0, 75.0, 100.0])
                  ChoiceChip(
                    label: Text('${p.round()}%'),
                    selected: percent == p,
                    onSelected: (_) => s.set('percent', p),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ImageSliderRow(
              label: 'النسبة',
              value: percent,
              min: 5,
              max: 200,
              display: '${percent.round()}%',
              onChanged: (v) => s.set('percent', v),
            ),
            if (percent > 100)
              Text(
                'المعاينة بحجم مصغر، والتنفيذ هيكبّر الصورة فعليًا '
                'لـ${percent.round()}%.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (files.isNotEmpty)
              FutureBuilder<ProxyImage>(
                future: imageProxy(files.first.path),
                builder: (context, snap) {
                  final proxy = snap.data;
                  if (proxy == null) return const SizedBox.shrink();
                  final fullW = (proxy.width / proxy.scale).round();
                  final fullH = (proxy.height / proxy.scale).round();
                  return Text(
                    'الأبعاد الحالية: $fullW × $fullH بكسل، '
                    'وبعد التعديل: ${(fullW * percent / 100).round()} × '
                    '${(fullH * percent / 100).round()} بكسل',
                    style: Theme.of(context).textTheme.bodySmall,
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class RoundedTool extends StatelessWidget {
  const RoundedTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_rounded',
      runLabel: 'تطبيق الزوايا والظل',
      runIcon: Icons.rounded_corner_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      // Rounded corners always export PNG so transparency survives.
      fixedExt: 'png',
      defaults: const {'radiusPct': 8.0, 'shadow': true},
      op: opRoundedCorners,
      prefix: 'image_rounded',
      resultTitle: 'تم تدوير الزوايا',
      stage: 'جارٍ تدوير الزوايا…',
      argsFor: (bytes, s) => {
        'bytes': bytes,
        'radiusPct': s.getDouble('radiusPct', 8),
        'shadow': s.getBool('shadow', true),
      },
      settingsBuilder: (context, s, files) {
        final radius = s.getDouble('radiusPct', 8);
        final shadow = s.getBool('shadow', true);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'rounded|$radius|$shadow',
              viewerTitle: 'معاينة الزوايا',
              render: (proxy) => compute(opRoundedCorners, {
                'bytes': proxy.bytes,
                'radiusPct': radius,
                'shadow': shadow,
              }),
            ),
            const SizedBox(height: 12),
            ImageSliderRow(
              label: 'تدوير الزوايا',
              value: radius,
              min: 0,
              max: 50,
              display: '${radius.round()}%',
              onChanged: (v) => s.set('radiusPct', v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('ظل ناعم تحت الصورة'),
              value: shadow,
              onChanged: (v) => s.set('shadow', v),
            ),
            Text(
              'النتيجة PNG بخلفية شفافة عشان الزوايا والظل يبانوا صح.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }
}

class SocialPadTool extends StatelessWidget {
  const SocialPadTool({super.key, this.initialFiles = const [], this.onCommit});

  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;

  static const _presets = <(String, double, double)>[
    ('ستوري / ريلز 9:16', 9, 16),
    ('بوست مربع 1:1', 1, 1),
    ('بوست طولي 4:5', 4, 5),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleOpToolShell(
      toolId: 'img_social_pad',
      runLabel: 'تطبيق مقاس السوشيال',
      runIcon: Icons.smartphone_rounded,
      initialFiles: initialFiles,
      onCommit: onCommit,
      defaults: const {'preset': 0, ...kExportDefaults},
      op: opSocialPad,
      prefix: 'image_social',
      resultTitle: 'تم ضبط مقاس السوشيال',
      stage: 'جارٍ ضبط المقاس…',
      argsFor: (bytes, s) {
        final preset = _presets[s.getInt('preset', 0).clamp(0, 2)];
        return {
          'bytes': bytes,
          'aspectW': preset.$2,
          'aspectH': preset.$3,
          'format': readExport(s).format,
          'quality': readExport(s).quality,
        };
      },
      settingsBuilder: (context, s, files) {
        final index = s.getInt('preset', 0).clamp(0, 2);
        final preset = _presets[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPreview(
              filePath: files.isEmpty ? null : files.first.path,
              cacheKey: 'social|$index',
              viewerTitle: 'معاينة مقاس السوشيال',
              render: (proxy) => compute(opSocialPad, {
                'bytes': proxy.bytes,
                'aspectW': preset.$2,
                'aspectH': preset.$3,
                'format': 'jpg',
                'quality': 85,
              }),
            ),
            const SizedBox(height: 14),
            const ToolSectionLabel('المقاس'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _presets.length; i++)
                  ChoiceChip(
                    label: Text(_presets[i].$1),
                    selected: index == i,
                    onSelected: (_) => s.set('preset', i),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'صورتك هتفضل كاملة بدون قص، والفراغات هتتملى بخلفية '
              'ضبابية من نفس الصورة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }
}
