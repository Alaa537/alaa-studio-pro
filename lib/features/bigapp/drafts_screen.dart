import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import '../home/widgets/media_open.dart';
import 'adaptive_layout.dart';
import 'bigapp_widgets.dart';
import 'drafts_models.dart';
import 'drafts_store.dart';

/// «كمّل شغلك» — every resumable draft in one place: PDF annotations,
/// video-editor projects and scanner sessions.
///
/// [onResume] is the coordinator's routing callback (open the reader /
/// editor / scanner with the draft). When omitted, a draft with a known
/// source file opens that file in its normal surface, and a draft without
/// one explains that the original file must be opened first (pre-v5
/// annotation drafts store no path — see drafts_models.dart).
class DraftsScreen extends StatefulWidget {
  const DraftsScreen({super.key, this.onResume, this.embedded = false});

  final Future<void> Function(BuildContext context, DraftEntry draft)?
  onResume;
  final bool embedded;

  @override
  State<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends State<DraftsScreen> {
  List<DraftEntry>? _drafts;
  DraftKind? _filter;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final drafts = await DraftsStore.instance.load();
    if (mounted) setState(() => _drafts = drafts);
  }

  List<DraftEntry> get _visible {
    final all = _drafts ?? const <DraftEntry>[];
    if (_filter == null) return all;
    return all.where((d) => d.kind == _filter).toList();
  }

  IconData _iconFor(DraftKind kind) => switch (kind) {
    DraftKind.pdfAnnotations => Icons.draw_rounded,
    DraftKind.videoEdit => Icons.content_cut_rounded,
    DraftKind.scanner => Icons.document_scanner_rounded,
    DraftKind.toolSettings => Icons.tune_rounded,
    DraftKind.generic => Icons.drafts_rounded,
  };

  List<Color> _colorsFor(DraftKind kind) => switch (kind) {
    DraftKind.pdfAnnotations || DraftKind.scanner => studioGradient(
      StudioTab.pdf,
    ),
    DraftKind.videoEdit => studioGradient(StudioTab.video),
    _ => studioGradient(StudioTab.home),
  };

  Future<void> _resume(DraftEntry draft) async {
    if (widget.onResume != null) {
      await widget.onResume!(context, draft);
      if (mounted) _reload();
      return;
    }
    final source = draft.sourcePath;
    if (source != null && File(source).existsSync()) {
      openMediaFile(
        context,
        path: source,
        name: source.split('/').last,
        kind: kindForPath(source),
      );
    } else {
      showSnack(
        context,
        'المسودة دي من إصدار قديم ومش معروف ملفها الأصلي، افتح الملف من مكتبتك وهتلاقي تعليقاتك مستنياك.',
      );
    }
  }

  Future<void> _delete(DraftEntry draft) async {
    final ok = await showBigAppConfirm(
      context,
      title: 'حذف المسودة؟',
      message: 'هيتم حذف «${draft.title}» نهائيًا، ومش هتقدر ترجع لها.',
    );
    if (!ok) return;
    await DraftsStore.instance.delete(draft);
    if (!mounted) return;
    showSnack(context, 'تم حذف المسودة');
    _reload();
  }

  Widget _thumb(DraftEntry draft) {
    final thumb = draft.thumbnailPath;
    if (thumb != null && File(thumb).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          File(thumb),
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          cacheWidth: 156,
          errorBuilder: (_, _, _) => _iconThumb(draft),
        ),
      );
    }
    return _iconThumb(draft);
  }

  Widget _iconThumb(DraftEntry draft) => GradientIcon(
    icon: _iconFor(draft.kind),
    colors: _colorsFor(draft.kind),
    size: 52,
    iconSize: 26,
  );

  Widget _tile(BuildContext context, DraftEntry draft, int index) {
    final theme = Theme.of(context);
    return BigAppEntrance(
      index: index,
      child: BigAppTile(
        onTap: () => _resume(draft),
        child: Row(
          children: [
            _thumb(draft),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    draft.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    draft.detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${draft.kind.label} • ${formatRelativeDate(draft.updatedAtMs)}'
                    '${draft.sizeBytes > 0 ? ' • ${formatBytes(draft.sizeBytes)}' : ''}',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'حذف المسودة',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(draft),
            ),
            FilledButton.tonal(
              onPressed: () {
                AppState.instance.tap();
                _resume(draft);
              },
              child: const Text('كمّل'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final drafts = _drafts;
    final visible = _visible;
    final body = LuxuryBackground(
      child: SafeArea(
        bottom: false,
        child: MaxWidthContent(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
              children: [
                const BigAppSectionTitle(
                  title: 'كمّل شغلك',
                  subtitle: 'مسوداتك المحفوظة تلقائيًا، جاهزة تكمل من حيث وقفت.',
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('الكل'),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                    for (final kind in [
                      DraftKind.pdfAnnotations,
                      DraftKind.videoEdit,
                      DraftKind.scanner,
                    ])
                      ChoiceChip(
                        label: Text(kind.label),
                        selected: _filter == kind,
                        onSelected: (_) => setState(() => _filter = kind),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (drafts == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (visible.isEmpty)
                  EmptyState(
                    icon: Icons.drafts_rounded,
                    title: drafts.isEmpty
                        ? 'مفيش مسودات لسه'
                        : 'مفيش مسودات من النوع ده',
                    subtitle:
                        'لما تبدأ تعليق على PDF أو تعديل فيديو أو مسح مستند، '
                        'شغلك هيتحفظ هنا تلقائيًا.',
                  )
                else
                  for (final (i, draft) in visible.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _tile(context, draft, i),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('كمّل شغلك')),
      body: body,
    );
  }
}
