import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/catalog.dart';
import '../core/file_service.dart';
import '../core/jobs/job_manager.dart';
import '../core/jobs/job_mini_bar.dart';
import '../core/jobs/processing_screen.dart';
import '../core/native_bridge.dart';
import '../core/widgets.dart';
import '../features/assistant/assistant_brain.dart';
import '../features/bigapp/cleanup_screen.dart';
import '../features/bigapp/draft_resume.dart';
import '../features/bigapp/drafts_screen.dart';
import '../features/bigapp/shortcut_target.dart';
import '../features/bigapp/stats_widgets.dart';
import '../features/debug/ffmpeg_capabilities_screen.dart';
import '../features/bigapp/whats_new.dart';
import '../features/debug/ffmpeg_capabilities.dart';
import '../features/pdf/smart/smart_registry.dart';
import '../features/developer/developer_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/widgets/media_open.dart';
import '../features/image/image_screen.dart';
import '../features/library/library_screen.dart';
import '../features/pdf/pdf_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/tools/tools_screen.dart';
import '../features/video/video_compress_tool.dart';
import '../features/video/video_screen.dart';
import 'theme.dart';

part 'shell_nav.dart';

/// v4 shell: 4 tabs (الرئيسية/الأدوات/مكتبتي/المزيد) built locally on top
/// of the unchanged [StudioTab] catalog. Studio screens (PDF/Video/Image)
/// live in the same IndexedStack as sub-pages of Tools, opened with
/// focusTool + nonce exactly like the old shell. Glass bottom bar with a
/// sliding capsule on phones, NavigationRail at >=600dp, JobMiniBar above
/// the bar. No floating assistant bubble anymore.
enum _Page { home, tools, library, more, pdf, video, image }

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  _Page _page = _Page.home;
  _Page _returnPage = _Page.tools; // where back from a studio lands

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

  PdfToolPreset? _pdfPreset;
  int _pdfPresetNonce = 0;
  String? _videoPreset;
  int _videoPresetNonce = 0;
  ImageToolPreset? _imagePreset;
  int _imagePresetNonce = 0;

  bool get _inStudio => _page.index >= _Page.pdf.index;
  int get _navIndex => _inStudio ? 1 : _page.index;

  @override
  void initState() {
    super.initState();
    JobManager.instance.onOpenJobRequested = (jobId) {
      if (!mounted) return;
      Navigator.push(context, fadeThroughRoute(ProcessingScreen(jobId: jobId)));
    };
    _consumeSharedFile();
    // v5: probe FFmpeg capabilities once (cached afterwards), handle
    // launcher shortcuts, and show «ما الجديد» once after an update.
    FfmpegCapabilities.ensureProbed();
    NativeBridge.onShortcut = (extras) {
      if (mounted) _handleShortcut(extras);
    };
    _consumeShortcut();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        maybeShowWhatsNew(
          context,
          onboardingDone: AppState.instance.onboardingDone.value,
        );
      }
    });
  }

  Future<void> _consumeShortcut() async {
    final extras = await NativeBridge.consumeShortcut();
    if (extras != null && mounted) _handleShortcut(extras);
  }

  void _handleShortcut(Map<String, String> extras) {
    final target = parseShortcutExtras(extras);
    if (target == null) return;
    switch (target.action) {
      case ShortcutAction.scanDocument:
      case ShortcutAction.compressVideo:
        final tool = toolById(target.toolId ?? '');
        if (tool != null) _openTool(tool);
      case ShortcutAction.openPdf:
      case ShortcutAction.playVideo:
        _pickAndOpen(target.pickKind ?? 'pdf');
    }
  }

  Future<void> _pickAndOpen(String kind) async {
    final picked = await pickOne(
      extensions: kind == 'pdf'
          ? const ['pdf']
          : const ['mp4', 'mkv', 'mov', 'webm', 'avi', 'm4v'],
    );
    if (picked == null || !mounted) return;
    openMediaFile(context, path: picked.path, name: picked.name, kind: kind);
  }

  /// A file shared/opened into the app opens in the right surface:
  /// PDF reader, ProPlayer for video/audio, image tool for pictures.
  Future<void> _consumeSharedFile() async {
    final shared = await NativeBridge.consumeSharedFile();
    if (shared == null || !mounted) return;
    final path = shared['path']!;
    final mime = shared['mime'] ?? '';
    final name = shared['name'] ?? path.split('/').last;
    final kind = mime == 'application/pdf'
        ? 'pdf'
        : mime.startsWith('video/')
        ? 'video'
        : mime.startsWith('audio/')
        ? 'audio'
        : mime.startsWith('image/')
        ? 'image'
        : kindForPath(path);
    if (kind == 'image') {
      final tool = toolById('img_filters');
      if (tool != null) _openTool(tool, filePath: path);
    } else if (kind == 'pdf' || kind == 'video' || kind == 'audio') {
      openMediaFile(context, path: path, name: name, kind: kind);
    } else {
      showSnack(
        context,
        'استلمنا الملف، بس نوعه مش مدعوم للتعديل.',
        error: true,
      );
      return;
    }
    if (mounted) showSnack(context, 'تم استلام الملف، جاهز للتعديل ✨');
  }

  void _openTool(ToolDef tool, {String? filePath, String? preset}) {
    AppState.instance.tap();
    // Reference v4 tool: full ToolScaffold + JobManager + ResultScreen flow.
    // v5 smart PDF tools + scanner: full screens of their own.
    final smart = buildSmartTool(
      tool.id,
      initialFiles: filePath == null
          ? const []
          : [PickedFile(filePath, filePath.split('/').last, 0)],
    );
    if (smart != null) {
      Navigator.push(context, fadeThroughRoute(smart));
      return;
    }
    if (tool.id == 'vid_compress' && filePath == null && preset == null) {
      Navigator.push(context, fadeThroughRoute(const VideoCompressTool()));
      return;
    }
    setState(() {
      if (!_inStudio) _returnPage = _page;
      switch (tool.tab) {
        case StudioTab.pdf:
          _page = _Page.pdf;
          _pdfTool = tool.id;
          _pdfNonce++;
          if (preset != null) {
            _pdfPreset = switch (preset) {
              'print' => PdfToolPreset.print,
              'sign' => PdfToolPreset.sign,
              _ => null,
            };
            if (_pdfPreset != null) _pdfPresetNonce++;
          }
          if (filePath != null) {
            _incomingPdf = filePath;
            _incomingPdfNonce++;
          }
        case StudioTab.video:
          _page = _Page.video;
          _videoTool = tool.id;
          _videoNonce++;
          if (preset != null) {
            _videoPreset = preset;
            _videoPresetNonce++;
          }
          if (filePath != null) {
            _incomingVideo = filePath;
            _incomingVideoNonce++;
          }
        case StudioTab.image:
          _page = _Page.image;
          _imageTool = tool.id;
          _imageNonce++;
          if (preset == 'emailSmall') {
            _imagePreset = ImageToolPreset.emailSmall;
            _imagePresetNonce++;
          }
          if (filePath != null) {
            _incomingImage = filePath;
            _incomingImageNonce++;
          }
        case StudioTab.home:
        case StudioTab.developer:
          break;
      }
    });
  }

  void _openStudio(StudioTab tab) {
    AppState.instance.tap();
    setState(() {
      if (!_inStudio) _returnPage = _page;
      _page = switch (tab) {
        StudioTab.pdf => _Page.pdf,
        StudioTab.video => _Page.video,
        StudioTab.image => _Page.image,
        _ => _page,
      };
    });
  }

  void _selectNav(int index) {
    AppState.instance.tap();
    setState(() => _page = _Page.values[index]);
  }

  void _assistantNavigate(AssistantReply reply) {
    if (reply.toolId != null) {
      final tool = toolById(reply.toolId!);
      if (tool != null) _openTool(tool);
      return;
    }
    switch (reply.route) {
      case 'library':
        setState(() => _page = _Page.library);
      case 'settings' || 'developer':
        setState(() => _page = _Page.more);
      case 'search':
        setState(() {
          _page = _Page.home;
          _searchNonce++;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final body = IndexedStack(
      index: _page.index,
      children: [
        HomeScreen(
          onOpenTool: _openTool,
          onOpenStudio: _openStudio,
          onOpenLibrary: () => _selectNav(2),
          onOpenMore: () => _selectNav(3),
          onAssistantNavigate: _assistantNavigate,
          focusSearchNonce: _searchNonce,
        ),
        ToolsScreen(onOpenTool: (tool) => _openTool(tool)),
        const LibraryScreen(embedded: true),
        const _MoreScreen(),
        PdfScreen(
          focusTool: _pdfTool,
          focusNonce: _pdfNonce,
          incomingFile: _incomingPdf,
          incomingNonce: _incomingPdfNonce,
          preset: _pdfPreset,
          presetNonce: _pdfPresetNonce,
        ),
        VideoScreen(
          focusTool: _videoTool,
          focusNonce: _videoNonce,
          incomingFile: _incomingVideo,
          incomingNonce: _incomingVideoNonce,
          preset: _videoPreset,
          presetNonce: _videoPresetNonce,
        ),
        ImageScreen(
          focusTool: _imageTool,
          focusNonce: _imageNonce,
          incomingFile: _incomingImage,
          incomingNonce: _incomingImageNonce,
          preset: _imagePreset,
          presetNonce: _imagePresetNonce,
        ),
      ],
    );
    return PopScope(
      canPop: !_inStudio,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _inStudio) setState(() => _page = _returnPage);
      },
      child: Scaffold(
        body: wide
            ? Row(
                children: [
                  _GlassRail(current: _navIndex, onSelect: _selectNav),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: body),
                        const JobMiniBar(),
                      ],
                    ),
                  ),
                ],
              )
            : body,
        bottomNavigationBar: wide
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const JobMiniBar(),
                  _GlassBottomNav(current: _navIndex, onSelect: _selectNav),
                ],
              ),
      ),
    );
  }
}
