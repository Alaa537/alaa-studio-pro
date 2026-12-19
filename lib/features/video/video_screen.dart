import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'tools/tool_widgets.dart';
import 'tools/video_tool_pages.dart';

/// Video Studio home: pick (optionally) one video, then open any of the
/// 30 video/audio tools — each tool is its own ToolScaffold screen under
/// `tools/` (see [videoToolPage]). Ready-made presets ([VideoPreset])
/// open the matching tool with settings pre-applied.
///
/// The constructor keeps its v4 signature; [preset]/[presetNonce] are
/// optional additions for the home-screen integration.
class VideoScreen extends StatefulWidget {
  const VideoScreen({
    super.key,
    this.focusTool,
    this.focusNonce = 0,
    this.incomingFile,
    this.incomingNonce = 0,
    this.preset,
    this.presetNonce = 0,
  });

  /// Tool id (from the catalog) to open, e.g. when coming from Home
  /// search or the AI assistant. Re-opens whenever [focusNonce] changes.
  final String? focusTool;
  final int focusNonce;

  /// Media path handed over from another screen; passed to whichever
  /// tool opens next. Reloads whenever [incomingNonce] changes.
  final String? incomingFile;
  final int incomingNonce;

  /// Preset name from [VideoPreset] (`whatsapp` / `reels_blur_9x16`)
  /// to open with ready settings. Re-opens when [presetNonce] changes.
  final String? preset;
  final int presetNonce;

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  PickedFile? _incoming;

  List<Color> get _colors => studioGradient(StudioTab.video);

  @override
  void initState() {
    super.initState();
    if (widget.incomingFile != null) {
      _resolveIncoming(widget.incomingFile!);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.preset != null) {
        _openPreset(widget.preset!);
      } else if (widget.focusTool != null) {
        _openTool(widget.focusTool!);
      }
    });
  }

  @override
  void didUpdateWidget(VideoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.incomingNonce != oldWidget.incomingNonce &&
        widget.incomingFile != null) {
      _resolveIncoming(widget.incomingFile!);
    }
    if (widget.presetNonce != oldWidget.presetNonce && widget.preset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openPreset(widget.preset!);
      });
    } else if (widget.focusNonce != oldWidget.focusNonce &&
        widget.focusTool != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openTool(widget.focusTool!);
      });
    }
  }

  Future<void> _resolveIncoming(String path) async {
    var size = 0;
    try {
      size = await File(path).length();
    } catch (_) {
      size = 0;
    }
    if (!mounted) return;
    setState(() => _incoming = PickedFile(path, path.split('/').last, size));
  }

  Future<void> _pickVideo() async {
    try {
      final picked = await pickOne(type: FileType.video, title: 'اختر فيديو');
      if (picked == null || !mounted) return;
      setState(() => _incoming = picked);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الفيديو');
    }
  }

  void _openTool(String toolId) {
    if (toolById(toolId)?.tab != StudioTab.video) return;
    final page = videoToolPage(toolId, initialFile: _incoming);
    if (page == null) return;
    AppState.instance.tap();
    Navigator.of(context).push(fadeThroughRoute(page));
  }

  void _openPreset(String preset) {
    final page = videoPresetPage(preset, initialFile: _incoming);
    if (page == null) return;
    AppState.instance.tap();
    Navigator.of(context).push(fadeThroughRoute(page));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tools = toolsOf(StudioTab.video);
    final width = MediaQuery.sizeOf(context).width;

    return LuxuryBackground(
      accent: _colors,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
        children: [
          Row(
            children: [
              GradientIcon(
                icon: Icons.movie_rounded,
                colors: _colors,
                size: 56,
                iconSize: 29,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'استوديو الفيديو',
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(
                      'قص، ادمج، ركّب صوت وحوّل مقاسات — كله على جهازك',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          StepHeader(step: _incoming == null ? 0 : 1),
          const SizedBox(height: 20),
          if (_incoming == null)
            EmptyState(
              icon: Icons.video_library_rounded,
              title: 'اختر فيديو وابدأ',
              subtitle:
                  'هنمرّره لأي أداة تفتحها تحت، أو افتح الأداة على طول '
                  'واختر الملف من جواها. ولدمج كذا فيديو افتح أداة الدمج.',
              actionLabel: 'اختيار فيديو',
              colors: _colors,
              onAction: _pickVideo,
            )
          else
            GlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MediaPreview(file: _incoming),
                  Text(
                    _incoming!.name,
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _pickVideo,
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        label: const Text('تغيير الفيديو'),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _incoming = null),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('إزالة'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 26),
          const SectionTitle(
            title: 'قوالب جاهزة',
            subtitle: 'إعدادات مضبوطة بضغطة واحدة',
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cards = [
                _PresetCard(
                  icon: Icons.chat_rounded,
                  title: 'للواتساب',
                  subtitle: 'ضغط 720p بحجم صغير وإرسال سريع',
                  colors: _colors,
                  onTap: () => _openPreset(VideoPreset.whatsapp),
                ),
                _PresetCard(
                  icon: Icons.smartphone_rounded,
                  title: 'ريلز / تيك توك 9:16',
                  subtitle: 'مقاس عمودي بخلفية ضبابية بدون قص',
                  colors: _colors,
                  onTap: () => _openPreset(VideoPreset.reelsBlur9x16),
                ),
              ];
              if (constraints.maxWidth < 340) {
                return Column(
                  children: [cards[0], const SizedBox(height: 12), cards[1]],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[1]),
                ],
              );
            },
          ),
          const SizedBox(height: 26),
          const SectionTitle(
            title: 'أدوات الفيديو والصوت',
            subtitle: 'اضغط على أداة لفتحها، واضغط مطوّلًا لشرحها',
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: width >= 600 ? 3 : 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 186,
            ),
            itemBuilder: (context, i) {
              final tool = tools[i];
              return FadeSlideIn(
                index: i,
                child: ToolTile(
                  tool: tool,
                  showFavorite: true,
                  onTap: () => _openTool(tool.id),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GradientIcon(icon: icon, colors: colors, size: 48, iconSize: 24),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(subtitle, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
