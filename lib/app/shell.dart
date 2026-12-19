import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/catalog.dart';
import '../core/file_service.dart';
import '../core/native_bridge.dart';
import '../core/widgets.dart';
import '../features/assistant/assistant_brain.dart';
import '../features/assistant/assistant_bubble.dart';
import '../features/developer/developer_screen.dart';
import '../features/home/home_screen.dart';
import '../features/image/image_screen.dart';
import '../features/library/library_screen.dart';
import '../features/pdf/pdf_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/video/video_screen.dart';
import 'theme.dart';

/// Main shell: animated bottom navigation + AI bubble + tool routing.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  StudioTab _tab = StudioTab.home;

  String? _pdfTool;
  String? _videoTool;
  String? _imageTool;
  int _pdfNonce = 0;
  int _videoNonce = 0;
  int _imageNonce = 0;

  String? _incomingPdf;
  String? _incomingVideo;
  String? _incomingImage;
  int _incomingPdfNonce = 0;
  int _incomingVideoNonce = 0;
  int _incomingImageNonce = 0;

  int _searchNonce = 0;

  @override
  void initState() {
    super.initState();
    _consumeSharedFile();
  }

  Future<void> _consumeSharedFile() async {
    final shared = await NativeBridge.consumeSharedFile();
    if (shared == null || !mounted) return;
    final path = shared['path']!;
    final mime = shared['mime'] ?? '';
    final kind = kindForPath(path);
    setState(() {
      if (mime == 'application/pdf' || kind == 'pdf') {
        _tab = StudioTab.pdf;
        _pdfTool = 'pdf_view';
        _pdfNonce++;
        _incomingPdf = path;
        _incomingPdfNonce++;
      } else if (mime.startsWith('video/') || kind == 'video') {
        _tab = StudioTab.video;
        _videoTool = 'vid_trim';
        _videoNonce++;
        _incomingVideo = path;
        _incomingVideoNonce++;
      } else if (mime.startsWith('image/') || kind == 'image') {
        _tab = StudioTab.image;
        _imageTool = 'img_filters';
        _imageNonce++;
        _incomingImage = path;
        _incomingImageNonce++;
      }
    });
    if (mounted) {
      showSnack(context, 'تم استلام الملف، جاهز للتعديل ✨');
    }
  }

  void _openTool(ToolDef tool) {
    AppState.instance.tap();
    setState(() {
      _tab = tool.tab;
      switch (tool.tab) {
        case StudioTab.pdf:
          _pdfTool = tool.id;
          _pdfNonce++;
        case StudioTab.video:
          _videoTool = tool.id;
          _videoNonce++;
        case StudioTab.image:
          _imageTool = tool.id;
          _imageNonce++;
        case StudioTab.home:
        case StudioTab.developer:
          break;
      }
    });
  }

  void _assistantNavigate(AssistantReply reply) {
    if (reply.toolId != null) {
      final tool = toolById(reply.toolId!);
      if (tool != null) _openTool(tool);
      return;
    }
    switch (reply.route) {
      case 'library':
        Navigator.push(context, fadeThroughRoute(const LibraryScreen()));
      case 'settings':
        Navigator.push(context, fadeThroughRoute(const SettingsScreen()));
      case 'developer':
        setState(() => _tab = StudioTab.developer);
      case 'search':
        setState(() {
          _tab = StudioTab.home;
          _searchNonce++;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _tab.index,
            children: [
              HomeScreen(
                onOpenTool: _openTool,
                onOpenTab: (tab) => setState(() => _tab = tab),
                onOpenLibrary: () => Navigator.push(
                  context,
                  fadeThroughRoute(const LibraryScreen()),
                ),
                onOpenSettings: () => Navigator.push(
                  context,
                  fadeThroughRoute(const SettingsScreen()),
                ),
                focusSearchNonce: _searchNonce,
              ),
              PdfScreen(
                focusTool: _pdfTool,
                focusNonce: _pdfNonce,
                incomingFile: _incomingPdf,
                incomingNonce: _incomingPdfNonce,
              ),
              VideoScreen(
                focusTool: _videoTool,
                focusNonce: _videoNonce,
                incomingFile: _incomingVideo,
                incomingNonce: _incomingVideoNonce,
              ),
              ImageScreen(
                focusTool: _imageTool,
                focusNonce: _imageNonce,
                incomingFile: _incomingImage,
                incomingNonce: _incomingImageNonce,
              ),
              const DeveloperScreen(),
            ],
          ),
          AssistantBubble(currentTab: _tab, onNavigate: _assistantNavigate),
        ],
      ),
      bottomNavigationBar: _BottomNav(
        current: _tab,
        onSelect: (tab) {
          AppState.instance.tap();
          setState(() => _tab = tab);
        },
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.current, required this.onSelect});
  final StudioTab current;
  final ValueChanged<StudioTab> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bg2,
        border: Border(top: BorderSide(color: AppColors.stroke)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              for (final tab in StudioTab.values)
                Expanded(child: _item(context, tab)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, StudioTab tab) {
    final selected = tab == current;
    final colors = studioGradient(tab);
    return GestureDetector(
      onTap: () => onSelect(tab),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  colors: [
                    colors.first.withValues(alpha: 0.32),
                    colors.last.withValues(alpha: 0.18),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? colors.first.withValues(alpha: 0.65)
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: selected ? 1.14 : 1,
              duration: const Duration(milliseconds: 280),
              child: Icon(
                studioIcon(tab),
                size: 24,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              width: selected ? 18 : 0,
              height: 3,
              margin: const EdgeInsets.only(bottom: 3),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Text(
              tab.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
