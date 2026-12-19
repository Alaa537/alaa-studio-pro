import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import 'tools/band_redact_tools.dart';
import 'tools/convert_tools.dart';
import 'tools/convert_tools2.dart';
import 'tools/doc_tools.dart';
import 'tools/doc_tools2.dart';
import 'tools/doc_tools3.dart';
import 'tools/merge_images_tools.dart';
import 'tools/page_ops2_tools.dart';
import 'tools/odd_even_tool.dart';
import 'tools/page_ops3_tools.dart';
import 'tools/page_ops_tools.dart';
import 'tools/redact_tool.dart';
import 'tools/placement_tools.dart';
import 'tools/sign_tool.dart';
import 'tools/stamp_sign_tools.dart';

/// Home templates that open a PDF tool with ready-made settings.
/// The shell/home wiring passes [PdfScreen.preset] + a fresh
/// [PdfScreen.presetNonce]; PdfScreen routes internally.
enum PdfToolPreset {
  /// «للطباعة»: print mode, gray ink-saving, high quality.
  print,

  /// «توقيع PDF»: sign tool, bottom-right, comfortable width.
  sign,
}

extension PdfToolPresetX on PdfToolPreset {
  String get toolId => switch (this) {
    PdfToolPreset.print => 'pdf_print_mode',
    PdfToolPreset.sign => 'pdf_sign',
  };

  Map<String, Object?> get settings => switch (this) {
    PdfToolPreset.print => const {'mode': 'gray', 'width': 1600},
    PdfToolPreset.sign => const {
      'corner': 'bottomRight',
      'width': 180.0,
      'rotation': 0.0,
    },
  };
}

/// PDF studio tab: grid of the 29 PDF tools; tapping one pushes its
/// dedicated ToolScaffold screen (see lib/features/pdf/tools/).
/// Same constructor contract as before, plus optional [preset].
class PdfScreen extends StatefulWidget {
  const PdfScreen({
    super.key,
    this.focusTool,
    this.focusNonce = 0,
    this.incomingFile,
    this.incomingNonce = 0,
    this.preset,
    this.presetNonce = 0,
  });

  final String? focusTool;
  final int focusNonce;
  final String? incomingFile;
  final int incomingNonce;

  /// Optional home template; applied when [presetNonce] changes.
  final PdfToolPreset? preset;
  final int presetNonce;

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  String? _lastOpened;
  PickedFile? _incoming;

  @override
  void initState() {
    super.initState();
    if (widget.incomingFile != null) {
      _loadIncoming(widget.incomingFile!, openTool: widget.focusTool);
    } else if (widget.preset != null) {
      _openPreset(widget.preset!);
    } else if (widget.focusTool != null) {
      _openTool(widget.focusTool!);
    }
  }

  @override
  void didUpdateWidget(PdfScreen old) {
    super.didUpdateWidget(old);
    if (widget.presetNonce != old.presetNonce && widget.preset != null) {
      _openPreset(widget.preset!);
      return;
    }
    if (widget.incomingNonce != old.incomingNonce &&
        widget.incomingFile != null) {
      _loadIncoming(widget.incomingFile!, openTool: widget.focusTool);
      return;
    }
    if (widget.focusNonce != old.focusNonce && widget.focusTool != null) {
      _openTool(widget.focusTool!);
    }
  }

  Future<void> _loadIncoming(String path, {String? openTool}) async {
    final f = File(path);
    if (!await f.exists() || !mounted) return;
    final picked = PickedFile(path, path.split('/').last, await f.length());
    if (!mounted) return;
    setState(() => _incoming = picked);
    if (openTool != null) _openTool(openTool);
  }

  void _openPreset(PdfToolPreset preset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _openTool(preset.toolId, presetSettings: preset.settings);
      }
    });
  }

  void _openTool(
    String toolId, {
    Map<String, Object?> presetSettings = const {},
  }) {
    final page = pdfToolPage(
      toolId,
      initialFiles:
          _incoming == null ||
              toolId == 'pdf_images_to_pdf' ||
              toolId == 'pdf_text_to_pdf'
          ? const []
          : [_incoming!],
      presetSettings: presetSettings,
    );
    if (page == null) return;
    setState(() => _lastOpened = toolId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).push(fadeThroughRoute(page));
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = studioGradient(StudioTab.pdf);
    final tools = toolsOf(StudioTab.pdf);
    return LuxuryBackground(
      accent: colors,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
          children: [
            Row(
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
            ),
            if (_incoming != null) ...[
              const SizedBox(height: 16),
              GlassCard(
                child: Row(
                  children: [
                    GradientIcon(
                      icon: Icons.description_rounded,
                      colors: colors,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _incoming!.name,
                            style: Theme.of(context).textTheme.titleMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${formatBytes(_incoming!.sizeBytes)} • '
                            'هيتفتح جاهز في الأداة اللي تختارها',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إلغاء الملف الجاهز',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _incoming = null),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const SectionTitle(
              title: 'أدوات PDF',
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
              itemBuilder: (context, i) {
                final tool = tools[i];
                return FadeSlideIn(
                  index: i,
                  child: ToolTile(
                    tool: tool,
                    selected: _lastOpened == tool.id,
                    showFavorite: true,
                    onTap: () {
                      AppState.instance.tap();
                      _openTool(tool.id);
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Builds the dedicated screen for a PDF tool id, or null for an
/// unknown id. All 29 catalog PDF tools are covered.
Widget? pdfToolPage(
  String toolId, {
  List<PickedFile> initialFiles = const [],
  Map<String, Object?> presetSettings = const {},
}) {
  return switch (toolId) {
    'pdf_view' => PdfViewTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_merge' => PdfMergeTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_split' => PdfSplitTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_pages' => PdfPagesTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_add_text' => PdfAddTextTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_watermark' => PdfWatermarkTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_stamp_image' => PdfStampImageTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_sign' => PdfSignTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_page_numbers' => PdfPageNumbersTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_blank_page' => PdfBlankPageTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_images_to_pdf' => PdfImagesToPdfTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_text_to_pdf' => PdfTextToPdfTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_extract_text' => PdfExtractTextTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_password' => PdfPasswordTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_to_images' => PdfToImagesTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_compress' => PdfCompressTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_reverse' => PdfReverseTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_duplicate' => PdfDuplicateTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_metadata' => PdfMetadataTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_bates' => PdfBatesTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_resize_pages' => PdfResizePagesTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_header_footer' => PdfHeaderFooterTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_clean' => PdfCleanTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_split_chunks' => PdfSplitChunksTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_odd_even' => PdfOddEvenTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_insert' => PdfInsertTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_compare' => PdfCompareTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_redact' => PdfRedactTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    'pdf_print_mode' => PdfPrintModeTool(
      initialFiles: initialFiles,
      presetSettings: presetSettings,
    ),
    _ => null,
  };
}
