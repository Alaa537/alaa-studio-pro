import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/widgets.dart';
import 'media_open.dart';

/// Opens a catalog tool, optionally with a file already loaded into its
/// studio screen (shell wires it to focusTool + incomingFile).
typedef OpenTool =
    void Function(ToolDef tool, {String? filePath, String? preset});

/// Smart Start: pick any file, get the right tools suggested for its kind.
class SmartStartCard extends StatelessWidget {
  const SmartStartCard({super.key, required this.onOpenTool});
  final OpenTool onOpenTool;

  Future<void> _pick(BuildContext context) async {
    AppState.instance.tap();
    PickedFile? file;
    try {
      file = await pickOne(title: 'اختر أي ملف');
    } catch (e) {
      if (context.mounted) showError(context, e, 'اختيار الملف');
      return;
    }
    if (file == null || !context.mounted) return;
    await showSmartStartSheet(context, file: file, onOpenTool: onOpenTool);
  }

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return PressScale(
      onTap: () => _pick(context),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              colors.first.withValues(alpha: 0.92),
              colors.last.withValues(alpha: 0.82),
            ],
          ),
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.45),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(
                Icons.folder_open_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ابدأ بملف… وإحنا نكمّل',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'اختر أي ملف PDF أو فيديو أو صورة أو صوت، '
                    'وهنقترح عليك الأدوات المناسبة فورًا',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

const Map<String, List<String>> _suggestedIds = {
  'pdf': [
    'pdf_compress',
    'pdf_merge',
    'pdf_sign',
    'pdf_split',
    'pdf_watermark',
    'pdf_pages',
  ],
  'video': [
    'vid_trim',
    'vid_compress',
    'vid_aspect',
    'vid_extract_audio',
    'vid_gif',
    'vid_mute',
  ],
  'image': [
    'img_filters',
    'img_crop',
    'img_resize',
    'img_convert',
    'img_watermark',
    'img_auto',
  ],
  'audio': [
    'aud_trim',
    'aud_merge',
    'aud_convert',
    'aud_silence',
    'aud_denoise',
    'vid_audio',
  ],
  'text': ['pdf_text_to_pdf'],
};

String kindLabel(String kind) => switch (kind) {
  'pdf' => 'ملف PDF',
  'video' => 'فيديو',
  'image' => 'صورة',
  'audio' => 'ملف صوتي',
  _ => 'ملف',
};

Future<void> showSmartStartSheet(
  BuildContext context, {
  required PickedFile file,
  required OpenTool onOpenTool,
}) {
  final kind = kindForPath(file.path);
  final tools = (_suggestedIds[kind] ?? const <String>[])
      .map(toolById)
      .whereType<ToolDef>()
      .toList();
  final openLabel = switch (kind) {
    'pdf' => 'فتح في القارئ',
    'video' => 'تشغيل الفيديو',
    'audio' => 'تشغيل الصوت',
    'image' => 'معاينة الصورة',
    _ => 'فتح الملف',
  };
  final openIcon = switch (kind) {
    'pdf' => Icons.menu_book_rounded,
    'video' || 'audio' => Icons.play_arrow_rounded,
    'image' => Icons.visibility_rounded,
    _ => Icons.open_in_new_rounded,
  };
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.stroke,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                FileThumb(path: file.path, kind: kind, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      Text(
                        '${kindLabel(kind)} • ${formatBytes(file.sizeBytes)}',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: openLabel,
              icon: openIcon,
              onPressed: () {
                Navigator.pop(ctx);
                openMediaFile(
                  context,
                  path: file.path,
                  name: file.name,
                  kind: kind,
                );
              },
            ),
            if (tools.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'أدوات مقترحة لملفك',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: tools.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final tool = tools[i];
                    return GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        onOpenTool(tool, filePath: file.path);
                      },
                      child: Row(
                        children: [
                          GradientIcon(
                            icon: tool.icon,
                            colors: studioGradient(tool.tab),
                            size: 44,
                            iconSize: 23,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tool.title,
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                ),
                                Text(
                                  tool.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 17,
                            color: AppColors.muted,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
