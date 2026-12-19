import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'image_ops.dart';

/// Image Studio: filters, crop/rotate, text, drawing, frames, resize,
/// collage, palette, format conversion and more — all on-device.
/// Everything runs on-device; heavy work goes through compute().
class ImageScreen extends StatefulWidget {
  const ImageScreen({
    super.key,
    this.focusTool,
    this.focusNonce = 0,
    this.incomingFile,
    this.incomingNonce = 0,
  });

  /// Tool id (from the catalog) to select when [focusNonce] changes.
  final String? focusTool;
  final int focusNonce;

  /// Image path handed over from another studio / a share intent.
  final String? incomingFile;
  final int incomingNonce;

  @override
  State<ImageScreen> createState() => _ImageScreenState();
}

/// One freehand stroke, points normalized to 0..1 of the image rect so it
/// composites correctly at the image's natural resolution.
class _Stroke {
  _Stroke(this.color, this.widthFrac);
  final Color color;

  /// Stroke width as a fraction of the image width.
  final double widthFrac;
  final List<Offset> points = [];
}

const List<Color> _kPalette = [
  Colors.white,
  Colors.black,
  Color(0xFFF5C86B), // gold
  Color(0xFFFF5E3A),
  Color(0xFFFF4D8D),
  Color(0xFF7C4DFF),
  Color(0xFF00D4FF),
  Color(0xFF00B894),
];

class _ImageScreenState extends State<ImageScreen> {
  String _toolId = 'img_filters';

  Uint8List? _original;
  Uint8List? _current;
  String? _sourceName;
  ({int width, int height})? _dims;
  final List<Uint8List> _history = [];
  bool _showOriginal = false;
  bool _busy = false;

  // Export options.
  String _format = 'jpg';
  double _quality = 92;

  // Filters tool.
  ImageFilter _filter = ImageFilter.none;
  Adjustments _adj = const Adjustments();
  Uint8List? _preview;
  Timer? _previewDebounce;
  int _previewSeq = 0;

  // Text tool.
  final TextEditingController _textCtrl = TextEditingController();
  double _textSizePct = 7; // % of image width
  Color _textColor = Colors.white;
  int _textPos = 2; // 0 top, 1 center, 2 bottom

  // Draw tool.
  final List<_Stroke> _strokes = [];
  _Stroke? _activeStroke;
  Color _drawColor = const Color(0xFFFF4D8D);
  double _drawWidth = 6; // display px on a ~360px-wide preview

  // Frame tool.
  double _frameThickness = 24;
  Color _frameColor = Colors.white;

  // Resize tool.
  double _resizePercent = 50;

  // Collage tool.
  List<PickedFile> _collageFiles = [];
  List<Uint8List> _collageThumbs = [];
  double _collageGap = 12;

  // Social pad tool.
  int _socialIndex = 0;
  static const _socialPresets = <(String, double, double)>[
    ('ستوري / ريلز 9:16', 9, 16),
    ('بوست مربع 1:1', 1, 1),
    ('بوست طولي 4:5', 4, 5),
  ];

  // Color picker tool.
  ({int r, int g, int b, String hex})? _pickedColor;

  // Batch tool.
  List<PickedFile> _batchFiles = [];
  double _batchPercent = 50;
  double _batchQuality = 85;
  ({int done, int total})? _batchProgress;

  // v2 tools state.
  List<({int r, int g, int b, String hex, double share})> _palette = [];
  double _cornerRadiusPct = 8;
  bool _cornerShadow = true;
  String _convertFormat = 'webp';
  int _targetKb = 200;
  double _selectiveHue = 0;
  double _selectiveTolerance = 35;

  // v3 tools state.
  CensorMode _censorMode = CensorMode.pixelate;
  double _censorX = 0.25;
  double _censorY = 0.2;
  double _censorW = 0.5;
  double _censorH = 0.35;
  double _censorStrength = 16;
  ArtEffect _artEffect = ArtEffect.vignette;
  double _artStrength = 0.6;
  final TextEditingController _memeTopCtrl = TextEditingController();
  final TextEditingController _memeBottomCtrl = TextEditingController();
  double _memeSizePct = 9;
  int _gridCols = 3;
  int _gridRows = 3;
  PickedFile? _logoFile;
  String _logoCorner = 'bottomRight';
  double _logoSize = 22;
  double _logoOpacity = 0.85;
  double _autoStrength = 0.7;
  String _mirrorMode = 'leftToRight';

  bool get _hasImage => _current != null;
  bool get _standaloneTool =>
      _toolId == 'img_collage' || _toolId == 'img_batch';

  @override
  void initState() {
    super.initState();
    if (widget.focusTool != null) _toolId = widget.focusTool!;
    final incoming = widget.incomingFile;
    if (incoming != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadIncoming(incoming),
      );
    }
  }

  @override
  void didUpdateWidget(ImageScreen old) {
    super.didUpdateWidget(old);
    if (widget.focusNonce != old.focusNonce && widget.focusTool != null) {
      setState(() => _toolId = widget.focusTool!);
    }
    if (widget.incomingNonce != old.incomingNonce &&
        widget.incomingFile != null) {
      _loadIncoming(widget.incomingFile!);
    }
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    _textCtrl.dispose();
    _memeTopCtrl.dispose();
    _memeBottomCtrl.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Loading / history
  // -------------------------------------------------------------------------

  Future<void> _loadIncoming(String path) async {
    final file = File(path);
    if (!await file.exists()) return;
    await _loadFile(
      PickedFile(path, path.split('/').last, await file.length()),
    );
  }

  Future<void> _loadFile(PickedFile file) async {
    setState(() => _busy = true);
    try {
      final bytes = await file.file.readAsBytes();
      final size = await compute(opImageSize, {'bytes': bytes});
      if (!mounted) return;
      setState(() {
        _original = bytes;
        _current = bytes;
        _sourceName = file.name;
        _dims = (width: size['width']! as int, height: size['height']! as int);
        _history.clear();
        _showOriginal = false;
        _resetFilterState();
        _strokes.clear();
        _pickedColor = null;
        _palette = [];
      });
    } catch (e) {
      if (mounted) showError(context, e, 'فتح الصورة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _resetFilterState() {
    _filter = ImageFilter.none;
    _adj = const Adjustments();
    _preview = null;
    _previewSeq++;
  }

  /// Pushes [next] as the new current image, keeping undo history (max 10).
  Future<void> _commit(Uint8List next, {String? toolId}) async {
    final size = await compute(opImageSize, {'bytes': next});
    if (!mounted) return;
    setState(() {
      if (_current != null) {
        _history.add(_current!);
        if (_history.length > 10) _history.removeAt(0);
      }
      _current = next;
      _original ??= next;
      _dims = (width: size['width']! as int, height: size['height']! as int);
      _showOriginal = false;
      _resetFilterState();
      _strokes.clear();
    });
    if (toolId != null) AppState.instance.markToolUsed(toolId);
  }

  Future<void> _undo() async {
    if (_history.isEmpty) return;
    final prev = _history.removeLast();
    final size = await compute(opImageSize, {'bytes': prev});
    if (!mounted) return;
    setState(() {
      _current = prev;
      _dims = (width: size['width']! as int, height: size['height']! as int);
      _resetFilterState();
      _strokes.clear();
    });
    AppState.instance.tap();
  }

  Future<void> _pick({required bool camera}) async {
    try {
      final file = await pickImage(camera: camera);
      if (file != null) await _loadFile(file);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الصورة');
    }
  }

  /// Runs a compute op on the current image and commits the result.
  Future<void> _runOp(
    Uint8List Function(Map<String, Object?>) op,
    Map<String, Object?> args, {
    required String action,
    required String toolId,
  }) async {
    if (!_hasImage || _busy) return;
    setState(() => _busy = true);
    try {
      final out = await compute(op, {
        'bytes': _current,
        'format': _format,
        'quality': _quality.round(),
        ...args,
      });
      await _commit(out, toolId: toolId);
      if (mounted) showSnack(context, 'تم $action ✅');
    } catch (e) {
      if (mounted) showError(context, e, action);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // -------------------------------------------------------------------------
  // Filters live preview (debounced compute)
  // -------------------------------------------------------------------------

  void _schedulePreview() {
    _previewDebounce?.cancel();
    if (!_hasImage) return;
    if (_filter == ImageFilter.none && _adj.isIdentity) {
      setState(() => _preview = null);
      return;
    }
    final seq = ++_previewSeq;
    _previewDebounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final out = await compute(opApplyFilter, {
          'bytes': _current,
          'filter': _filter.index,
          'brightness': _adj.brightness,
          'contrast': _adj.contrast,
          'saturation': _adj.saturation,
          'blur': _adj.blur,
          'format': 'jpg',
          'quality': 88,
        });
        if (mounted && seq == _previewSeq) setState(() => _preview = out);
      } catch (e) {
        if (mounted) showError(context, e, 'تطبيق الفلتر');
      }
    });
  }

  Future<void> _applyFilter() async {
    final preview = _preview;
    if (preview == null) return;
    setState(() => _busy = true);
    try {
      // Re-run at export quality/format instead of committing the preview.
      final out = await compute(opApplyFilter, {
        'bytes': _current,
        'filter': _filter.index,
        'brightness': _adj.brightness,
        'contrast': _adj.contrast,
        'saturation': _adj.saturation,
        'blur': _adj.blur,
        'format': _format,
        'quality': _quality.round(),
      });
      await _commit(out, toolId: 'img_filters');
      if (mounted) showSnack(context, 'تم تطبيق التعديلات ✅');
    } catch (e) {
      if (mounted) showError(context, e, 'تطبيق الفلتر');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // -------------------------------------------------------------------------
  // Crop (native UI) + rotate/flip
  // -------------------------------------------------------------------------

  Future<void> _crop() async {
    if (!_hasImage || _busy) return;
    setState(() => _busy = true);
    try {
      final tmp = await getTemporaryDirectory();
      final src = File(
        '${tmp.path}/crop_src_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await src.writeAsBytes(_current!);
      final result = await ImageCropper().cropImage(
        sourcePath: src.path,
        compressFormat: _format == 'png'
            ? ImageCompressFormat.png
            : ImageCompressFormat.jpg,
        compressQuality: _quality.round(),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'قص الصورة',
            toolbarColor: AppColors.bg2,
            toolbarWidgetColor: Colors.white,
            backgroundColor: AppColors.bg,
            activeControlsWidgetColor: const Color(0xFF00B894),
            lockAspectRatio: false,
            aspectRatioPresets: [
              CropAspectRatioPreset.original,
              CropAspectRatioPreset.square,
              CropAspectRatioPreset.ratio4x3,
              CropAspectRatioPreset.ratio16x9,
            ],
          ),
        ],
      );
      if (result == null) return; // user cancelled
      final bytes = await File(result.path).readAsBytes();
      await _commit(bytes, toolId: 'img_crop');
      if (mounted) showSnack(context, 'تم قص الصورة ✅');
    } catch (e) {
      if (mounted) showError(context, e, 'قص الصورة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // -------------------------------------------------------------------------
  // Text & drawing compositing via dart:ui at natural resolution
  // -------------------------------------------------------------------------

  Future<ui.Image> _decodeUi(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  Future<Uint8List> _composite(void Function(Canvas, Size) draw) async {
    final image = await _decodeUi(_current!);
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(image, Offset.zero, Paint());
    draw(canvas, size);
    final picture = recorder.endRecording();
    final out = await picture.toImage(image.width, image.height);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('تعذّر إنشاء الصورة.');
    return data.buffer.asUint8List();
  }

  Future<void> _applyText() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      showSnack(context, 'اكتب النص الأول ✍️', error: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final color = _textColor;
      final sizePct = _textSizePct;
      final pos = _textPos;
      final bytes = await _composite((canvas, size) {
        final fontSize = size.width * sizePct / 100;
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: color,
              shadows: const [
                Shadow(
                  color: Colors.black54,
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
        )..layout(maxWidth: size.width * 0.92);
        final x = (size.width - painter.width) / 2;
        final y = switch (pos) {
          0 => size.height * 0.04,
          1 => (size.height - painter.height) / 2,
          _ => size.height * 0.96 - painter.height,
        };
        painter.paint(canvas, Offset(x, y));
      });
      await _commit(bytes, toolId: 'img_text');
      if (mounted) showSnack(context, 'تمت إضافة النص ✅');
    } catch (e) {
      if (mounted) showError(context, e, 'إضافة النص');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyDrawing() async {
    if (_strokes.isEmpty) {
      showSnack(context, 'ارسم حاجة الأول 🎨', error: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final strokes = List<_Stroke>.of(_strokes);
      final bytes = await _composite((canvas, size) {
        for (final s in strokes) {
          _paintStroke(canvas, s, size);
        }
      });
      await _commit(bytes, toolId: 'img_draw');
      if (mounted) showSnack(context, 'تم حفظ الرسم ✅');
    } catch (e) {
      if (mounted) showError(context, e, 'حفظ الرسم');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _paintStroke(Canvas canvas, _Stroke s, Size size) {
    if (s.points.isEmpty) return;
    final paint = Paint()
      ..color = s.color
      ..strokeWidth = s.widthFrac * size.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    Offset at(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    if (s.points.length == 1) {
      canvas.drawCircle(
        at(s.points.first),
        paint.strokeWidth / 2,
        Paint()..color = s.color,
      );
      return;
    }
    final path = Path()..moveTo(at(s.points.first).dx, at(s.points.first).dy);
    for (final p in s.points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(path, paint);
  }

  // -------------------------------------------------------------------------
  // Collage / batch / color picker
  // -------------------------------------------------------------------------

  Future<void> _pickCollage() async {
    try {
      final files = await pickImages();
      if (files.isEmpty) return;
      final picked = files.take(4).toList();
      final thumbs = <Uint8List>[];
      for (final f in picked) {
        thumbs.add(await f.file.readAsBytes());
      }
      if (!mounted) return;
      setState(() {
        _collageFiles = picked;
        _collageThumbs = thumbs;
      });
      if (files.length > 4) {
        showSnack(context, 'الكولاج بياخد 4 صور بالكتير، خدنا أول 4.');
      }
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار صور الكولاج');
    }
  }

  Future<void> _makeCollage() async {
    if (_collageThumbs.length < 2) {
      showSnack(context, 'اختار صورتين على الأقل للكولاج 🖼️', error: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final out = await compute(opMakeCollage, {
        'images': _collageThumbs,
        'gap': _collageGap.round(),
        'format': _format,
        'quality': _quality.round(),
      });
      await _commit(out, toolId: 'img_collage');
      if (mounted) showSnack(context, 'تم إنشاء الكولاج ✅');
    } catch (e) {
      if (mounted) showError(context, e, 'إنشاء الكولاج');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickBatch() async {
    try {
      final files = await pickImages();
      if (files.isEmpty || !mounted) return;
      setState(() => _batchFiles = files);
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الصور');
    }
  }

  Future<void> _runBatch() async {
    if (_batchFiles.isEmpty) {
      showSnack(context, 'اختار الصور الأول 📸', error: true);
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _batchProgress = (done: 0, total: _batchFiles.length);
    });
    OutputRecord? last;
    var failed = 0;
    try {
      for (var i = 0; i < _batchFiles.length; i++) {
        try {
          final bytes = await _batchFiles[i].file.readAsBytes();
          final out = await compute(opResize, {
            'bytes': bytes,
            'scalePercent': _batchPercent,
            'format': _format,
            'quality': _batchQuality.round(),
          });
          final file = await OutputDirs.newFile('image', 'batch', _format);
          await file.writeAsBytes(out);
          last = await AppState.instance.registerOutput(file, 'image');
        } catch (_) {
          failed++;
        }
        if (mounted) {
          setState(
            () => _batchProgress = (done: i + 1, total: _batchFiles.length),
          );
        }
      }
      AppState.instance.markToolUsed('img_batch');
      if (!mounted) return;
      final ok = _batchFiles.length - failed;
      showSnack(
        context,
        failed == 0
            ? 'تمت معالجة $ok صورة وحفظها في مكتبتي ✅'
            : 'تمت معالجة $ok صورة، وفشلت $failed صورة.',
        error: failed > 0 && ok == 0,
      );
      if (last != null) {
        await showResultSheet(context, last, title: 'تمت معالجة المجموعة 🎉');
      }
    } catch (e) {
      if (mounted) showError(context, e, 'معالجة المجموعة');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _batchProgress = null;
        });
      }
    }
  }

  Future<void> _sampleColor(Offset local, Size box) async {
    if (!_hasImage) return;
    final fx = (local.dx / box.width).clamp(0.0, 1.0);
    final fy = (local.dy / box.height).clamp(0.0, 1.0);
    try {
      final res = await compute(opPixelColor, {
        'bytes': _current,
        'fx': fx,
        'fy': fy,
      });
      if (!mounted) return;
      setState(
        () => _pickedColor = (
          r: res['r']! as int,
          g: res['g']! as int,
          b: res['b']! as int,
          hex: res['hex']! as String,
        ),
      );
      AppState.instance.tap();
      AppState.instance.markToolUsed('img_color_picker');
    } catch (e) {
      if (mounted) showError(context, e, 'قراءة اللون');
    }
  }

  // -------------------------------------------------------------------------
  // Export
  // -------------------------------------------------------------------------

  Future<void> _save() async {
    if (!_hasImage || _busy) return;
    setState(() => _busy = true);
    try {
      // What you see is what you save: commit a pending filter preview first.
      if (_preview != null) await _applyFilter();
      // Re-encode to the chosen format/quality.
      final out = await compute(opApplyFilter, {
        'bytes': _current,
        'filter': ImageFilter.none.index,
        'format': _format,
        'quality': _quality.round(),
      });
      final file = await OutputDirs.newFile('image', 'image', _format);
      await file.writeAsBytes(out);
      final rec = await AppState.instance.registerOutput(file, 'image');
      if (mounted) {
        await showResultSheet(context, rec, title: 'تم حفظ الصورة 🎉');
      }
    } catch (e) {
      if (mounted) showError(context, e, 'حفظ الصورة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final tools = toolsOf(StudioTab.image);
    final step = !_hasImage ? 0 : (_history.isEmpty ? 1 : 2);
    return LuxuryBackground(
      accent: studioGradient(StudioTab.image),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 110),
        children: [
          const SectionTitle(
            title: 'استوديو الصور',
            subtitle: 'فلاتر، قص، كتابة، رسم وكولاج — كله على جهازك',
          ),
          const SizedBox(height: 18),
          StepHeader(step: step),
          const SizedBox(height: 20),
          if (!_hasImage && !_standaloneTool) ...[
            EmptyState(
              icon: Icons.photo_library_rounded,
              title: 'اختار صورة وابدأ التعديل',
              subtitle: 'من المعرض أو صوّر واحدة جديدة بالكاميرا',
              actionLabel: 'اختيار من المعرض',
              colors: studioGradient(StudioTab.image),
              onAction: () => _pick(camera: false),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _pick(camera: true),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('تصوير بالكاميرا'),
            ),
          ] else if (_hasImage) ...[
            _buildPreview(context),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(camera: false),
                    icon: const Icon(Icons.photo_library_rounded),
                    label: const Text('صورة تانية'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(camera: true),
                    icon: const Icon(Icons.photo_camera_rounded),
                    label: const Text('بالكاميرا'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 22),
          const SectionTitle(
            title: 'الأدوات',
            subtitle: 'اضغط مطولًا على أي أداة لشرحها',
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 176,
            ),
            itemBuilder: (context, i) => FadeSlideIn(
              index: i,
              child: ToolTile(
                tool: tools[i],
                selected: _toolId == tools[i].id,
                onTap: () => setState(() => _toolId = tools[i].id),
              ),
            ),
          ),
          const SizedBox(height: 20),
          GlassCard(
            child: PanelSwitcher(
              panelKey: _toolId,
              child: _buildToolPanel(context),
            ),
          ),
          if (_hasImage) ...[
            const SizedBox(height: 20),
            GlassCard(child: _buildExport(context)),
          ],
        ],
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final dims = _dims;
    final aspect = dims == null ? 4 / 3 : dims.width / dims.height;
    final shown = _showOriginal
        ? _original!
        : (_toolId == 'img_filters' && _preview != null
              ? _preview!
              : _current!);
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _sourceName ?? 'الصورة الحالية',
                  style: Theme.of(context).textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'تراجع',
                onPressed: _history.isEmpty || _busy ? null : _undo,
                icon: const Icon(Icons.undo_rounded),
              ),
              TextButton.icon(
                onPressed: _original == null
                    ? null
                    : () => setState(() => _showOriginal = !_showOriginal),
                icon: Icon(
                  _showOriginal
                      ? Icons.visibility_rounded
                      : Icons.compare_rounded,
                  size: 19,
                ),
                label: Text(_showOriginal ? 'المعدّلة' : 'قبل / بعد'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: aspect.clamp(0.35, 2.6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final box = Size(constraints.maxWidth, constraints.maxHeight);
                  final image = Image.memory(
                    shown,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                  );
                  if (_toolId == 'img_draw' && !_showOriginal) {
                    return GestureDetector(
                      onPanStart: (d) => setState(() {
                        _activeStroke = _Stroke(
                          _drawColor,
                          _drawWidth / box.width,
                        )..points.add(_normalized(d.localPosition, box));
                        _strokes.add(_activeStroke!);
                      }),
                      onPanUpdate: (d) => setState(
                        () => _activeStroke?.points.add(
                          _normalized(d.localPosition, box),
                        ),
                      ),
                      onPanEnd: (_) => _activeStroke = null,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          image,
                          CustomPaint(
                            painter: _StrokesPainter(List.of(_strokes)),
                          ),
                        ],
                      ),
                    );
                  }
                  if (_toolId == 'img_color_picker' && !_showOriginal) {
                    return GestureDetector(
                      onTapDown: (d) => _sampleColor(d.localPosition, box),
                      child: image,
                    );
                  }
                  return image;
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (dims != null)
                Chip(
                  avatar: const Icon(Icons.aspect_ratio_rounded, size: 17),
                  label: Text('${dims.width} × ${dims.height}'),
                ),
              Chip(
                avatar: const Icon(Icons.data_usage_rounded, size: 17),
                label: Text(formatBytes(_current!.length)),
              ),
              if (_history.isNotEmpty)
                Chip(
                  avatar: const Icon(Icons.history_rounded, size: 17),
                  label: Text('${_history.length} خطوة للتراجع'),
                ),
              if (_busy)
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

  Offset _normalized(Offset p, Size box) => Offset(
    (p.dx / box.width).clamp(0.0, 1.0),
    (p.dy / box.height).clamp(0.0, 1.0),
  );

  // -------------------------------------------------------------------------
  // Tool panels
  // -------------------------------------------------------------------------

  Widget _buildToolPanel(BuildContext context) {
    final tool = toolById(_toolId);
    final needsImage = !_standaloneTool && !_hasImage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (tool != null) ...[
              GradientIcon(
                icon: tool.icon,
                colors: studioGradient(StudioTab.image),
                size: 44,
                iconSize: 23,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tool?.title ?? '',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    tool?.help ?? '',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (needsImage)
          const Text(
            'اختار صورة الأول من فوق، وبعدين ارجع للأداة دي 👆',
            textAlign: TextAlign.center,
          )
        else
          switch (_toolId) {
            'img_filters' => _filtersPanel(context),
            'img_crop' => _cropPanel(context),
            'img_text' => _textPanel(context),
            'img_draw' => _drawPanel(context),
            'img_frame' => _framePanel(context),
            'img_resize' => _resizePanel(context),
            'img_collage' => _collagePanel(context),
            'img_social_pad' => _socialPanel(context),
            'img_color_picker' => _colorPickerPanel(context),
            'img_batch' => _batchPanel(context),
            'img_palette' => _palettePanel(context),
            'img_rounded' => _roundedPanel(context),
            'img_convert' => _convertPanel(context),
            'img_target_size' => _targetSizePanel(context),
            'img_selective' => _selectivePanel(context),
            'img_censor' => _censorPanel(context),
            'img_effects' => _effectsPanel(context),
            'img_meme' => _memePanel(context),
            'img_grid_split' => _gridSplitPanel(context),
            'img_watermark' => _watermarkPanel(context),
            'img_auto' => _autoPanel(context),
            'img_mirror' => _mirrorPanel(context),
            _ => const SizedBox.shrink(),
          },
      ],
    );
  }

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
        SizedBox(width: 86, child: Text(label)),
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

  Widget _colorRow(Color selected, ValueChanged<Color> onPick) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in _kPalette)
          GestureDetector(
            onTap: () {
              AppState.instance.tap();
              onPick(c);
            },
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c == selected
                      ? const Color(0xFF00D4FF)
                      : AppColors.stroke,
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
      ],
    );
  }

  Widget _filtersPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final f in ImageFilter.values)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: _filter == f,
                    onSelected: (_) {
                      setState(() => _filter = f);
                      _schedulePreview();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'السطوع',
          _adj.brightness,
          -1,
          1,
          '${(_adj.brightness * 100).round()}',
          (v) {
            setState(() => _adj = _adj.copyWith(brightness: v));
            _schedulePreview();
          },
        ),
        _sliderRow(
          'التباين',
          _adj.contrast,
          0,
          2,
          _adj.contrast.toStringAsFixed(2),
          (v) {
            setState(() => _adj = _adj.copyWith(contrast: v));
            _schedulePreview();
          },
        ),
        _sliderRow(
          'التشبع',
          _adj.saturation,
          0,
          2,
          _adj.saturation.toStringAsFixed(2),
          (v) {
            setState(() => _adj = _adj.copyWith(saturation: v));
            _schedulePreview();
          },
        ),
        _sliderRow('التمويه', _adj.blur, 0, 10, '${_adj.blur.round()}', (v) {
          setState(() => _adj = _adj.copyWith(blur: v));
          _schedulePreview();
        }),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: PrimaryButton(
                label: 'تطبيق التعديلات',
                icon: Icons.check_rounded,
                colors: studioGradient(StudioTab.image),
                busy: _busy,
                onPressed: _preview == null ? null : _applyFilter,
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () {
                setState(_resetFilterState);
              },
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('تصفير'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _cropPanel(BuildContext context) {
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 19),
        label: Text(label),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrimaryButton(
          label: 'فتح أداة القص',
          icon: Icons.crop_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _crop,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            action(Icons.rotate_left_rounded, 'تدوير شمال', () {
              _runOp(
                opRotateFlip,
                {'quarterTurns': -1},
                action: 'التدوير',
                toolId: 'img_crop',
              );
            }),
            const SizedBox(width: 10),
            action(Icons.rotate_right_rounded, 'تدوير يمين', () {
              _runOp(
                opRotateFlip,
                {'quarterTurns': 1},
                action: 'التدوير',
                toolId: 'img_crop',
              );
            }),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            action(Icons.flip_rounded, 'قلب أفقي', () {
              _runOp(
                opRotateFlip,
                {'flipH': true},
                action: 'القلب',
                toolId: 'img_crop',
              );
            }),
            const SizedBox(width: 10),
            action(Icons.swap_vert_rounded, 'قلب رأسي', () {
              _runOp(
                opRotateFlip,
                {'flipV': true},
                action: 'القلب',
                toolId: 'img_crop',
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _textPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _textCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'النص اللي هيتكتب على الصورة',
            hintText: 'مثال: أحلى يوم في حياتي ✨',
            prefixIcon: Icon(Icons.title_rounded),
          ),
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'حجم الخط',
          _textSizePct,
          3,
          16,
          '${_textSizePct.round()}%',
          (v) => setState(() => _textSizePct = v),
        ),
        const SizedBox(height: 6),
        const Text('لون النص'),
        const SizedBox(height: 8),
        _colorRow(_textColor, (c) => setState(() => _textColor = c)),
        const SizedBox(height: 14),
        const Text('مكان النص'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (i, label) in [(0, 'فوق'), (1, 'في النص'), (2, 'تحت')])
              ChoiceChip(
                label: Text(label),
                selected: _textPos == i,
                onSelected: (_) => setState(() => _textPos = i),
              ),
          ],
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'إضافة النص على الصورة',
          icon: Icons.text_fields_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _applyText,
        ),
      ],
    );
  }

  Widget _drawPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('ارسم بإصبعك على الصورة فوق 👆'),
        const SizedBox(height: 12),
        _colorRow(_drawColor, (c) => setState(() => _drawColor = c)),
        const SizedBox(height: 8),
        _sliderRow(
          'سماكة القلم',
          _drawWidth,
          2,
          24,
          '${_drawWidth.round()}',
          (v) => setState(() => _drawWidth = v),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: PrimaryButton(
                label: 'حفظ الرسم',
                icon: Icons.brush_rounded,
                colors: studioGradient(StudioTab.image),
                busy: _busy,
                onPressed: _strokes.isEmpty ? null : _applyDrawing,
              ),
            ),
            const SizedBox(width: 10),
            IconButton.outlined(
              tooltip: 'تراجع عن آخر خط',
              onPressed: _strokes.isEmpty
                  ? null
                  : () => setState(() => _strokes.removeLast()),
              icon: const Icon(Icons.undo_rounded),
            ),
            const SizedBox(width: 6),
            IconButton.outlined(
              tooltip: 'مسح الرسم كله',
              onPressed: _strokes.isEmpty
                  ? null
                  : () => setState(() => _strokes.clear()),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ],
    );
  }

  Widget _framePanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sliderRow(
          'سماكة الإطار',
          _frameThickness,
          4,
          120,
          '${_frameThickness.round()}px',
          (v) => setState(() => _frameThickness = v),
        ),
        const SizedBox(height: 8),
        const Text('لون الإطار'),
        const SizedBox(height: 8),
        _colorRow(_frameColor, (c) => setState(() => _frameColor = c)),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'إضافة الإطار',
          icon: Icons.crop_square_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opAddFrame,
            {
              'thickness': _frameThickness.round(),
              'colorArgb': _frameColor.toARGB32(),
            },
            action: 'إضافة الإطار',
            toolId: 'img_frame',
          ),
        ),
      ],
    );
  }

  Widget _resizePanel(BuildContext context) {
    final dims = _dims;
    final result = dims == null
        ? null
        : '${(dims.width * _resizePercent / 100).round()} × '
              '${(dims.height * _resizePercent / 100).round()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final p in [25.0, 50.0, 75.0, 100.0])
              ChoiceChip(
                label: Text('${p.round()}%'),
                selected: _resizePercent == p,
                onSelected: (_) => setState(() => _resizePercent = p),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'النسبة',
          _resizePercent,
          5,
          200,
          '${_resizePercent.round()}%',
          (v) => setState(() => _resizePercent = v),
        ),
        if (result != null)
          Text(
            'الأبعاد بعد التعديل: $result بكسل',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'تطبيق الحجم الجديد',
          icon: Icons.photo_size_select_large_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opResize,
            {'scalePercent': _resizePercent},
            action: 'تغيير الحجم',
            toolId: 'img_resize',
          ),
        ),
      ],
    );
  }

  Widget _collagePanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _pickCollage,
          icon: const Icon(Icons.photo_library_rounded),
          label: Text(
            _collageFiles.isEmpty
                ? 'اختيار 2–4 صور'
                : 'تم اختيار ${_collageFiles.length} صورة — تغيير',
          ),
        ),
        if (_collageThumbs.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 84,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final t in _collageThumbs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        t,
                        width: 84,
                        height: 84,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        _sliderRow(
          'المسافة بين الصور',
          _collageGap,
          0,
          48,
          '${_collageGap.round()}px',
          (v) => setState(() => _collageGap = v),
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          label: 'إنشاء الكولاج',
          icon: Icons.grid_view_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _collageThumbs.length < 2 ? null : _makeCollage,
        ),
        if (!_hasImage)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'الكولاج هيبقى هو صورتك الحالية وتقدر تعدّل عليه وتحفظه.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _socialPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _socialPresets.length; i++)
              ChoiceChip(
                label: Text(_socialPresets[i].$1),
                selected: _socialIndex == i,
                onSelected: (_) => setState(() => _socialIndex = i),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'صورتك هتفضل كاملة بدون قص، والفراغات هتتملى بخلفية ضبابية من نفس الصورة.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'تطبيق مقاس السوشيال',
          icon: Icons.smartphone_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opSocialPad,
            {
              'aspectW': _socialPresets[_socialIndex].$2,
              'aspectH': _socialPresets[_socialIndex].$3,
            },
            action: 'ضبط مقاس السوشيال',
            toolId: 'img_social_pad',
          ),
        ),
      ],
    );
  }

  Widget _colorPickerPanel(BuildContext context) {
    final c = _pickedColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('المس أي نقطة في الصورة فوق عشان تعرف لونها 🎨'),
        if (c != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Color.fromARGB(255, c.r, c.g, c.b),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.stroke),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.hex, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      'RGB(${c.r}, ${c.g}, ${c.b})',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: c.hex));
                  if (context.mounted) {
                    showSnack(context, 'تم نسخ كود اللون ${c.hex} ✅');
                  }
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('نسخ'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _batchPanel(BuildContext context) {
    final progress = _batchProgress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _pickBatch,
          icon: const Icon(Icons.burst_mode_rounded),
          label: Text(
            _batchFiles.isEmpty
                ? 'اختيار مجموعة صور'
                : 'تم اختيار ${_batchFiles.length} صورة — تغيير',
          ),
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'تصغير الحجم إلى',
          _batchPercent,
          10,
          100,
          '${_batchPercent.round()}%',
          (v) => setState(() => _batchPercent = v),
        ),
        _sliderRow(
          'جودة الحفظ',
          _batchQuality,
          40,
          100,
          '${_batchQuality.round()}',
          (v) => setState(() => _batchQuality = v),
        ),
        if (progress != null) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress.total == 0 ? null : progress.done / progress.total,
          ),
          const SizedBox(height: 6),
          Text(
            'تمت معالجة ${progress.done} من ${progress.total} صورة…',
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'معالجة وحفظ الكل',
          icon: Icons.auto_awesome_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _batchFiles.isEmpty ? null : _runBatch,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'كل صورة هتتحفظ في مكتبتي بصيغة ${_format.toUpperCase()} المختارة تحت.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ v2 panels
  Future<void> _extractPalette() async {
    if (!_hasImage || _busy) return;
    setState(() => _busy = true);
    try {
      final result = await compute(opExtractPalette, {
        'bytes': _current,
        'count': 6,
      });
      if (!mounted) return;
      setState(() {
        _palette = [
          for (final c in (result['colors']! as List).cast<Map>())
            (
              r: c['r']! as int,
              g: c['g']! as int,
              b: c['b']! as int,
              hex: c['hex']! as String,
              share: (c['share']! as num).toDouble(),
            ),
        ];
      });
      AppState.instance.markToolUsed('img_palette');
    } catch (e) {
      if (mounted) showError(context, e, 'استخراج الألوان');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _palettePanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrimaryButton(
          label: 'استخراج ألوان الصورة',
          icon: Icons.palette_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _extractPalette,
        ),
        if (_palette.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final c in _palette)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Color.fromARGB(255, c.r, c.g, c.b),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.stroke),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.hex,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          'RGB(${c.r}, ${c.g}, ${c.b}) • '
                          '${(c.share * 100).round()}% من الصورة',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: c.hex));
                      if (context.mounted) {
                        showSnack(context, 'تم نسخ ${c.hex} ✅');
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('نسخ'),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _roundedPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sliderRow(
          'تدوير الزوايا',
          _cornerRadiusPct,
          0,
          50,
          '${_cornerRadiusPct.round()}%',
          (v) => setState(() => _cornerRadiusPct = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('ظل ناعم تحت الصورة'),
          value: _cornerShadow,
          onChanged: (v) => setState(() => _cornerShadow = v),
        ),
        Text(
          'النتيجة PNG بخلفية شفافة عشان الزوايا والظل يبانوا صح.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'تطبيق الزوايا والظل',
          icon: Icons.rounded_corner_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () async {
            await _runOp(
              opRoundedCorners,
              {'radiusPct': _cornerRadiusPct, 'shadow': _cornerShadow},
              action: 'تدوير الزوايا',
              toolId: 'img_rounded',
            );
            if (mounted) setState(() => _format = 'png');
          },
        ),
      ],
    );
  }

  Future<void> _convertAndSave() async {
    if (!_hasImage || _busy) return;
    setState(() => _busy = true);
    try {
      final out = await compute(opConvertFormat, {
        'bytes': _current,
        'targetFormat': _convertFormat,
        'quality': _quality.round(),
      });
      final file = await OutputDirs.newFile(
        'image',
        'image_converted',
        _convertFormat,
      );
      await file.writeAsBytes(out, flush: true);
      final rec = await AppState.instance.registerOutput(file, 'image');
      await AppState.instance.markToolUsed('img_convert');
      if (mounted) {
        await showResultSheet(
          context,
          rec,
          title: 'تم التحويل ومسح البيانات 🎉',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e, 'تحويل الصيغة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _convertPanel(BuildContext context) {
    const formats = <(String, String)>[
      ('jpg', 'JPG — حجم صغير'),
      ('png', 'PNG — جودة كاملة'),
      ('webp', 'WebP — أصغر بجودة عالية'),
      ('bmp', 'BMP — بدون ضغط'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, label) in formats)
              ChoiceChip(
                label: Text(label),
                selected: _convertFormat == value,
                onSelected: (_) => setState(() => _convertFormat = value),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'التحويل بيمسح بيانات EXIF المخفية (الموقع، نوع الكاميرا، '
          'وقت التصوير) — خصوصيتك محفوظة 🔒',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'تحويل ومسح البيانات وحفظ',
          icon: Icons.swap_horiz_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _convertAndSave,
        ),
      ],
    );
  }

  Widget _targetSizePanel(BuildContext context) {
    final currentKb = _current == null ? 0 : (_current!.length / 1024).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final kb in [50, 100, 200, 500, 1024])
              ChoiceChip(
                label: Text(kb >= 1024 ? '1MB' : '${kb}KB'),
                selected: _targetKb == kb,
                onSelected: (_) => setState(() => _targetKb = kb),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'حجم الصورة الحالي تقريبًا: ${currentKb}KB. '
          'هنقلل الجودة الأول، ولو لسه كبيرة هنصغّر الأبعاد شوية.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'ضغط لأقل من ${_targetKb}KB',
          icon: Icons.data_usage_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () async {
            await _runOp(
              opCompressToTarget,
              {'targetKb': _targetKb},
              action: 'الضغط للحجم المطلوب',
              toolId: 'img_target_size',
            );
            if (mounted) setState(() => _format = 'jpg');
          },
        ),
      ],
    );
  }

  Widget _selectivePanel(BuildContext context) {
    const hues = <(String, double, Color)>[
      ('أحمر', 0, Color(0xFFE53935)),
      ('برتقالي', 30, Color(0xFFFB8C00)),
      ('أصفر', 55, Color(0xFFFDD835)),
      ('أخضر', 130, Color(0xFF43A047)),
      ('أزرق', 220, Color(0xFF1E88E5)),
      ('بنفسجي', 275, Color(0xFF8E24AA)),
      ('وردي', 330, Color(0xFFD81B60)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('اللون اللي يفضل ملون:'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, hue, color) in hues)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: color, radius: 9),
                label: Text(label),
                selected: _selectiveHue == hue,
                onSelected: (_) => setState(() => _selectiveHue = hue),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'قوة التحديد',
          _selectiveTolerance,
          15,
          80,
          '${_selectiveTolerance.round()}°',
          (v) => setState(() => _selectiveTolerance = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'تطبيق اللون الواحد',
          icon: Icons.color_lens_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opSelectiveColor,
            {'hue': _selectiveHue, 'tolerance': _selectiveTolerance},
            action: 'اللون الواحد المميز',
            toolId: 'img_selective',
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- v3 panels

  Widget _censorPanel(BuildContext context) {
    String pct(double v) => '${(v * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('موزاييك (بكسلة)'),
              selected: _censorMode == CensorMode.pixelate,
              onSelected: (_) =>
                  setState(() => _censorMode = CensorMode.pixelate),
            ),
            ChoiceChip(
              label: const Text('تمويه قوي'),
              selected: _censorMode == CensorMode.blur,
              onSelected: (_) => setState(() => _censorMode = CensorMode.blur),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'من الشمال',
          _censorX,
          0,
          0.9,
          pct(_censorX),
          (v) => setState(() => _censorX = v),
        ),
        _sliderRow(
          'من فوق',
          _censorY,
          0,
          0.9,
          pct(_censorY),
          (v) => setState(() => _censorY = v),
        ),
        _sliderRow(
          'العرض',
          _censorW,
          0.05,
          1,
          pct(_censorW),
          (v) => setState(() => _censorW = v),
        ),
        _sliderRow(
          'الارتفاع',
          _censorH,
          0.05,
          1,
          pct(_censorH),
          (v) => setState(() => _censorH = v),
        ),
        _sliderRow(
          'قوة الإخفاء',
          _censorStrength,
          4,
          40,
          '${_censorStrength.round()}',
          (v) => setState(() => _censorStrength = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'إخفاء الجزء',
          icon: Icons.blur_on_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opCensorRegion,
            {
              'xFrac': _censorX,
              'yFrac': _censorY,
              'wFrac': _censorW,
              'hFrac': _censorH,
              'mode': _censorMode.index,
              'strength': _censorStrength.round(),
            },
            action: 'إخفاء الجزء الحساس',
            toolId: 'img_censor',
          ),
        ),
      ],
    );
  }

  Widget _effectsPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final effect in ArtEffect.values)
              ChoiceChip(
                label: Text(effect.label),
                selected: _artEffect == effect,
                onSelected: (_) => setState(() => _artEffect = effect),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'قوة التأثير',
          _artStrength,
          0.1,
          1,
          '${(_artStrength * 100).round()}%',
          (v) => setState(() => _artStrength = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'تطبيق التأثير',
          icon: Icons.auto_awesome_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opArtEffect,
            {'effect': _artEffect.index, 'strength': _artStrength},
            action: 'التأثير الفني',
            toolId: 'img_effects',
          ),
        ),
      ],
    );
  }

  Widget _memePanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _memeTopCtrl,
          decoration: const InputDecoration(
            labelText: 'النص اللي فوق',
            hintText: 'مثال: لما الكود يشتغل من أول مرة',
            prefixIcon: Icon(Icons.vertical_align_top_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _memeBottomCtrl,
          decoration: const InputDecoration(
            labelText: 'النص اللي تحت',
            hintText: 'مثال: أنا: مستحيل 😂',
            prefixIcon: Icon(Icons.vertical_align_bottom_rounded),
          ),
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'حجم الخط',
          _memeSizePct,
          4,
          16,
          '${_memeSizePct.round()}%',
          (v) => setState(() => _memeSizePct = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'إنشاء الميم',
          icon: Icons.sentiment_very_satisfied_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _applyMeme,
        ),
      ],
    );
  }

  Future<void> _applyMeme() async {
    final top = _memeTopCtrl.text.trim();
    final bottom = _memeBottomCtrl.text.trim();
    if (top.isEmpty && bottom.isEmpty) {
      showSnack(context, 'اكتب نص فوق أو تحت الأول 😄', error: true);
      return;
    }
    if (_busy || !_hasImage) return;
    setState(() => _busy = true);
    try {
      final sizePct = _memeSizePct;
      final bytes = await _composite((canvas, size) {
        void drawMemeText(String text, bool isTop) {
          if (text.isEmpty) return;
          final fontSize = size.width * sizePct / 100;
          TextPainter painterFor(Color color, double strokeWidth) =>
              TextPainter(
                text: TextSpan(
                  text: text,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    color: strokeWidth > 0 ? null : color,
                    foreground: strokeWidth > 0
                        ? (Paint()
                            ..style = PaintingStyle.stroke
                            ..strokeWidth = strokeWidth
                            ..color = color)
                        : null,
                  ),
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
              )..layout(maxWidth: size.width * 0.94);
          final stroke = painterFor(Colors.black, fontSize * 0.16);
          final fill = painterFor(Colors.white, 0);
          final x = (size.width - fill.width) / 2;
          final y = isTop
              ? size.height * 0.03
              : size.height * 0.97 - fill.height;
          stroke.paint(canvas, Offset(x, y));
          fill.paint(canvas, Offset(x, y));
        }

        drawMemeText(top, true);
        drawMemeText(bottom, false);
      });
      await _commit(bytes, toolId: 'img_meme');
      if (mounted) showSnack(context, 'تم إنشاء الميم 😂✅');
    } catch (e) {
      if (mounted) showError(context, e, 'إنشاء الميم');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _gridSplitPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, cols, rows) in [
              ('3×1 — بانوراما', 3, 1),
              ('3×2 — 6 مربعات', 3, 2),
              ('3×3 — شبكة كاملة', 3, 3),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _gridCols == cols && _gridRows == rows,
                onSelected: (_) => setState(() {
                  _gridCols = cols;
                  _gridRows = rows;
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'المربعات هتتحفظ في مكتبتي بالترتيب. عند النشر في إنستجرام، '
          'انشر من آخر مربع لأول مربع عشان الشبكة تظهر صح.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'تقسيم وحفظ المربعات',
          icon: Icons.grid_view_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _runGridSplit,
        ),
      ],
    );
  }

  Future<void> _runGridSplit() async {
    if (!_hasImage || _busy) return;
    setState(() => _busy = true);
    try {
      final tiles = await compute(opGridSplit, {
        'bytes': _current,
        'cols': _gridCols,
        'rows': _gridRows,
        'format': _format,
        'quality': _quality.round(),
      });
      OutputRecord? last;
      for (var i = 0; i < tiles.length; i++) {
        final file = await OutputDirs.newFile(
          'image',
          'grid_${i + 1}_of_${tiles.length}',
          _format,
        );
        await file.writeAsBytes(tiles[i]);
        last = await AppState.instance.registerOutput(file, 'image');
      }
      await AppState.instance.markToolUsed('img_grid_split');
      if (mounted && last != null) {
        showSnack(context, 'تم تقسيم الصورة إلى ${tiles.length} مربع ✅');
        await showResultSheet(
          context,
          last,
          title: 'تم إنشاء ${tiles.length} مربع 🎉',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e, 'تقسيم الشبكة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _watermarkPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            try {
              final file = await pickImage();
              if (file != null && mounted) {
                setState(() => _logoFile = file);
              }
            } catch (e) {
              if (mounted) showError(this.context, e, 'اختيار اللوجو');
            }
          },
          icon: const Icon(Icons.branding_watermark_rounded),
          label: Text(
            _logoFile == null ? 'اختيار صورة اللوجو' : 'تغيير اللوجو',
          ),
        ),
        if (_logoFile != null) ...[
          const SizedBox(height: 8),
          Text(
            _logoFile!.name,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, corner) in [
              ('تحت يمين', 'bottomRight'),
              ('تحت شمال', 'bottomLeft'),
              ('فوق يمين', 'topRight'),
              ('فوق شمال', 'topLeft'),
              ('في النص', 'center'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _logoCorner == corner,
                onSelected: (_) => setState(() => _logoCorner = corner),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'حجم اللوجو',
          _logoSize,
          5,
          60,
          '${_logoSize.round()}%',
          (v) => setState(() => _logoSize = v),
        ),
        _sliderRow(
          'الشفافية',
          _logoOpacity,
          0.1,
          1,
          '${(_logoOpacity * 100).round()}%',
          (v) => setState(() => _logoOpacity = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'تركيب العلامة المائية',
          icon: Icons.branding_watermark_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _logoFile == null ? null : _applyWatermark,
        ),
      ],
    );
  }

  Future<void> _applyWatermark() async {
    final logo = _logoFile;
    if (logo == null) return;
    final logoBytes = await logo.file.readAsBytes();
    await _runOp(
      opWatermarkImage,
      {
        'logoBytes': logoBytes,
        'corner': _logoCorner,
        'sizePct': _logoSize,
        'opacity': _logoOpacity,
      },
      action: 'العلامة المائية',
      toolId: 'img_watermark',
    );
  }

  Widget _autoPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'هنحلّل إضاءة الصورة ونظبط المستويات والألوان والحدة تلقائيًا — '
          'مثالي للصور الباهتة أو الغامقة.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        _sliderRow(
          'قوة التحسين',
          _autoStrength,
          0.1,
          1,
          '${(_autoStrength * 100).round()}%',
          (v) => setState(() => _autoStrength = v),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: 'تحسين تلقائي',
          icon: Icons.auto_fix_normal_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opAutoEnhance,
            {'strength': _autoStrength},
            action: 'التحسين التلقائي',
            toolId: 'img_auto',
          ),
        ),
      ],
    );
  }

  Widget _mirrorPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, mode) in [
              ('الشمال ينعكس يمين', 'leftToRight'),
              ('اليمين ينعكس شمال', 'rightToLeft'),
              ('فوق ينعكس تحت', 'topToBottom'),
              ('تحت ينعكس فوق', 'bottomToTop'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _mirrorMode == mode,
                onSelected: (_) => setState(() => _mirrorMode = mode),
              ),
          ],
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'تطبيق المرآة',
          icon: Icons.flip_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: () => _runOp(
            opMirrorEffect,
            {'mode': _mirrorMode},
            action: 'تأثير المرآة',
            toolId: 'img_mirror',
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Export row
  // -------------------------------------------------------------------------

  Widget _buildExport(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          title: 'الحفظ والمشاركة',
          subtitle: 'اختر الصيغة والجودة واحفظ صورتك',
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Text('الصيغة:'),
            const SizedBox(width: 10),
            ChoiceChip(
              label: const Text('JPG'),
              selected: _format == 'jpg',
              onSelected: (_) => setState(() => _format = 'jpg'),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('PNG'),
              selected: _format == 'png',
              onSelected: (_) => setState(() => _format = 'png'),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('WebP'),
              selected: _format == 'webp',
              onSelected: (_) => setState(() => _format = 'webp'),
            ),
          ],
        ),
        if (_format == 'jpg' || _format == 'webp')
          _sliderRow(
            'الجودة',
            _quality,
            40,
            100,
            '${_quality.round()}',
            (v) => setState(() => _quality = v),
          ),
        const SizedBox(height: 12),
        PrimaryButton(
          label: 'حفظ الصورة',
          icon: Icons.save_rounded,
          colors: studioGradient(StudioTab.image),
          busy: _busy,
          onPressed: _save,
        ),
      ],
    );
  }
}

class _StrokesPainter extends CustomPainter {
  _StrokesPainter(this.strokes);
  final List<_Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.widthFrac * size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      Offset at(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
      if (s.points.length == 1) {
        canvas.drawCircle(
          at(s.points.first),
          paint.strokeWidth / 2,
          Paint()..color = s.color,
        );
        continue;
      }
      final path = Path()..moveTo(at(s.points.first).dx, at(s.points.first).dy);
      for (final p in s.points.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokesPainter old) => true;
}
