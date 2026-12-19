import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/theme.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';

/// PDF viewer rendering pages with Android's built-in PdfRenderer —
/// fully offline, no extra viewer package needed.
class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({super.key, required this.path, required this.name});
  final String path;
  final String name;

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  final _controller = PageController();
  int _pageCount = 0;
  int _current = 0;
  String? _error;
  final Map<int, Future<String>> _renders = {};

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    try {
      final count = await NativeBridge.pdfPageCount(widget.path);
      if (mounted) setState(() => _pageCount = count);
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code == 'password'
            ? 'الملف محمي بكلمة مرور، فمش قادر أعرضه مباشرة. افتحه من أداة «حماية بكلمة مرور» واحفظ نسخة بدون حماية الأول.'
            : 'مش قادر أفتح الملف ده. ممكن يكون تالف أو مش PDF حقيقي.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'حصلت مشكلة أثناء فتح الملف.');
      }
    }
  }

  Future<String> _render(int index) {
    return _renders.putIfAbsent(index, () async {
      final tmp = await getTemporaryDirectory();
      final out = '${tmp.path}/pdfview_${widget.path.hashCode}_$index.png';
      await NativeBridge.renderPdfPage(
        pdfPath: widget.path,
        pageIndex: index,
        outPath: out,
        widthPx: 1400,
      );
      return out;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'مشاركة',
            icon: const Icon(Icons.share_rounded),
            onPressed: () async {
              try {
                await shareFile(widget.path);
              } catch (e) {
                if (context.mounted) showError(context, e, 'المشاركة');
              }
            },
          ),
        ],
      ),
      body: LuxuryBackground(
        accent: studioGradient(StudioTab.pdf),
        child: SafeArea(
          child: _error != null
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: EmptyState(
                    icon: Icons.lock_rounded,
                    title: 'مش قادر أعرض الملف',
                    subtitle: _error!,
                    colors: studioGradient(StudioTab.pdf),
                  ),
                )
              : _pageCount == 0
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Expanded(
                      child: PageView.builder(
                        controller: _controller,
                        itemCount: _pageCount,
                        onPageChanged: (i) => setState(() => _current = i),
                        itemBuilder: (context, index) {
                          return FutureBuilder<String>(
                            future: _render(index),
                            builder: (context, snap) {
                              if (snap.connectionState !=
                                  ConnectionState.done) {
                                return const Center(
                                  child: CircularProgressIndicator(),
                                );
                              }
                              if (snap.hasError || snap.data == null) {
                                return const Center(
                                  child: Text('تعذر عرض الصفحة دي'),
                                );
                              }
                              return Padding(
                                padding: const EdgeInsets.all(14),
                                child: InteractiveViewer(
                                  maxScale: 5,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 24,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Image.file(
                                      File(snap.data!),
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'الصفحة اللي قبلها',
                            onPressed: _current > 0
                                ? () => _controller.previousPage(
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeOut,
                                  )
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.stroke),
                            ),
                            child: Text(
                              'صفحة ${_current + 1} من $_pageCount',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'الصفحة اللي بعدها',
                            onPressed: _current < _pageCount - 1
                                ? () => _controller.nextPage(
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeOut,
                                  )
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
