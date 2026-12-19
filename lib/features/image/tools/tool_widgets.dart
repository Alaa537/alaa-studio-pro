import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

import '../../../core/app_state.dart';
import '../../../core/tool_scaffold.dart';
import 'image_job.dart';
import 'live_preview.dart';

/// Small shared controls for the image tool screens, so every tool file
/// stays focused on its own settings. All labels Arabic, no emoji in
/// titles/buttons, layouts wrap instead of overflowing at 360dp/150%.

/// Extensions accepted by every image tool's file picker.
const List<String> kImageExtensions = [
  'jpg',
  'jpeg',
  'png',
  'webp',
  'bmp',
  'gif',
];

/// Ink/text/frame colors offered by the tools (same palette as v3).
const List<Color> kImagePalette = [
  Colors.white,
  Colors.black,
  Color(0xFFF5C86B),
  Color(0xFFFF5E3A),
  Color(0xFFFF4D8D),
  Color(0xFF7C4DFF),
  Color(0xFF00D4FF),
  Color(0xFF00B894),
];

/// Default export settings merged into a tool's defaultSettings. This is
/// the old studio-wide «الصيغة/الجودة» choice, now remembered per tool.
const Map<String, Object?> kExportDefaults = {'format': 'jpg', 'quality': 92};

/// Reads the export format/quality a tool stored in its settings.
({String format, int quality}) readExport(ToolSettingsController settings) => (
  format: settings.getString('format', 'jpg'),
  quality: settings.getInt('quality', 92),
);

/// «خيارات متقدمة» export section: format chips + quality slider
/// (quality only applies to JPG/WebP, like the old export card).
class ExportSettingsSection extends StatelessWidget {
  const ExportSettingsSection({super.key, required this.settings});

  final ToolSettingsController settings;

  @override
  Widget build(BuildContext context) {
    final format = settings.getString('format', 'jpg');
    final quality = settings.getInt('quality', 92);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('صيغة الحفظ'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in const ['jpg', 'png', 'webp'])
              ChoiceChip(
                label: Text(f.toUpperCase()),
                selected: format == f,
                onSelected: (_) => settings.set('format', f),
              ),
          ],
        ),
        if (format == 'jpg' || format == 'webp')
          ImageSliderRow(
            label: 'الجودة',
            value: quality.toDouble(),
            min: 40,
            max: 100,
            display: '$quality',
            onChanged: (v) => settings.set('quality', v.round()),
          ),
      ],
    );
  }
}

/// Label + slider + value row that wraps gracefully at large text.
class ImageSliderRow extends StatelessWidget {
  const ImageSliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String display;
  final ValueChanged<double>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(flex: 2, child: Text(label)),
        Expanded(
          flex: 3,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: enabled ? onChanged : null,
          ),
        ),
        SizedBox(width: 56, child: Text(display, textAlign: TextAlign.end)),
      ],
    );
  }
}

/// Row of color dots with a check on the selected color.
class ImageColorRow extends StatelessWidget {
  const ImageColorRow({
    super.key,
    required this.selected,
    required this.onPick,
  });

  final Color selected;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in kImagePalette)
          Semantics(
            button: true,
            selected: c == selected,
            label: 'لون',
            child: GestureDetector(
              onTap: () {
                AppState.instance.tap();
                onPick(c);
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: c == selected
                        ? const Color(0xFF00D4FF)
                        : context.palette.stroke,
                    width: c == selected ? 3 : 1.2,
                  ),
                ),
                child: c == selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 19,
                        color: c == Colors.white ? Colors.black : Colors.white,
                      )
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// Live preview bound to the first picked file, or a hint when no file
/// is picked yet. [render] receives the proxy; see LivePreview.
class ToolPreview extends StatelessWidget {
  const ToolPreview({
    super.key,
    required this.filePath,
    required this.cacheKey,
    this.render,
    this.compare = PreviewCompare.slider,
    this.overlayBuilder,
    this.onTapNormalized,
    this.onPanStartNormalized,
    this.onPanUpdateNormalized,
    this.onPanEnd,
    this.viewerTitle = 'معاينة الصورة',
  });

  final String? filePath;
  final String cacheKey;
  final Future<Uint8List?> Function(ProxyImage original)? render;
  final PreviewCompare compare;
  final Widget Function(BuildContext, Rect, ProxyImage?)? overlayBuilder;
  final void Function(Offset)? onTapNormalized;
  final void Function(Offset)? onPanStartNormalized;
  final void Function(Offset, Offset)? onPanUpdateNormalized;
  final VoidCallback? onPanEnd;
  final String viewerTitle;

  @override
  Widget build(BuildContext context) {
    final path = filePath;
    if (path == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'اختار صورة من الخطوة الأولى وهتظهر المعاينة الحية هنا.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      );
    }
    return LivePreview(
      cacheKey: '$path|$cacheKey',
      originalKey: path,
      loadOriginal: () => imageProxy(path),
      render: render,
      compare: compare,
      overlayBuilder: overlayBuilder,
      onTapNormalized: onTapNormalized,
      onPanStartNormalized: onPanStartNormalized,
      onPanUpdateNormalized: onPanUpdateNormalized,
      onPanEnd: onPanEnd,
      viewerTitle: viewerTitle,
    );
  }
}

/// Section label inside a tool's settings.
class ToolSectionLabel extends StatelessWidget {
  const ToolSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }
}

/// Draggable text overlay positioned by normalized [center].
Widget draggableTextOverlay({
  required Rect imageRect,
  required String text,
  required Offset center,
  required double sizePct,
  required Color color,
  bool memeStyle = false,
}) {
  if (text.trim().isEmpty) return const SizedBox.shrink();
  final fontSize = imageRect.width * sizePct / 100;
  return Positioned(
    left: imageRect.left + center.dx * imageRect.width,
    top: imageRect.top + center.dy * imageRect.height,
    child: FractionalTranslation(
      translation: const Offset(-0.5, -0.5),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: imageRect.width * 0.92),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            color: memeStyle ? Colors.white : color,
            shadows: memeStyle
                ? const [
                    Shadow(
                      color: Colors.black,
                      blurRadius: 3,
                      offset: Offset(2, 2),
                    ),
                    Shadow(
                      color: Colors.black,
                      blurRadius: 3,
                      offset: Offset(-2, -2),
                    ),
                    Shadow(
                      color: Colors.black,
                      blurRadius: 3,
                      offset: Offset(2, -2),
                    ),
                    Shadow(
                      color: Colors.black,
                      blurRadius: 3,
                      offset: Offset(-2, 2),
                    ),
                  ]
                : const [
                    Shadow(
                      color: Colors.black54,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
          ),
        ),
      ),
    ),
  );
}
