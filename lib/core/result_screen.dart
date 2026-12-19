import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../app/theme.dart';
import '../features/bigapp/stats_store.dart';
import '../features/pdf/pdf_viewer_screen.dart';
import '../features/pdf/smart/smart_name.dart';
import 'app_state.dart';
import 'catalog.dart';
import 'file_service.dart';
import 'native_bridge.dart';
import 'player/pro_player.dart';
import 'widgets.dart';

part 'result_screen_preview.dart';

/// Success screen after a tool produces a file: animated check, live
/// preview (ProPlayer for video/audio, image, first PDF page), before/after
/// sizes with a savings badge, and حفظ / مشاركة / فتح / أداة جديدة.
///
/// [kind] is one of pdf | video | image | audio | text (see kindForPath).
/// «أداة جديدة» pops back to the tools list (or calls [onNewTool] after
/// popping, when the caller wants to route somewhere specific).
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.outputPath,
    required this.kind,
    this.originalSizeBytes,
    this.title = 'تم بنجاح',
    this.onNewTool,
  });

  final String outputPath;
  final String kind;
  final int? originalSizeBytes;
  final String title;
  final VoidCallback? onNewTool;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _check = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  int? _outputSize;
  String? _pdfThumbPath;
  bool _pdfThumbFailed = false;

  String get _name => widget.outputPath.split('/').last;
  List<Color> get _colors => switch (widget.kind) {
    'pdf' => studioGradient(StudioTab.pdf),
    'image' => studioGradient(StudioTab.image),
    _ => studioGradient(StudioTab.video),
  };

  @override
  void initState() {
    super.initState();
    AppState.instance.success();
    _check.forward();
    _loadSizes();
    if (widget.kind == 'pdf') _renderPdfThumb();
    // v5 lifetime statistics (deduped by output path in the store).
    StatsStore.instance.recordOutput(
      output: File(widget.outputPath),
      kind: widget.kind,
      inputBytes: widget.originalSizeBytes,
    );
  }

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  Future<void> _loadSizes() async {
    try {
      final size = await File(widget.outputPath).length();
      if (mounted) setState(() => _outputSize = size);
    } catch (_) {
      if (mounted) setState(() => _outputSize = 0);
    }
  }

  Future<void> _renderPdfThumb() async {
    try {
      final tmp = await getTemporaryDirectory();
      final out =
          '${tmp.path}/result_thumb_${DateTime.now().millisecondsSinceEpoch}.png';
      await NativeBridge.renderPdfPage(
        pdfPath: widget.outputPath,
        pageIndex: 0,
        outPath: out,
        widthPx: 900,
      );
      if (mounted) setState(() => _pdfThumbPath = out);
    } catch (e) {
      debugPrint('[ResultScreen] pdf thumb: $e');
      if (mounted) setState(() => _pdfThumbFailed = true);
    }
  }

  Future<void> _share() async {
    AppState.instance.tap();
    try {
      await shareFile(widget.outputPath);
    } catch (e) {
      if (mounted) showError(context, e, 'المشاركة');
    }
  }

  Future<void> _saveAs() async {
    AppState.instance.tap();
    try {
      final ok = await saveAs(
        widget.outputPath,
        _name,
        mimeFor(widget.outputPath),
      );
      if (ok && mounted) showSnack(context, 'تم الحفظ في المكان اللي اخترته');
    } catch (e) {
      if (mounted) showError(context, e, 'الحفظ');
    }
  }

  void _open() {
    AppState.instance.tap();
    switch (widget.kind) {
      case 'pdf':
        Navigator.push(
          context,
          fadeThroughRoute(
            PdfViewerScreen(path: widget.outputPath, name: _name),
          ),
        );
      case 'video' || 'audio':
        Navigator.push(
          context,
          fadeThroughRoute(
            _MediaPreviewPage(
              title: _name,
              child: ProPlayer(
                widget.outputPath,
                isAudio: widget.kind == 'audio',
                autoPlay: true,
              ),
            ),
          ),
        );
      case 'image':
        Navigator.push(
          context,
          fadeThroughRoute(
            _MediaPreviewPage(
              title: _name,
              child: InteractiveViewer(
                child: Image.file(File(widget.outputPath)),
              ),
            ),
          ),
        );
      default:
        _share();
    }
  }

  /// Opens the professional reader in its annotation-capable UI.
  /// PdfReaderPro has no external annotate-mode parameter, so this
  /// lands in the reader where the draw/comment toolbar lives.
  void _editInReader() {
    AppState.instance.tap();
    Navigator.push(
      context,
      fadeThroughRoute(PdfViewerScreen(path: widget.outputPath, name: _name)),
    );
  }

  void _newTool() {
    AppState.instance.tap();
    Navigator.maybePop(context);
    widget.onNewTool?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: LuxuryBackground(
        accent: _colors,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
              Center(child: _animatedCheck()),
              const SizedBox(height: 14),
              Text(
                widget.title,
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                _name,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 20),
              _preview(theme),
              const SizedBox(height: 16),
              _sizesCard(theme),
              if (widget.kind == 'pdf') ...[
                const SizedBox(height: 12),
                SmartNameSuggestion(pdfPath: widget.outputPath),
              ],
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'حفظ باسم في مكان آخر',
                icon: Icons.save_alt_rounded,
                colors: _colors,
                onPressed: _saveAs,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _share,
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('مشاركة'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _open,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('فتح'),
                    ),
                  ),
                ],
              ),
              if (widget.kind == 'pdf') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _open,
                        icon: const Icon(Icons.menu_book_rounded),
                        label: const Text('افتح في القارئ'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _editInReader,
                        icon: const Icon(Icons.draw_rounded),
                        label: const Text('عدّل في القارئ'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _newTool,
                icon: const Icon(Icons.grid_view_rounded),
                label: const Text('أداة جديدة'),
              ),
              Text(
                'النتيجة محفوظة كمان في مكتبتي',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _animatedCheck() {
    return AnimatedBuilder(
      animation: _check,
      builder: (context, _) {
        final t = Curves.easeOutBack.transform(
          (_check.value / 0.55).clamp(0.0, 1.0),
        );
        return Transform.scale(
          scale: t,
          child: CustomPaint(
            size: const Size(92, 92),
            painter: _CheckPainter(
              progress: ((_check.value - 0.35) / 0.65).clamp(0.0, 1.0),
              colors: _colors,
            ),
          ),
        );
      },
    );
  }
}
