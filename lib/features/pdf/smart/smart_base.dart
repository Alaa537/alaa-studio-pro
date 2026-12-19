import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/native_bridge.dart';
import '../tools/pdf_tool_common.dart';
import 'smart_defs.dart';

/// Base for the smart PDF tool screens: same ToolScaffold +
/// JobManager + ResultScreen pattern as the migrated tools
/// (PdfToolState), except the ToolDef comes from [kSmartToolDefs]
/// instead of the main catalog until the coordinator merges them.
/// After the merge this override is harmless (same definition).
abstract class SmartToolState<T extends PdfToolWidget>
    extends PdfToolState<T> {
  @override
  ToolDef get tool => smartToolById(toolId);
}

/// Renders one PDF page as a preview image (NativeBridge), with a
/// loading placeholder and an Arabic error note. [overlay] is drawn
/// over the page in page-fraction coordinates via a LayoutBuilder,
/// e.g. redaction boxes or crop handles.
class SmartPagePreview extends StatefulWidget {
  const SmartPagePreview({
    super.key,
    required this.path,
    required this.pageIndex,
    this.overlay,
    this.maxHeight = 420,
    this.widthPx = 1000,
  });

  final String path;
  final int pageIndex;

  /// Builds the overlay given the rendered page size in pixels.
  final Widget Function(BuildContext context, Size pageSize)? overlay;
  final double maxHeight;
  final int widthPx;

  @override
  State<SmartPagePreview> createState() => _SmartPagePreviewState();
}

class _SmartPagePreviewState extends State<SmartPagePreview> {
  Uint8List? _bytes;
  double _aspect = 210 / 297;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SmartPagePreview old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.pageIndex != widget.pageIndex) {
      _bytes = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final bytes = await NativeBridge.renderPdfPageBytes(
      pdfPath: widget.path,
      pageIndex: widget.pageIndex,
      widthPx: widget.widthPx,
      format: 'jpeg',
    );
    if (!mounted) return;
    if (bytes == null) {
      setState(() => _failed = true);
      return;
    }
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _aspect = image.width / image.height;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'مش قادر أعرض معاينة الصفحة دي. لو الملف محمي بكلمة مرور، '
          'احفظ نسخة بدون حماية الأول.',
          textAlign: TextAlign.center,
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: AspectRatio(
          aspectRatio: _aspect,
          child: _bytes == null
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(_bytes!, fit: BoxFit.fill),
                        if (widget.overlay != null)
                          widget.overlay!(context, size),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}
