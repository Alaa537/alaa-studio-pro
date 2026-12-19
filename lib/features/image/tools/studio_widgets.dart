import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/widgets.dart';
import 'image_common.dart';
import 'live_preview.dart';
import 'tool_widgets.dart';

/// Presentational pieces of the image studio session screen
/// (image_screen.dart owns the state): current-image preview card with
/// undo/redo, the email-template card, and the export/save card.

/// One session image snapshot (bytes + dimensions).
typedef StudioSnapshot = ({Uint8List bytes, int width, int height});

class StudioPreviewCard extends StatelessWidget {
  const StudioPreviewCard({
    super.key,
    required this.current,
    required this.original,
    required this.sourceName,
    required this.undoDepth,
    required this.canUndo,
    required this.canRedo,
    required this.busy,
    required this.onUndo,
    required this.onRedo,
  });

  final StudioSnapshot current;
  final Uint8List? original;
  final String? sourceName;
  final int undoDepth;
  final bool canUndo;
  final bool canRedo;
  final bool busy;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sourceName ?? 'الصورة الحالية',
                  style: Theme.of(context).textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'تراجع',
                onPressed: canUndo && !busy ? onUndo : null,
                icon: const Icon(Icons.undo_rounded),
              ),
              IconButton(
                tooltip: 'إعادة',
                onPressed: canRedo && !busy ? onRedo : null,
                icon: const Icon(Icons.redo_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LivePreview(
            cacheKey:
                'studio|${current.bytes.length}|${original?.length}|'
                '$undoDepth',
            directOriginal: original ?? current.bytes,
            directPreview: current.bytes,
            aspectRatio: current.height == 0
                ? 4 / 3
                : current.width / current.height,
            viewerTitle: sourceName ?? 'الصورة الحالية',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: const Icon(Icons.aspect_ratio_rounded, size: 17),
                label: Text('${current.width} × ${current.height}'),
              ),
              Chip(
                avatar: const Icon(Icons.data_usage_rounded, size: 17),
                label: Text(formatBytes(current.bytes.length)),
              ),
              if (canUndo)
                Chip(
                  avatar: const Icon(Icons.history_rounded, size: 17),
                  label: Text('$undoDepth خطوة للتراجع'),
                ),
              if (busy)
                const Chip(
                  avatar: SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  label: Text('جاري الشغل…'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// «قالب جاهز: للإيميل (حجم صغير)» entry card in the studio.
class EmailPresetCard extends StatelessWidget {
  const EmailPresetCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      child: Row(
        children: [
          GradientIcon(
            icon: Icons.mark_email_read_rounded,
            colors: studioGradient(StudioTab.image),
            size: 48,
            iconSize: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'قالب جاهز: ${ImageToolPreset.emailSmall.label}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  'ضغط الصورة لأقل من 200KB عشان تتبعت في إيميل بسهولة',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Icon(
            Icons.arrow_forward_ios_rounded,
            size: 17,
            color: context.palette.muted,
          ),
        ],
      ),
    );
  }
}

/// Export format/quality + save button for the session image.
class StudioExportCard extends StatelessWidget {
  const StudioExportCard({
    super.key,
    required this.format,
    required this.quality,
    required this.busy,
    required this.onFormat,
    required this.onQuality,
    required this.onSave,
  });

  final String format;
  final double quality;
  final bool busy;
  final ValueChanged<String> onFormat;
  final ValueChanged<double> onQuality;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            title: 'الحفظ والمشاركة',
            subtitle: 'اختر الصيغة والجودة واحفظ صورتك الحالية',
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('الصيغة:'),
              for (final f in const ['jpg', 'png', 'webp'])
                ChoiceChip(
                  label: Text(f.toUpperCase()),
                  selected: format == f,
                  onSelected: (_) => onFormat(f),
                ),
            ],
          ),
          if (format == 'jpg' || format == 'webp')
            ImageSliderRow(
              label: 'الجودة',
              value: quality,
              min: 40,
              max: 100,
              display: '${quality.round()}',
              onChanged: onQuality,
            ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: 'حفظ الصورة',
            icon: Icons.save_rounded,
            colors: studioGradient(StudioTab.image),
            busy: busy,
            onPressed: onSave,
          ),
        ],
      ),
    );
  }
}

/// Gallery/camera pick buttons (empty state and change-image row).
class StudioPickButtons extends StatelessWidget {
  const StudioPickButtons({
    super.key,
    required this.busy,
    required this.hasImage,
    required this.onGallery,
    required this.onCamera,
  });

  final bool busy;
  final bool hasImage;
  final VoidCallback onGallery;
  final VoidCallback onCamera;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: OutlinedButton.icon(
        onPressed: busy ? null : onTap,
        icon: Icon(icon),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
    return Row(
      children: [
        button(
          Icons.photo_library_rounded,
          hasImage ? 'صورة تانية' : 'من المعرض',
          onGallery,
        ),
        const SizedBox(width: 10),
        button(
          Icons.photo_camera_rounded,
          hasImage ? 'بالكاميرا' : 'تصوير بالكاميرا',
          onCamera,
        ),
      ],
    );
  }
}
