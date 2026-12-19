import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart'
    show PdfCompressionLevel, PdfPageSize;

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';
import '../image/image_ops.dart' show opPagePrintMode;
import 'pdf_logic.dart';
import 'pdf_service.dart';
import 'pdf_viewer_screen.dart';

class PdfScreen extends StatefulWidget {
  const PdfScreen({
    super.key,
    this.focusTool,
    this.focusNonce = 0,
    this.incomingFile,
    this.incomingNonce = 0,
  });
  final String? focusTool;
  final int focusNonce;
  final String? incomingFile;
  final int incomingNonce;

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  String _tool = 'pdf_view';
  PickedFile? _file;
  int? _pages;
  String? _password;
  bool _busy = false;
  String? _progressLabel;
  double? _progress;

  // merge / images-to-pdf lists
  final List<PickedFile> _mergeFiles = [];
  final List<PickedFile> _imageFiles = [];
  PickedFile? _stampImage;

  // organize state
  List<int> _order = [];
  final Map<int, int> _rotations = {};
  final Set<int> _deleted = {};

  final _rangeCtrl = TextEditingController(text: '1-2');
  final _textCtrl = TextEditingController();
  final _watermarkCtrl = TextEditingController(text: 'سري');
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _pageCtrl = TextEditingController(text: '1');

  double _fontSize = 22;
  double _watermarkSize = 54;
  double _watermarkOpacity = 0.28;
  double _stampWidth = 150;
  double _bodyFontSize = 16;
  String _textPosition = 'bottom';
  String _corner = 'bottomRight';
  bool _blankAtStart = false;
  bool _withTotal = true;
  bool _protectMode = true;
  PdfCompressionLevel _compression = PdfCompressionLevel.normal;
  Color _textColor = const Color(0xFF1E1E3C);

  final List<List<Offset>> _signature = [];

  // v2 tools state
  int _duplicateTimes = 2;
  DuplicateMode _duplicateMode = DuplicateMode.eachPage;
  final _metaTitleCtrl = TextEditingController();
  final _metaAuthorCtrl = TextEditingController();
  final _metaSubjectCtrl = TextEditingController();
  final _metaKeywordsCtrl = TextEditingController();
  final _batesPrefixCtrl = TextEditingController(text: 'DOC');
  final _batesStartCtrl = TextEditingController(text: '1');
  int _batesDigits = 4;
  bool _batesWithDate = false;
  int _pageSizeIndex = 0;
  double _pageMargin = 24;
  final _headerCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();

  // v3 tools state
  bool _cleanAnnotations = true;
  bool _cleanFlatten = true;
  int _chunkSize = 5;
  bool _oddPages = true;
  PickedFile? _insertFile;
  final _insertAfterCtrl = TextEditingController(text: '1');
  PickedFile? _compareFile;
  String? _compareReport;
  double _redactX = 0.1;
  double _redactY = 0.1;
  double _redactW = 0.6;
  double _redactH = 0.08;
  String _printMode = 'gray';
  int _printWidth = 1600;

  static const _colors = [
    Color(0xFF1E1E3C),
    Color(0xFFD32F2F),
    Color(0xFF1565C0),
    Color(0xFF2E7D32),
    Color(0xFF6A1B9A),
    Color(0xFFF57C00),
    Colors.white,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.focusTool != null) _tool = widget.focusTool!;
    if (widget.incomingFile != null) {
      _loadIncoming(widget.incomingFile!);
    }
  }

  @override
  void didUpdateWidget(PdfScreen old) {
    super.didUpdateWidget(old);
    if (widget.focusNonce != old.focusNonce && widget.focusTool != null) {
      setState(() => _tool = widget.focusTool!);
    }
    if (widget.incomingNonce != old.incomingNonce &&
        widget.incomingFile != null) {
      _loadIncoming(widget.incomingFile!);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _rangeCtrl,
      _textCtrl,
      _watermarkCtrl,
      _titleCtrl,
      _bodyCtrl,
      _newPasswordCtrl,
      _pageCtrl,
      _metaTitleCtrl,
      _metaAuthorCtrl,
      _metaSubjectCtrl,
      _metaKeywordsCtrl,
      _batesPrefixCtrl,
      _batesStartCtrl,
      _headerCtrl,
      _footerCtrl,
      _insertAfterCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadIncoming(String path) async {
    final f = File(path);
    if (!await f.exists()) return;
    await _setFile(PickedFile(path, path.split('/').last, await f.length()));
  }

  Future<void> _pickMain() async {
    try {
      final picked = await pickOne(extensions: ['pdf'], title: 'اختر ملف PDF');
      if (picked != null) await _setFile(picked);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الملف');
    }
  }

  Future<void> _setFile(PickedFile picked) async {
    setState(() {
      _file = picked;
      _pages = null;
      _password = null;
      _deleted.clear();
      _rotations.clear();
      _order = [];
    });
    await _refreshInfo();
  }

  Future<void> _refreshInfo() async {
    final file = _file;
    if (file == null) return;
    try {
      final info = await PdfService.instance.info(
        file.path,
        password: _password,
      );
      if (!mounted) return;
      setState(() {
        _pages = info.pages;
        _order = List.generate(info.pages, (i) => i);
      });
    } on PdfPasswordException {
      if (!mounted) return;
      final pw = await _askPassword();
      if (pw == null || pw.isEmpty) {
        if (mounted) {
          showSnack(
            context,
            'الملف محمي بكلمة مرور. أدخل كلمة المرور الصحيحة عشان تكمل.',
            error: true,
          );
        }
        return;
      }
      _password = pw;
      await _refreshInfo();
    } catch (e) {
      if (mounted) {
        showSnack(
          context,
          'مش قادر أقرأ الملف ده. ممكن يكون تالف أو مش PDF حقيقي.',
          error: true,
        );
      }
    }
  }

  Future<String?> _askPassword() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ملف محمي 🔒'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('الملف ده محمي بكلمة مرور. اكتبها عشان تفتحه:'),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور',
                prefixIcon: Icon(Icons.lock_rounded),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('فتح'),
          ),
        ],
      ),
    );
  }

  bool get _needsFile =>
      !['pdf_merge', 'pdf_images_to_pdf', 'pdf_text_to_pdf'].contains(_tool);

  Future<void> _run(
    String action,
    Future<File> Function() op, {
    String kind = 'pdf',
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = null;
      _progressLabel = null;
    });
    try {
      final file = await op();
      final rec = await AppState.instance.registerOutput(file, kind);
      await AppState.instance.markToolUsed(_tool);
      if (mounted) await showResultSheet(context, rec);
    } on PdfPasswordException {
      if (mounted) {
        showSnack(
          context,
          'الملف محمي بكلمة مرور أو كلمة المرور غلط. جرّب تاني.',
          error: true,
        );
      }
    } on FormatException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showError(context, e, action);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
          _progressLabel = null;
        });
      }
    }
  }

  int get _pageNumber => int.tryParse(_pageCtrl.text.trim()) ?? 1;

  @override
  Widget build(BuildContext context) {
    final colors = studioGradient(StudioTab.pdf);
    return LuxuryBackground(
      accent: colors,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
          children: [
            _header(colors),
            const SizedBox(height: 16),
            StepHeader(step: _file == null && _needsFile ? 0 : 1),
            const SizedBox(height: 18),
            if (_needsFile) ...[_fileCard(colors), const SizedBox(height: 18)],
            const SectionTitle(
              title: 'أدوات PDF',
              subtitle: 'اضغط مطولًا على أي أداة لشرحها',
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: toolsOf(StudioTab.pdf).length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 176,
              ),
              itemBuilder: (context, i) {
                final tool = toolsOf(StudioTab.pdf)[i];
                return FadeSlideIn(
                  index: i,
                  child: ToolTile(
                    tool: tool,
                    selected: _tool == tool.id,
                    showFavorite: true,
                    onTap: () => setState(() => _tool = tool.id),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    toolById(_tool)?.title ?? '',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    toolById(_tool)?.help ?? '',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  PanelSwitcher(panelKey: _tool, child: _panel(colors)),
                  if (_busy) ...[
                    const SizedBox(height: 18),
                    LuxuryProgress(value: _progress, colors: colors),
                    if (_progressLabel != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _progressLabel!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(List<Color> colors) {
    return Row(
      children: [
        GradientIcon(
          icon: Icons.picture_as_pdf_rounded,
          colors: colors,
          size: 56,
          iconSize: 30,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'استوديو PDF',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                'دمج • تقسيم • توقيع • حماية — كله بدون إنترنت',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _fileCard(List<Color> colors) {
    final file = _file;
    if (file == null) {
      return EmptyState(
        icon: Icons.picture_as_pdf_rounded,
        title: 'اختر ملف PDF الأول',
        subtitle: 'بعدها هتقدر تستخدم كل الأدوات اللي تحت على الملف ده.',
        actionLabel: 'اختيار ملف PDF',
        colors: colors,
        onAction: _pickMain,
      );
    }
    return GlassCard(
      child: Row(
        children: [
          GradientIcon(icon: Icons.description_rounded, colors: colors),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  _pages == null
                      ? formatBytes(file.sizeBytes)
                      : '$_pages صفحة • ${formatBytes(file.sizeBytes)}'
                            '${_password != null ? ' • 🔓 مفتوح بكلمة مرور' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'عرض الملف',
            icon: const Icon(Icons.visibility_rounded),
            onPressed: _openViewer,
          ),
          IconButton(
            tooltip: 'تغيير الملف',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: _pickMain,
          ),
        ],
      ),
    );
  }

  void _openViewer() {
    final file = _file;
    if (file == null) return;
    Navigator.push(
      context,
      fadeThroughRoute(PdfViewerScreen(path: file.path, name: file.name)),
    );
  }

  Widget _panel(List<Color> colors) {
    if (_needsFile && _file == null) {
      return PrimaryButton(
        label: 'اختيار ملف PDF',
        icon: Icons.folder_open_rounded,
        colors: colors,
        onPressed: _pickMain,
      );
    }
    return switch (_tool) {
      'pdf_view' => _viewPanel(colors),
      'pdf_merge' => _mergePanel(colors),
      'pdf_split' => _splitPanel(colors),
      'pdf_pages' => _pagesPanel(colors),
      'pdf_add_text' => _addTextPanel(colors),
      'pdf_watermark' => _watermarkPanel(colors),
      'pdf_stamp_image' => _stampPanel(colors),
      'pdf_sign' => _signPanel(colors),
      'pdf_page_numbers' => _numbersPanel(colors),
      'pdf_blank_page' => _blankPanel(colors),
      'pdf_images_to_pdf' => _imagesToPdfPanel(colors),
      'pdf_text_to_pdf' => _textToPdfPanel(colors),
      'pdf_extract_text' => _extractPanel(colors),
      'pdf_password' => _passwordPanel(colors),
      'pdf_to_images' => _toImagesPanel(colors),
      'pdf_compress' => _compressPanel(colors),
      'pdf_reverse' => _reversePanel(colors),
      'pdf_duplicate' => _duplicatePanel(colors),
      'pdf_metadata' => _metadataPanel(colors),
      'pdf_bates' => _batesPanel(colors),
      'pdf_resize_pages' => _resizePagesPanel(colors),
      'pdf_header_footer' => _headerFooterPanel(colors),
      'pdf_clean' => _cleanPanel(colors),
      'pdf_split_chunks' => _splitChunksPanel(colors),
      'pdf_odd_even' => _oddEvenPanel(colors),
      'pdf_insert' => _insertPanel(colors),
      'pdf_compare' => _comparePanel(colors),
      'pdf_redact' => _redactPanel(colors),
      'pdf_print_mode' => _printModePanel(colors),
      _ => const SizedBox.shrink(),
    };
  }

  // -------------------------------------------------------------- panels
  Widget _compressionPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'مستوى الضغط عند الحفظ',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (label, level) in [
              ('بدون ضغط', PdfCompressionLevel.none),
              ('عادي', PdfCompressionLevel.normal),
              ('أقصى ضغط', PdfCompressionLevel.best),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _compression == level,
                onSelected: (_) => setState(() => _compression = level),
              ),
          ],
        ),
      ],
    );
  }

  Widget _viewPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrimaryButton(
          label: 'فتح وعرض الصفحات',
          icon: Icons.visibility_rounded,
          colors: colors,
          onPressed: _openViewer,
        ),
        const SizedBox(height: 18),
        _compressionPicker(),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                  'ضغط الملف',
                  () => PdfService.instance.recompress(
                    _file!.path,
                    level: _compression,
                    password: _password,
                  ),
                ),
          icon: const Icon(Icons.compress_rounded),
          label: const Text('حفظ نسخة مضغوطة بالمستوى المختار'),
        ),
      ],
    );
  }

  Widget _fileListEditor(
    List<PickedFile> files,
    void Function(int index) onRemove,
    void Function(int index, int dir) onMove,
  ) {
    if (files.isEmpty) {
      return Text(
        'لسه مخترتش ملفات.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Column(
      children: [
        for (var i = 0; i < files.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.stroke),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.card,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      files[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحريك لفوق',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                    onPressed: i == 0 ? null : () => onMove(i, -1),
                  ),
                  IconButton(
                    tooltip: 'تحريك لتحت',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_downward_rounded, size: 19),
                    onPressed: i == files.length - 1
                        ? null
                        : () => onMove(i, 1),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 19),
                    onPressed: () => onRemove(i),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _moveInList(List<PickedFile> list, int i, int dir) {
    setState(() {
      final item = list.removeAt(i);
      list.insert(i + dir, item);
    });
  }

  Widget _mergePanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            try {
              final picked = await pickMany(
                extensions: ['pdf'],
                title: 'اختر ملفات PDF للدمج',
              );
              if (picked.isNotEmpty) {
                setState(() => _mergeFiles.addAll(picked));
              }
            } catch (e) {
              if (mounted) showError(context, e, 'اختيار الملفات');
            }
          },
          icon: const Icon(Icons.add_rounded),
          label: const Text('إضافة ملفات PDF'),
        ),
        const SizedBox(height: 14),
        _fileListEditor(
          _mergeFiles,
          (i) => setState(() => _mergeFiles.removeAt(i)),
          (i, d) => _moveInList(_mergeFiles, i, d),
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'دمج ${_mergeFiles.length} ملف',
          icon: Icons.merge_type_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _mergeFiles.length < 2
              ? null
              : () => _run(
                  'دمج الملفات',
                  () => PdfService.instance.merge(
                    _mergeFiles.map((e) => e.path).toList(),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _splitPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _rangeCtrl,
          keyboardType: TextInputType.text,
          decoration: InputDecoration(
            labelText: 'الصفحات المطلوبة',
            hintText: 'مثال: 1-3, 5, 8',
            helperText: _pages == null ? null : 'الملف فيه $_pages صفحة',
            prefixIcon: const Icon(Icons.content_cut_rounded),
          ),
        ),
        const SizedBox(height: 16),
        _compressionPicker(),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'استخراج الصفحات',
          icon: Icons.call_split_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'استخراج الصفحات',
            () => PdfService.instance.extractPages(
              _file!.path,
              _rangeCtrl.text,
              password: _password,
              compression: _compression,
            ),
          ),
        ),
      ],
    );
  }

  Widget _pagesPanel(List<Color> colors) {
    if (_pages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'حرّك الصفحات، دوّرها، أو علّم على اللي عاوز تحذفه، وبعدين احفظ.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        for (var pos = 0; pos < _order.length; pos++) _pageRow(pos),
        const SizedBox(height: 8),
        _compressionPicker(),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'حفظ الترتيب الجديد',
          icon: Icons.save_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'تنظيم الصفحات',
            () => PdfService.instance.organize(
              _file!.path,
              order: _order.where((i) => !_deleted.contains(i)).toList(),
              rotations: _rotations,
              password: _password,
              compression: _compression,
            ),
          ),
        ),
      ],
    );
  }

  Widget _pageRow(int pos) {
    final pageIndex = _order[pos];
    final deleted = _deleted.contains(pageIndex);
    final turns = (_rotations[pageIndex] ?? 0) % 4;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: deleted
              ? const Color(0xFF5A1F2B).withValues(alpha: 0.5)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.stroke),
        ),
        child: Row(
          children: [
            Icon(
              Icons.description_rounded,
              color: deleted ? Colors.redAccent : AppColors.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'صفحة ${pageIndex + 1}'
                '${turns != 0 ? ' • مدوّرة ${turns * 90}°' : ''}'
                '${deleted ? ' • هتتحذف' : ''}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: deleted ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            IconButton(
              tooltip: 'تحريك لفوق',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.arrow_upward_rounded, size: 19),
              onPressed: pos == 0
                  ? null
                  : () => setState(() {
                      final item = _order.removeAt(pos);
                      _order.insert(pos - 1, item);
                    }),
            ),
            IconButton(
              tooltip: 'تحريك لتحت',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.arrow_downward_rounded, size: 19),
              onPressed: pos == _order.length - 1
                  ? null
                  : () => setState(() {
                      final item = _order.removeAt(pos);
                      _order.insert(pos + 1, item);
                    }),
            ),
            IconButton(
              tooltip: 'تدوير 90°',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.rotate_right_rounded, size: 19),
              onPressed: () => setState(() {
                _rotations[pageIndex] = ((_rotations[pageIndex] ?? 0) + 1) % 4;
              }),
            ),
            IconButton(
              tooltip: deleted ? 'استرجاع' : 'حذف الصفحة',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                deleted
                    ? Icons.restore_from_trash_rounded
                    : Icons.delete_outline_rounded,
                size: 19,
                color: deleted ? Colors.greenAccent : Colors.redAccent,
              ),
              onPressed: () => setState(() {
                if (deleted) {
                  _deleted.remove(pageIndex);
                } else {
                  _deleted.add(pageIndex);
                }
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _colorRow(Color selected, ValueChanged<Color> onPick) {
    return Wrap(
      spacing: 10,
      children: [
        for (final c in _colors)
          GestureDetector(
            onTap: () => onPick(c),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected == c ? AppColors.gold : AppColors.stroke,
                  width: selected == c ? 3 : 1,
                ),
              ),
              child: selected == c
                  ? Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: c == Colors.white ? Colors.black : Colors.white,
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  Widget _pageNumberField() {
    return TextField(
      controller: _pageCtrl,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: 'رقم الصفحة',
        helperText: _pages == null ? null : 'من 1 إلى $_pages',
        prefixIcon: const Icon(Icons.numbers_rounded),
      ),
    );
  }

  Widget _addTextPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _textCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'النص اللي عاوز تكتبه',
            hintText: 'مثال: تمت المراجعة ✅',
            prefixIcon: Icon(Icons.text_fields_rounded),
          ),
        ),
        const SizedBox(height: 14),
        _pageNumberField(),
        const SizedBox(height: 14),
        Text(
          'حجم الخط: ${_fontSize.round()}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _fontSize,
          min: 10,
          max: 64,
          divisions: 27,
          onChanged: (v) => setState(() => _fontSize = v),
        ),
        Text('مكان النص', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (label, value) in [
              ('أعلى الصفحة', 'top'),
              ('المنتصف', 'center'),
              ('أسفل الصفحة', 'bottom'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _textPosition == value,
                onSelected: (_) => setState(() => _textPosition = value),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text('لون النص', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _colorRow(_textColor, (c) => setState(() => _textColor = c)),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'إضافة النص وحفظ',
          icon: Icons.text_fields_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () {
            if (_textCtrl.text.trim().isEmpty) {
              showSnack(context, 'اكتب النص الأول.', error: true);
              return;
            }
            _run(
              'إضافة النص',
              () => PdfService.instance.addText(
                _file!.path,
                text: _textCtrl.text.trim(),
                pageNumber: _pageNumber,
                fontSize: _fontSize,
                color: _textColor,
                position: _textPosition,
                password: _password,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _watermarkPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _watermarkCtrl,
          decoration: const InputDecoration(
            labelText: 'نص العلامة المائية',
            hintText: 'مثال: سري / اسمك',
            prefixIcon: Icon(Icons.water_drop_rounded),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'حجم الخط: ${_watermarkSize.round()}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _watermarkSize,
          min: 24,
          max: 110,
          divisions: 43,
          onChanged: (v) => setState(() => _watermarkSize = v),
        ),
        Text(
          'الشفافية: ${(_watermarkOpacity * 100).round()}%',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _watermarkOpacity,
          min: 0.08,
          max: 0.8,
          divisions: 36,
          onChanged: (v) => setState(() => _watermarkOpacity = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'تطبيق على كل الصفحات',
          icon: Icons.water_drop_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () {
            if (_watermarkCtrl.text.trim().isEmpty) {
              showSnack(context, 'اكتب نص العلامة المائية الأول.', error: true);
              return;
            }
            _run(
              'إضافة العلامة المائية',
              () => PdfService.instance.watermark(
                _file!.path,
                text: _watermarkCtrl.text.trim(),
                fontSize: _watermarkSize,
                opacity: _watermarkOpacity,
                password: _password,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _cornerPicker() {
    return Wrap(
      spacing: 8,
      children: [
        for (final (label, value) in [
          ('أسفل يمين', 'bottomRight'),
          ('أسفل يسار', 'bottomLeft'),
          ('أعلى يمين', 'topRight'),
          ('أعلى يسار', 'topLeft'),
          ('المنتصف', 'center'),
        ])
          ChoiceChip(
            label: Text(label),
            selected: _corner == value,
            onSelected: (_) => setState(() => _corner = value),
          ),
      ],
    );
  }

  Widget _stampPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await pickImage();
            if (picked != null) setState(() => _stampImage = picked);
          },
          icon: const Icon(Icons.image_rounded),
          label: Text(
            _stampImage == null
                ? 'اختيار صورة الختم'
                : 'الصورة: ${_stampImage!.name}',
          ),
        ),
        if (_stampImage != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              File(_stampImage!.path),
              height: 130,
              fit: BoxFit.contain,
            ),
          ),
        ],
        const SizedBox(height: 14),
        _pageNumberField(),
        const SizedBox(height: 14),
        Text(
          'عرض الختم: ${_stampWidth.round()} نقطة',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _stampWidth,
          min: 60,
          max: 320,
          divisions: 26,
          onChanged: (v) => setState(() => _stampWidth = v),
        ),
        Text('المكان', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _cornerPicker(),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'ختم الصورة وحفظ',
          icon: Icons.image_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _stampImage == null
              ? null
              : () => _run(
                  'ختم الصورة',
                  () async => PdfService.instance.stampImage(
                    _file!.path,
                    imageBytes: await File(_stampImage!.path).readAsBytes(),
                    pageNumber: _pageNumber,
                    widthPt: _stampWidth,
                    corner: _corner,
                    password: _password,
                  ),
                ),
        ),
      ],
    );
  }

  Future<Uint8List> _signaturePng() async {
    const w = 900.0;
    const h = 420.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = const Color(0xFF14204D)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _signature) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx * w, stroke.first.dy * h);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx * w, p.dy * h);
      }
      canvas.drawPath(path, paint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Widget _signPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ارسم توقيعك هنا بإصبعك:',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 10),
        Container(
          height: 190,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.stroke),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              Offset norm(Offset p) => Offset(
                (p.dx / constraints.maxWidth).clamp(0, 1),
                (p.dy / constraints.maxHeight).clamp(0, 1),
              );
              return GestureDetector(
                onPanStart: (d) =>
                    setState(() => _signature.add([norm(d.localPosition)])),
                onPanUpdate: (d) => setState(() {
                  if (_signature.isNotEmpty) {
                    _signature.last.add(norm(d.localPosition));
                  }
                }),
                child: CustomPaint(
                  painter: _SignaturePainter(_signature),
                  size: Size.infinite,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            TextButton.icon(
              onPressed: _signature.isEmpty
                  ? null
                  : () => setState(() => _signature.removeLast()),
              icon: const Icon(Icons.undo_rounded),
              label: const Text('تراجع'),
            ),
            TextButton.icon(
              onPressed: _signature.isEmpty
                  ? null
                  : () => setState(() => _signature.clear()),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('مسح الكل'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _pageNumberField(),
        const SizedBox(height: 14),
        Text(
          'عرض التوقيع: ${_stampWidth.round()} نقطة',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _stampWidth,
          min: 60,
          max: 320,
          divisions: 26,
          onChanged: (v) => setState(() => _stampWidth = v),
        ),
        Text('المكان', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _cornerPicker(),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'وضع التوقيع وحفظ',
          icon: Icons.draw_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _signature.isEmpty
              ? null
              : () => _run(
                  'وضع التوقيع',
                  () async => PdfService.instance.stampImage(
                    _file!.path,
                    imageBytes: await _signaturePng(),
                    pageNumber: _pageNumber,
                    widthPt: _stampWidth,
                    corner: _corner,
                    password: _password,
                    prefix: 'pdf_signed',
                  ),
                ),
        ),
      ],
    );
  }

  Widget _numbersPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إظهار العدد الكلي (مثال: 3 / 10)'),
          value: _withTotal,
          onChanged: (v) => setState(() => _withTotal = v),
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          label: 'ترقيم كل الصفحات',
          icon: Icons.format_list_numbered_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'ترقيم الصفحات',
            () => PdfService.instance.addPageNumbers(
              _file!.path,
              password: _password,
              withTotal: _withTotal,
            ),
          ),
        ),
      ],
    );
  }

  Widget _blankPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('في بداية الملف'),
              selected: _blankAtStart,
              onSelected: (_) => setState(() => _blankAtStart = true),
            ),
            ChoiceChip(
              label: const Text('في نهاية الملف'),
              selected: !_blankAtStart,
              onSelected: (_) => setState(() => _blankAtStart = false),
            ),
          ],
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'إضافة الصفحة الفاضية',
          icon: Icons.note_add_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'إضافة صفحة فاضية',
            () => PdfService.instance.addBlankPage(
              _file!.path,
              atStart: _blankAtStart,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _imagesToPdfPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            try {
              final picked = await pickImages();
              if (picked.isNotEmpty) {
                setState(() => _imageFiles.addAll(picked));
              }
            } catch (e) {
              if (mounted) showError(context, e, 'اختيار الصور');
            }
          },
          icon: const Icon(Icons.add_photo_alternate_rounded),
          label: const Text('إضافة صور'),
        ),
        const SizedBox(height: 14),
        _fileListEditor(
          _imageFiles,
          (i) => setState(() => _imageFiles.removeAt(i)),
          (i, d) => _moveInList(_imageFiles, i, d),
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'إنشاء PDF من ${_imageFiles.length} صورة',
          icon: Icons.picture_as_pdf_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _imageFiles.isEmpty
              ? null
              : () => _run(
                  'إنشاء PDF من الصور',
                  () => PdfService.instance.imagesToPdf(
                    _imageFiles.map((e) => e.path).toList(),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _textToPdfPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            labelText: 'العنوان (اختياري)',
            prefixIcon: Icon(Icons.title_rounded),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _bodyCtrl,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'النص',
            hintText: 'اكتب أو الصق النص هنا…',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'حجم الخط: ${_bodyFontSize.round()}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _bodyFontSize,
          min: 11,
          max: 28,
          divisions: 17,
          onChanged: (v) => setState(() => _bodyFontSize = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'إنشاء ملف PDF',
          icon: Icons.note_alt_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'إنشاء PDF من النص',
            () => PdfService.instance.textToPdf(
              title: _titleCtrl.text,
              body: _bodyCtrl.text,
              fontSize: _bodyFontSize,
            ),
          ),
        ),
      ],
    );
  }

  Widget _extractPanel(List<Color> colors) {
    return PrimaryButton(
      label: 'استخراج النص كملف TXT',
      icon: Icons.text_snippet_rounded,
      colors: colors,
      busy: _busy,
      onPressed: () => _run(
        'استخراج النص',
        () => PdfService.instance.extractText(_file!.path, password: _password),
        kind: 'text',
      ),
    );
  }

  Widget _passwordPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('حماية بكلمة مرور'),
              selected: _protectMode,
              onSelected: (_) => setState(() => _protectMode = true),
            ),
            ChoiceChip(
              label: const Text('إزالة الحماية'),
              selected: !_protectMode,
              onSelected: (_) => setState(() => _protectMode = false),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_protectMode) ...[
          TextField(
            controller: _newPasswordCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور الجديدة',
              helperText: '4 حروف على الأقل — احفظها كويس!',
              prefixIcon: Icon(Icons.lock_rounded),
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'حماية الملف (AES-256)',
            icon: Icons.lock_rounded,
            colors: colors,
            busy: _busy,
            onPressed: () => _run(
              'حماية الملف',
              () => PdfService.instance.protect(
                _file!.path,
                newPassword: _newPasswordCtrl.text,
                currentPassword: _password,
              ),
            ),
          ),
        ] else ...[
          Text(
            _password != null
                ? 'الملف مفتوح حاليًا بكلمة المرور. هنحفظ نسخة من غير حماية.'
                : 'لو الملف محمي، هنطلب منك كلمة المرور الأول.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'حفظ نسخة بدون حماية',
            icon: Icons.lock_open_rounded,
            colors: colors,
            busy: _busy,
            onPressed: () async {
              var pw = _password;
              pw ??= await _askPassword();
              if (pw == null || pw.isEmpty || !mounted) return;
              await _run(
                'إزالة الحماية',
                () => PdfService.instance.removePassword(
                  _file!.path,
                  password: pw!,
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ v2 panels
  Widget _compressPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'الحجم الحالي: ${formatBytes(_file?.sizeBytes ?? 0)}. '
          'الضغط الأقصى بيصغّر الملف أكتر، خصوصًا لو فيه صور.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        _compressionPicker(),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'ضغط وحفظ نسخة أصغر',
          icon: Icons.compress_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'ضغط الملف',
            () => PdfService.instance.recompress(
              _file!.path,
              level: _compression,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _reversePanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'هنعكس ترتيب الصفحات كلها: آخر صفحة هتبقى الأولى. '
          'مفيد لو الملف اتمسح ضوئيًا بالمقلوب.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'عكس ترتيب الصفحات',
          icon: Icons.swap_vert_circle_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'عكس الترتيب',
            () => PdfService.instance.reversePages(
              _file!.path,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _duplicatePanel(List<Color> colors) {
    final pages = _pages ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('عدد مرات التكرار')),
            IconButton(
              tooltip: 'أقل',
              onPressed: _duplicateTimes > 2
                  ? () => setState(() => _duplicateTimes--)
                  : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            Text(
              '$_duplicateTimes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            IconButton(
              tooltip: 'أكثر',
              onPressed: _duplicateTimes < 10
                  ? () => setState(() => _duplicateTimes++)
                  : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('كل صفحة ورا نفسها (1,1,2,2)'),
              selected: _duplicateMode == DuplicateMode.eachPage,
              onSelected: (_) =>
                  setState(() => _duplicateMode = DuplicateMode.eachPage),
            ),
            ChoiceChip(
              label: const Text('الملف كله ورا بعضه (1,2,1,2)'),
              selected: _duplicateMode == DuplicateMode.wholeDocument,
              onSelected: (_) =>
                  setState(() => _duplicateMode = DuplicateMode.wholeDocument),
            ),
          ],
        ),
        if (pages > 0) ...[
          const SizedBox(height: 10),
          Text(
            'النتيجة: ${pages * _duplicateTimes} صفحة بدل $pages.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'تكرار وحفظ',
          icon: Icons.content_copy_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'تكرار الصفحات',
            () => PdfService.instance.duplicatePages(
              _file!.path,
              times: _duplicateTimes,
              mode: _duplicateMode,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _loadMetadata() async {
    final file = _file;
    if (file == null || _busy) return;
    setState(() => _busy = true);
    try {
      final meta = await PdfService.instance.readMetadata(
        file.path,
        password: _password,
      );
      if (!mounted) return;
      setState(() {
        _metaTitleCtrl.text = meta.title;
        _metaAuthorCtrl.text = meta.author;
        _metaSubjectCtrl.text = meta.subject;
        _metaKeywordsCtrl.text = meta.keywords;
      });
      showSnack(context, 'تمت قراءة بيانات الملف ✅');
    } catch (e) {
      if (mounted) showError(context, e, 'قراءة البيانات');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _metadataPanel(List<Color> colors) {
    Widget field(TextEditingController c, String label, IconData icon) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: Icon(icon),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _loadMetadata,
          icon: const Icon(Icons.download_rounded),
          label: const Text('قراءة البيانات الحالية من الملف'),
        ),
        const SizedBox(height: 16),
        field(_metaTitleCtrl, 'عنوان الملف', Icons.title_rounded),
        field(_metaAuthorCtrl, 'اسم المؤلف', Icons.person_rounded),
        field(_metaSubjectCtrl, 'الموضوع', Icons.subject_rounded),
        field(
          _metaKeywordsCtrl,
          'كلمات مفتاحية (افصل بفاصلة)',
          Icons.key_rounded,
        ),
        PrimaryButton(
          label: 'حفظ البيانات في نسخة جديدة',
          icon: Icons.save_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'حفظ البيانات',
            () => PdfService.instance.writeMetadata(
              _file!.path,
              metadata: PdfMetadata(
                title: _metaTitleCtrl.text,
                author: _metaAuthorCtrl.text,
                subject: _metaSubjectCtrl.text,
                keywords: _metaKeywordsCtrl.text,
              ),
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _batesPanel(List<Color> colors) {
    final preview = batesLabel(
      prefix: _batesPrefixCtrl.text,
      startNumber: int.tryParse(_batesStartCtrl.text.trim()) ?? 1,
      index: 0,
      digits: _batesDigits,
      date: _batesWithDate ? DateTime.now() : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _batesPrefixCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'البادئة (مثال: DOC)',
                  prefixIcon: Icon(Icons.abc_rounded),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _batesStartCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'رقم البداية',
                  prefixIcon: Icon(Icons.pin_rounded),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final d in [3, 4, 5, 6])
              ChoiceChip(
                label: Text('$d خانات'),
                selected: _batesDigits == d,
                onSelected: (_) => setState(() => _batesDigits = d),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إضافة تاريخ اليوم جنب الرقم'),
          value: _batesWithDate,
          onChanged: (v) => setState(() => _batesWithDate = v),
        ),
        Text(
          'معاينة أول ختم: $preview',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            for (final (label, value) in [
              ('أسفل يمين', 'bottomRight'),
              ('أسفل يسار', 'bottomLeft'),
              ('أعلى يمين', 'topRight'),
              ('أعلى يسار', 'topLeft'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _corner == value,
                onSelected: (_) => setState(() => _corner = value),
              ),
          ],
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'ختم كل الصفحات',
          icon: Icons.confirmation_number_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'الترقيم الرسمي',
            () => PdfService.instance.batesStamp(
              _file!.path,
              prefix: _batesPrefixCtrl.text,
              startNumber: int.tryParse(_batesStartCtrl.text.trim()) ?? 1,
              digits: _batesDigits,
              withDate: _batesWithDate,
              corner: _corner,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _resizePagesPanel(List<Color> colors) {
    const presets = <(String, ui.Size)>[
      ('A4', PdfPageSize.a4),
      ('A5', PdfPageSize.a5),
      ('Letter', PdfPageSize.letter),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (var i = 0; i < presets.length; i++)
              ChoiceChip(
                label: Text(presets[i].$1),
                selected: _pageSizeIndex == i,
                onSelected: (_) => setState(() => _pageSizeIndex = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const SizedBox(width: 86, child: Text('الهامش')),
            Expanded(
              child: Slider(
                value: _pageMargin,
                min: 0,
                max: 72,
                divisions: 12,
                onChanged: (v) => setState(() => _pageMargin = v),
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                '${_pageMargin.round()} نقطة',
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
        Text(
          'المحتوى هيتصغّر أو يتكبّر عشان يملأ المقاس الجديد من غير قص.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'توحيد مقاس الصفحات',
          icon: Icons.fit_screen_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'تغيير مقاس الصفحات',
            () => PdfService.instance.resizePages(
              _file!.path,
              targetSize: presets[_pageSizeIndex].$2,
              marginPt: _pageMargin,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _headerFooterPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _headerCtrl,
          decoration: const InputDecoration(
            labelText: 'الترويسة (أعلى كل صفحة)',
            hintText: 'مثال: شركة الأمل — تقرير شهري',
            prefixIcon: Icon(Icons.vertical_align_top_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _footerCtrl,
          decoration: const InputDecoration(
            labelText: 'التذييل (أسفل كل صفحة)',
            hintText: 'مثال: صفحة {page} من {total}',
            prefixIcon: Icon(Icons.vertical_align_bottom_rounded),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'تقدر تستخدم {page} لرقم الصفحة و{total} لعدد الصفحات الكلي.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'تطبيق على كل الصفحات',
          icon: Icons.view_day_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'الترويسة والتذييل',
            () => PdfService.instance.headerFooter(
              _file!.path,
              header: _headerCtrl.text,
              footer: _footerCtrl.text,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _toImagesPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'هيتم تحويل كل صفحة لصورة PNG وحفظها في مكتبتي.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'تحويل كل الصفحات لصور',
          icon: Icons.collections_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _busy ? null : _convertToImages,
        ),
      ],
    );
  }

  Future<void> _convertToImages() async {
    final file = _file;
    if (file == null) return;
    setState(() {
      _busy = true;
      _progress = 0;
    });
    try {
      final count = await NativeBridge.pdfPageCount(file.path);
      OutputRecord? last;
      for (var i = 0; i < count; i++) {
        if (!mounted) return;
        setState(() {
          _progress = (i + 1) / count;
          _progressLabel = 'جارٍ تحويل صفحة ${i + 1} من $count…';
        });
        final out = await OutputDirs.newFile(
          'image',
          'pdf_page_${i + 1}',
          'png',
        );
        await NativeBridge.renderPdfPage(
          pdfPath: file.path,
          pageIndex: i,
          outPath: out.path,
          widthPx: 1600,
        );
        last = await AppState.instance.registerOutput(out, 'image');
      }
      await AppState.instance.markToolUsed(_tool);
      if (mounted && last != null) {
        showSnack(context, 'تم تحويل $count صفحة لصور ✅');
        await showResultSheet(context, last, title: 'تم تحويل $count صفحة 🎉');
      }
    } catch (e) {
      if (mounted) {
        showSnack(
          context,
          'تعذر التحويل. لو الملف محمي بكلمة مرور، احفظ نسخة بدون حماية الأول.',
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
          _progressLabel = null;
        });
      }
    }
  }
  // ------------------------------------------------------------- v3 panels

  Widget _sliderRow(
    String label,
    double value,
    double min,
    double max,
    String display,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 92, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(width: 52, child: Text(display, textAlign: TextAlign.end)),
      ],
    );
  }

  Widget _cleanPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('مسح التعليقات والروابط'),
          subtitle: const Text('يشيل كل التعليقات والروابط القابلة للضغط'),
          value: _cleanAnnotations,
          onChanged: (v) => setState(() => _cleanAnnotations = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تسطيح حقول النماذج'),
          subtitle: const Text('يثبّت البيانات المكتوبة فمحدش يعدّلها'),
          value: _cleanFlatten,
          onChanged: (v) => setState(() => _cleanFlatten = v),
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          label: 'تنظيف وحفظ نسخة',
          icon: Icons.cleaning_services_rounded,
          colors: colors,
          busy: _busy,
          onPressed: (!_cleanAnnotations && !_cleanFlatten)
              ? null
              : () => _run(
                  'تنظيف الملف',
                  () => PdfService.instance.cleanAndFlatten(
                    _file!.path,
                    removeAnnotations: _cleanAnnotations,
                    flattenForms: _cleanFlatten,
                    password: _password,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _splitChunksPanel(List<Color> colors) {
    final pages = _pages ?? 0;
    final parts = pages == 0 ? 0 : (pages + _chunkSize - 1) ~/ _chunkSize;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'كل جزء هيبقى ملف PDF مستقل في مكتبتي.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'صفحات الجزء',
          _chunkSize.toDouble(),
          1,
          50,
          '$_chunkSize',
          (v) => setState(() => _chunkSize = v.round()),
        ),
        if (pages > 0)
          Text(
            'الملف $pages صفحة ← هيتقسم $parts جزء.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'تقسيم الملف',
          icon: Icons.content_copy_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _busy ? null : _runSplitChunks,
        ),
      ],
    );
  }

  Future<void> _runSplitChunks() async {
    final file = _file;
    if (file == null || _busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
    });
    try {
      final files = await PdfService.instance.splitChunks(
        file.path,
        chunkSize: _chunkSize,
        password: _password,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _progress = done / total;
              _progressLabel = 'جارٍ حفظ الجزء $done من $total…';
            });
          }
        },
      );
      OutputRecord? last;
      for (final f in files) {
        last = await AppState.instance.registerOutput(f, 'pdf');
      }
      await AppState.instance.markToolUsed(_tool);
      if (mounted && last != null) {
        showSnack(context, 'تم تقسيم الملف إلى ${files.length} جزء ✅');
        await showResultSheet(
          context,
          last,
          title: 'تم إنشاء ${files.length} جزء 🎉',
        );
      }
    } on FormatException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showError(context, e, 'تقسيم الملف');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
          _progressLabel = null;
        });
      }
    }
  }

  Widget _oddEvenPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('الصفحات الفردية (1، 3، 5…)'),
              selected: _oddPages,
              onSelected: (_) => setState(() => _oddPages = true),
            ),
            ChoiceChip(
              label: const Text('الصفحات الزوجية (2، 4، 6…)'),
              selected: !_oddPages,
              onSelected: (_) => setState(() => _oddPages = false),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'للطباعة على وجهين: اطبع الفردي، اقلب الورق، وبعدين اطبع الزوجي.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'استخراج الصفحات',
          icon: Icons.format_list_numbered_rtl_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'استخراج الصفحات',
            () => PdfService.instance.extractOddEven(
              _file!.path,
              odd: _oddPages,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickSecondPdf(void Function(PickedFile) onPicked) async {
    try {
      final picked = await pickOne(extensions: ['pdf'], title: 'اختر ملف PDF');
      if (picked != null && mounted) setState(() => onPicked(picked));
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الملف');
    }
  }

  Widget _secondFileCard(PickedFile? file, String emptyLabel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.stroke),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf_rounded, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              file?.name ?? emptyLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (file != null)
            Text(
              formatBytes(file.sizeBytes),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  Widget _insertPanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _secondFileCard(_insertFile, 'لسه مخترتش الملف اللي هيتدرج'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _pickSecondPdf((f) => _insertFile = f),
          icon: const Icon(Icons.post_add_rounded),
          label: const Text('اختيار الملف اللي هيتدرج'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _insertAfterCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'يتدرج بعد صفحة رقم',
            helperText: _pages == null
                ? '0 يعني في أول الملف'
                : 'من 0 (الأول) إلى $_pages (الآخر)',
            prefixIcon: const Icon(Icons.vertical_align_center_rounded),
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'إدراج وحفظ',
          icon: Icons.post_add_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _insertFile == null
              ? null
              : () => _run(
                  'إدراج الملف',
                  () => PdfService.instance.insertPdf(
                    _file!.path,
                    insertPath: _insertFile!.path,
                    afterPage: int.tryParse(_insertAfterCtrl.text.trim()) ?? 0,
                    password: _password,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _comparePanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _secondFileCard(_compareFile, 'لسه مخترتش الملف التاني'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _pickSecondPdf((f) {
            _compareFile = f;
            _compareReport = null;
          }),
          icon: const Icon(Icons.compare_rounded),
          label: const Text('اختيار الملف التاني للمقارنة'),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'مقارنة الملفين',
          icon: Icons.compare_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _compareFile == null || _busy ? null : _runCompare,
        ),
        if (_compareReport != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.stroke),
            ),
            child: SelectableText(
              _compareReport!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _runCompare() async {
    final a = _file;
    final b = _compareFile;
    if (a == null || b == null || _busy) return;
    setState(() => _busy = true);
    try {
      final factsA = await PdfService.instance.facts(
        a.path,
        password: _password,
      );
      final factsB = await PdfService.instance.facts(b.path);
      final report = pdfCompareReport(factsA, factsB);
      final out = await OutputDirs.newFile('text', 'pdf_compare', 'txt');
      await out.writeAsString(report, flush: true);
      await AppState.instance.registerOutput(out, 'text');
      await AppState.instance.markToolUsed(_tool);
      if (mounted) {
        setState(() => _compareReport = report);
        showSnack(context, 'تمت المقارنة، والتقرير اتحفظ في مكتبتي ✅');
      }
    } catch (e) {
      if (mounted) showError(context, e, 'مقارنة الملفين');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _redactPanel(List<Color> colors) {
    String pct(double v) => '${(v * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _pageCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'رقم الصفحة',
            helperText: _pages == null ? null : 'الملف فيه $_pages صفحة',
            prefixIcon: const Icon(Icons.visibility_off_rounded),
          ),
        ),
        const SizedBox(height: 10),
        _sliderRow(
          'من الشمال',
          _redactX,
          0,
          0.9,
          pct(_redactX),
          (v) => setState(() => _redactX = v),
        ),
        _sliderRow(
          'من فوق',
          _redactY,
          0,
          0.95,
          pct(_redactY),
          (v) => setState(() => _redactY = v),
        ),
        _sliderRow(
          'العرض',
          _redactW,
          0.05,
          1,
          pct(_redactW),
          (v) => setState(() => _redactW = v),
        ),
        _sliderRow(
          'الارتفاع',
          _redactH,
          0.02,
          0.6,
          pct(_redactH),
          (v) => setState(() => _redactH = v),
        ),
        const SizedBox(height: 6),
        // Mini page preview showing where the black box will land.
        Center(
          child: Container(
            width: 150,
            height: 200,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.stroke),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: _redactX * 150,
                  top: _redactY * 200,
                  width: _redactW * 150,
                  height: _redactH * 200,
                  child: Container(color: Colors.black),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'ملحوظة: التغطية بصرية. لو المعلومة حساسة جدًا، استخدم بعدها '
          'أداة «وضع الطباعة الذكي» عشان الصفحة تتعاد رسمها والنص المخفي يختفي نهائيًا.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'تغطية الجزء وحفظ',
          icon: Icons.visibility_off_rounded,
          colors: colors,
          busy: _busy,
          onPressed: () => _run(
            'تغطية الجزء الحساس',
            () => PdfService.instance.redactArea(
              _file!.path,
              pageNumber: _pageNumber,
              xFrac: _redactX,
              yFrac: _redactY,
              wFrac: _redactW,
              hFrac: _redactH,
              password: _password,
            ),
          ),
        ),
      ],
    );
  }

  Widget _printModePanel(List<Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, mode) in [
              ('رمادي — توفير حبر', 'gray'),
              ('أبيض وأسود — أقصى توفير', 'bw'),
              ('عكس ألوان — وضع ليلي', 'invert'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _printMode == mode,
                onSelected: (_) => setState(() => _printMode = mode),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final (label, width) in [
              ('جودة متوسطة', 1200),
              ('جودة عالية', 1600),
              ('جودة قصوى', 2200),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _printWidth == width,
                onSelected: (_) => setState(() => _printWidth = width),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'الصفحات هتتعاد رسمها كصور بالوضع المختار. النص مش هيبقى قابل '
          'للتحديد بعد التحويل، لكن الشكل هيبقى زي الأصل بالظبط.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'تحويل وحفظ PDF جديد',
          icon: Icons.print_rounded,
          colors: colors,
          busy: _busy,
          onPressed: _busy ? null : _runPrintMode,
        ),
      ],
    );
  }

  Future<void> _runPrintMode() async {
    final file = _file;
    if (file == null || _busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
    });
    final tempFiles = <File>[];
    try {
      final count = await NativeBridge.pdfPageCount(file.path);
      if (count <= 0) {
        throw const FormatException('مش قادر أقرأ صفحات الملف ده.');
      }
      final tmp = await getTemporaryDirectory();
      final pageImages = <String>[];
      for (var i = 0; i < count; i++) {
        if (!mounted) return;
        setState(() {
          _progress = (i + 1) / (count + 1);
          _progressLabel = 'جارٍ معالجة صفحة ${i + 1} من $count…';
        });
        final rendered = File(
          '${tmp.path}/print_${DateTime.now().millisecondsSinceEpoch}_$i.png',
        );
        tempFiles.add(rendered);
        await NativeBridge.renderPdfPage(
          pdfPath: file.path,
          pageIndex: i,
          outPath: rendered.path,
          widthPx: _printWidth,
        );
        final bytes = await rendered.readAsBytes();
        final transformed = await compute(opPagePrintMode, {
          'bytes': bytes,
          'mode': _printMode,
        });
        await rendered.writeAsBytes(transformed, flush: true);
        pageImages.add(rendered.path);
      }
      final out = await PdfService.instance.pdfFromPageImages(pageImages);
      final rec = await AppState.instance.registerOutput(out, 'pdf');
      await AppState.instance.markToolUsed(_tool);
      if (mounted) await showResultSheet(context, rec);
    } on FormatException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) {
        showSnack(
          context,
          'تعذر التحويل. لو الملف محمي بكلمة مرور، احفظ نسخة بدون حماية الأول.',
          error: true,
        );
      }
    } finally {
      for (final f in tempFiles) {
        try {
          await f.delete();
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
          _progressLabel = null;
        });
      }
    }
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF14204D)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()
        ..moveTo(stroke.first.dx * size.width, stroke.first.dy * size.height);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}
