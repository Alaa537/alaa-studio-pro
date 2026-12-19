import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/native_bridge.dart';
import '../../../core/widgets.dart';
import '../../bigapp/drafts_store.dart';
import '../annotation/annotation_engine.dart';
import '../annotation/annotation_models.dart';
import '../annotation/annotation_toolbar.dart';
import '../pdf_service.dart';
import 'page_renderer.dart';
import 'reader_chrome.dart';
import 'reader_page.dart';
import 'reader_search.dart';
import 'reader_sheets.dart';
import 'reader_state.dart';

part 'reader_actions.dart';
part 'reader_build.dart';

/// Professional offline PDF reader: continuous vertical scroll, paged and
/// two-page spread layouts, pinch/double-tap zoom, reading themes, internal
/// brightness, bookmarks, per-file resume, full-text search and annotation
/// mode. Pages render through [PageRenderer] (LRU + prefetch).
class PdfReaderPro extends StatefulWidget {
  const PdfReaderPro({super.key, required this.path, required this.name});

  final String path;
  final String name;

  @override
  State<PdfReaderPro> createState() => _PdfReaderProState();
}

class _PdfReaderProState extends State<PdfReaderPro>
    with WidgetsBindingObserver {
  late final PageRenderer _renderer = PageRenderer(widget.path);
  late final AnnotationEngine _engine = AnnotationEngine(
    draftSaver: (json) async {
      await _prefs?.setString('annot_draft_$_fileKey', json);
      // v5: index the draft so «كمّل شغلك» can name/resume it.
      var size = 0;
      try {
        size = await File(widget.path).length();
      } catch (_) {}
      await DraftsStore.instance.registerAnnotationDraft(
        pdfPath: widget.path,
        pdfName: widget.name,
        sizeBytes: size,
      );
    },
  );
  SharedPreferences? _prefs;
  String _fileKey = '';

  ReaderFileState _state = const ReaderFileState();
  int _pageCount = 0;
  int _page = 0;
  String? _error;
  bool _ready = false;
  bool _chromeVisible = true;
  bool _annotateMode = false;
  bool _saving = false;

  PageController? _pageController;
  PageController? _spreadController;
  final _scrollController = ScrollController();
  double _verticalWidth = 0;
  bool _suppressScrollTracking = false;

  ExtractedText? _extracted;
  List<SearchHit> _hits = const [];
  Timer? _persistTimer;

  ReaderMode get _mode => _state.mode;

  /// setState bridge for the part-file extensions.
  void _rebuild(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Keep the screen on while reading; released on app pause/dispose.
    NativeBridge.setKeepScreenOn(true);
    // Free rotation inside the reader; portrait is restored on exit.
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    _scrollController.addListener(_onVerticalScroll);
    _init();
  }

  Future<void> _init() async {
    var size = 0;
    try {
      size = await File(widget.path).length();
    } catch (_) {}
    _fileKey = readerFileKey(widget.path, size);
    _prefs = await SharedPreferences.getInstance();
    _engine.loadDocument(
      AnnotationDocument.decode(_prefs?.getString('annot_draft_$_fileKey')),
    );
    _state = ReaderFileState.decode(
      _prefs?.getString('reader_state_$_fileKey'),
    );
    try {
      _pageCount = await NativeBridge.pdfPageCount(widget.path);
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code == 'password'
            ? 'الملف محمي بكلمة مرور، فمش قادر أعرضه مباشرة. '
                  'افتحه من أداة «حماية بكلمة مرور» واحفظ نسخة بدون حماية الأول.'
            : 'مش قادر أفتح الملف ده. ممكن يكون تالف أو مش PDF حقيقي.';
        _ready = true;
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'حصلت مشكلة أثناء فتح الملف.';
        _ready = true;
      });
      return;
    }
    if (!mounted) return;
    final restored = _pageCount == 0 ? 0 : _state.page.clamp(0, _pageCount - 1);
    setState(() {
      _page = restored;
      _ready = true;
    });
    _renderer.prefetchAround(_page, _pageCount);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _jumpToPage(_page, animate: false);
      if (restored > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('كمّلنا من صفحة ${restored + 1} 📖'),
            action: SnackBarAction(
              label: 'من الأول',
              onPressed: () => _goToPage(0),
            ),
          ),
        );
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      NativeBridge.setKeepScreenOn(false);
    } else if (state == AppLifecycleState.resumed && mounted) {
      NativeBridge.setKeepScreenOn(true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NativeBridge.setKeepScreenOn(false);
    _persistTimer?.cancel();
    _persistNow();
    unawaited(_engine.flushDraft());
    _engine.dispose();
    _renderer.dispose();
    _pageController?.dispose();
    _spreadController?.dispose();
    _scrollController.dispose();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  // ---------------------------------------------------------- persistence
  void _persistNow() {
    _prefs?.setString(
      'reader_state_$_fileKey',
      _state.copyWith(page: _page).encode(),
    );
  }

  void _persistSoon() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 500), _persistNow);
  }

  void _updateState(ReaderFileState next) {
    setState(() => _state = next);
    _persistNow();
  }

  // ------------------------------------------------------------ navigation
  void _onPageChanged(int page) {
    if (page == _page) return;
    setState(() => _page = page);
    _renderer.prefetchAround(page, _pageCount);
    _persistSoon();
  }

  void _goToPage(int page) {
    final target = page.clamp(0, _pageCount - 1);
    _onPageChanged(target);
    _jumpToPage(target, animate: true);
  }

  void _jumpToPage(int page, {required bool animate}) {
    switch (_effectiveMode(context)) {
      case ReaderMode.vertical:
        if (_scrollController.hasClients && _verticalWidth > 0) {
          _suppressScrollTracking = true;
          final offset = (_verticalOffsetOf(page) - 64).clamp(
            0.0,
            double.infinity,
          );
          final done = animate
              ? _scrollController.animateTo(
                  offset,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                )
              : Future<void>.sync(() => _scrollController.jumpTo(offset));
          unawaited(done.whenComplete(() => _suppressScrollTracking = false));
        }
      case ReaderMode.horizontal:
        final c = _pageController;
        if (c != null && c.hasClients) {
          if (animate) {
            unawaited(
              c.animateToPage(
                page,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOut,
              ),
            );
          } else {
            c.jumpToPage(page);
          }
        }
      case ReaderMode.spread:
        final c = _spreadController;
        if (c != null && c.hasClients) {
          if (animate) {
            unawaited(
              c.animateToPage(
                page ~/ 2,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOut,
              ),
            );
          } else {
            c.jumpToPage(page ~/ 2);
          }
        }
    }
  }

  ReaderMode _effectiveMode(BuildContext context) {
    if (_mode == ReaderMode.spread &&
        MediaQuery.orientationOf(context) == Orientation.portrait) {
      return ReaderMode.horizontal;
    }
    return _mode;
  }

  // ------------------------------------------------------- vertical layout
  double _verticalItemHeight(int page) =>
      (_verticalWidth - 24) / _renderer.aspectOf(page) + 16;

  static const double _verticalTopPad = 72;

  double _verticalOffsetOf(int page) {
    var offset = _verticalTopPad;
    for (var i = 0; i < page; i++) {
      offset += _verticalItemHeight(i);
    }
    return offset;
  }

  void _onVerticalScroll() {
    if (_suppressScrollTracking ||
        _mode != ReaderMode.vertical ||
        _verticalWidth <= 0 ||
        !_scrollController.hasClients) {
      return;
    }
    final center =
        _scrollController.offset +
        _scrollController.position.viewportDimension / 2;
    var offset = _verticalTopPad;
    for (var i = 0; i < _pageCount; i++) {
      final h = _verticalItemHeight(i);
      if (center < offset + h) {
        _onPageChanged(i);
        return;
      }
      offset += h;
    }
    _onPageChanged(_pageCount - 1);
  }

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const Spacer(),
                    EmptyState(
                      icon: Icons.lock_rounded,
                      title: 'مش قادر أعرض الملف',
                      subtitle: _error!,
                      colors: studioGradient(StudioTab.pdf),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            )
          : _buildReader(context),
    );
  }
}
