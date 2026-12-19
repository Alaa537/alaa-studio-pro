import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/jobs/job.dart';
import '../../core/jobs/job_manager.dart';
import '../../core/result_screen.dart';
import '../../core/tool_scaffold.dart';
import '../../core/widgets.dart';
import '../pdf/pdf_viewer_screen.dart';
import '../pdf/smart/smart_defs.dart';
import '../pdf/smart/smart_logic.dart';
import '../pdf/tools/pdf_tool_widgets.dart';
import 'scan_draft_store.dart';
import 'scan_image_ops.dart';
import 'scan_models.dart';
import 'scan_page_editor.dart';
import 'scan_pdf_builder.dart';

part 'scanner_body_part.dart';

/// scan_document — document scanner (v5 part 3). Capture page by
/// page (camera) or import images, crop/rotate/enhance each page,
/// reorder by dragging, then export a PDF through JobManager +
/// ResultScreen (which offers «افتح في القارئ»). The draft autosaves
/// on every change and can be resumed later; after exporting, pages
/// stay put so «أضف صفحات» can extend the same document.
///
/// Entry points for the coordinator: [ScannerScreen] (optionally
/// with a draftId from the drafts center) and the ToolDef in
/// kSmartToolDefs (smart/smart_defs.dart).
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, this.draftId});

  /// Resume this draft (drafts center); null = new / offer resume.
  final String? draftId;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  ScanDraft? _draft;
  ScanDraft? _resumable;
  bool _loading = true;
  Timer? _saveTimer;
  final TextEditingController _titleCtrl = TextEditingController();

  ToolDef get _tool => smartToolById('scan_document');

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final store = ScanDraftStore.instance;
    ScanDraft? draft;
    if (widget.draftId != null) {
      draft = await store.load(widget.draftId!);
    }
    if (draft == null) {
      final drafts = await store.listDrafts();
      final withPages = drafts.where((d) => d.pages.isNotEmpty).toList();
      if (withPages.isNotEmpty && widget.draftId == null) {
        _resumable = withPages.first;
      }
      draft = _newDraft();
    }
    if (!mounted) return;
    setState(() {
      _draft = draft;
      _titleCtrl.text = draft!.title;
      _loading = false;
    });
  }

  ScanDraft _newDraft() {
    final now = DateTime.now();
    return ScanDraft(
      id: 'scan_${now.millisecondsSinceEpoch}',
      title: smartScanName(now),
      createdAtMs: now.millisecondsSinceEpoch,
      updatedAtMs: now.millisecondsSinceEpoch,
    );
  }

  void _autosave() {
    final draft = _draft;
    if (draft == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(ScanDraftStore.instance.save(draft));
    });
  }

  void _changed() {
    setState(() {});
    _autosave();
  }

  Future<void> _addFromCamera() async {
    final picked = await pickImage(camera: true);
    if (picked == null || !mounted) return;
    await _addPages([picked.path]);
  }

  Future<void> _addFromGallery() async {
    final picked = await pickImages();
    if (picked.isEmpty || !mounted) return;
    await _addPages([for (final p in picked) p.path]);
  }

  Future<void> _addPages(List<String> paths) async {
    final draft = _draft;
    if (draft == null) return;
    try {
      for (final path in paths) {
        await ScanDraftStore.instance.addPageFromFile(draft, path);
      }
      if (mounted) _changed();
    } catch (e) {
      if (mounted) showError(context, e, 'إضافة الصفحات');
    }
  }

  Future<void> _editPage(int index) async {
    final draft = _draft!;
    final page = draft.pages[index];
    final file = await ScanDraftStore.instance.pageFile(draft.id, page);
    if (!mounted) return;
    final edited = await Navigator.push<ScanPageData>(
      context,
      fadeThroughRoute(
        ScanPageEditor(
          page: page,
          imagePath: file.path,
          pageNumber: index + 1,
        ),
      ),
    );
    if (edited != null && mounted) {
      draft.pages[index] = edited;
      _changed();
    }
  }

  Future<void> _resumeDraft() async {
    final resumable = _resumable;
    if (resumable == null) return;
    setState(() {
      _draft = resumable;
      _titleCtrl.text = resumable.title;
      _resumable = null;
    });
  }

  Future<void> _export() async {
    final draft = _draft;
    if (draft == null) return;
    if (draft.pages.isEmpty) {
      showSnack(context, 'صوّر أو اختر صفحة واحدة على الأقل الأول.',
          error: true);
      return;
    }
    draft.title = _titleCtrl.text.trim().isEmpty
        ? smartScanName(DateTime.now())
        : _titleCtrl.text.trim();
    await ScanDraftStore.instance.save(draft);
    final progress = ValueNotifier<double?>(null);
    final stage = ValueNotifier<String?>(null);
    BuildContext? dialogContext;
    var dialogOpen = true;
    void closeDialog() {
      if (dialogOpen && dialogContext != null && dialogContext!.mounted) {
        Navigator.of(dialogContext!).pop();
      }
      dialogOpen = false;
    }

    final handle = JobManager.instance.submit<File>(
      title: 'إنشاء PDF من المسح',
      toolId: 'scan_document',
      kind: JobKind.pdf,
      outputKind: 'pdf',
      runner: (ctx) => buildScanPdf(
        draft,
        onProgress: (p, s) => ctx.reportProgress(p, stage: s),
        isCancelled: () => ctx.isCancelled,
      ),
    );
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        return PdfProgressDialog(
          title: 'إنشاء PDF من المسح',
          progress: progress,
          stage: stage,
          onCancel: () =>
              unawaited(JobManager.instance.cancel(handle.job.id)),
        );
      },
    );
    void listener() {
      final job = JobManager.instance.jobById(handle.job.id);
      if (job == null) return;
      progress.value = job.progress;
      stage.value = job.stage;
    }

    JobManager.instance.jobs.addListener(listener);
    try {
      final file = await handle.future;
      closeDialog();
      draft.exportedPath = file.path;
      await ScanDraftStore.instance.save(draft);
      await AppState.instance.markToolUsed('scan_document');
      if (!mounted) return;
      await Navigator.of(context).push(
        fadeThroughRoute(
          ResultScreen(
            outputPath: file.path,
            kind: 'pdf',
            title: 'تم إنشاء المستند الممسوح',
          ),
        ),
      );
      // Back from the result: pages are still here, so the user can
      // «أضف صفحات» and export an extended copy.
      if (mounted) _changed();
    } on JobCancelledException {
      closeDialog();
      if (mounted) showSnack(context, 'تم إلغاء العملية');
    } on FormatException catch (e) {
      closeDialog();
      if (mounted) showSnack(context, e.message, error: true);
    } catch (e) {
      closeDialog();
      if (mounted) showError(context, e, 'إنشاء PDF من المسح');
    } finally {
      JobManager.instance.jobs.removeListener(listener);
      progress.dispose();
      stage.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _draft == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final draft = _draft!;
    return ToolScaffold(
      tool: _tool,
      requireFile: false,
      runLabel: 'إنشاء PDF',
      runIcon: Icons.picture_as_pdf_rounded,
      settingsTitle: 'الصفحات والإعدادات',
      settingsBuilder: (context, settings, files) =>
          _body(context, draft),
      onRun: (files, settings) => _export(),
    );
  }

}
