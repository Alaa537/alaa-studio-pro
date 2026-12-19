import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/jobs/job_manager.dart';
import '../../../core/result_screen.dart';
import '../../../core/tool_scaffold.dart';
import '../../../core/widgets.dart';
import '../pdf_service.dart';
import 'pdf_tool_widgets.dart';

/// Shared base for every migrated PDF tool screen (v4 pattern, same
/// shape as the vid_compress reference): ToolScaffold shell +
/// JobManager background job + ResultScreen outcome, wrapping the
/// untouched PdfService logic.
///
/// The base owns: file probing (page count + password prompt for
/// protected files), text controllers (disposed here), preset
/// settings application, the progress/cancel dialog, Arabic error
/// surfacing, and cancel cleanup of incomplete outputs.
abstract class PdfToolWidget extends StatefulWidget {
  const PdfToolWidget({
    super.key,
    this.initialFiles = const [],
    this.presetSettings = const {},
  });

  final List<PickedFile> initialFiles;

  /// Ready-made settings from a home template («للطباعة» / «توقيع
  /// PDF»); applied over defaults and over last-used settings.
  final Map<String, Object?> presetSettings;
}

abstract class PdfToolState<T extends PdfToolWidget> extends State<T> {
  String get toolId;
  String get runLabel;
  IconData get runIcon;
  String get fileStepTitle => 'اختر ملف PDF';
  String? get pickLabel => 'اضغط لاختيار ملف PDF';
  bool get allowMultiple => false;
  int get minFiles => 1;
  bool get requireFile => true;
  List<String>? get extensions => const ['pdf'];
  FileType get fileType => FileType.custom;
  Map<String, Object?> get defaultSettings => const {};

  Widget? basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) => null;

  bool get hasAdvanced => false;

  Widget? advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) => null;

  Future<void> onRun(List<PickedFile> files, ToolSettingsController settings);

  /// Called when the first picked file changes (reset per-file state).
  void onFileChanged(PickedFile? file) {}

  ToolDef get tool => toolById(toolId)!;
  List<Color> get colors => studioGradient(StudioTab.pdf);

  // ------------------------------------------------------------ probing
  String? _probedPath;
  int? pages;
  String? password;
  String? probeError;
  bool _askingPassword = false;

  /// Probes the first file (page count, password). Safe to call from
  /// a settings builder; work happens once per path.
  void probe(List<PickedFile> files) {
    final path = files.isEmpty ? null : files.first.path;
    if (path == _probedPath) return;
    _probedPath = path;
    pages = null;
    password = null;
    probeError = null;
    onFileChanged(files.isEmpty ? null : files.first);
    if (path != null) unawaited(_probePath(path));
  }

  Future<void> _probePath(String path) async {
    try {
      final info = await PdfService.instance.info(path, password: password);
      if (!mounted || _probedPath != path) return;
      setState(() {
        pages = info.pages;
        probeError = null;
      });
    } on PdfPasswordException {
      if (!mounted || _probedPath != path || _askingPassword) return;
      _askingPassword = true;
      final pw = await askPassword();
      _askingPassword = false;
      if (!mounted || _probedPath != path) return;
      if (pw == null || pw.isEmpty) {
        setState(
          () => probeError = 'الملف محمي بكلمة مرور. اختر الملف تاني وأدخل كلمة المرور عشان تكمل.',
        );
        return;
      }
      password = pw;
      await _probePath(path);
    } catch (_) {
      if (!mounted || _probedPath != path) return;
      setState(
        () => probeError =
            'مش قادر أقرأ الملف ده. ممكن يكون تالف أو مش PDF حقيقي.',
      );
    }
  }

  Future<String?> askPassword() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ملف محمي بكلمة مرور'),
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
    ).whenComplete(ctrl.dispose);
  }

  // --------------------------------------------------------- controllers
  final Map<String, TextEditingController> _controllers = {};

  TextEditingController ctrl(String key, [String initial = '']) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: initial));

  int pageNumberOf(String key) => int.tryParse(ctrl(key).text.trim()) ?? 1;

  // -------------------------------------------------------------- preset
  ToolSettingsController? _settingsRef;
  bool _presetApplied = false;

  void _captureSettings(ToolSettingsController settings) {
    _settingsRef = settings;
    if (_presetApplied || widget.presetSettings.isEmpty) return;
    _presetApplied = true;
    // ToolScaffold loads last-used settings asynchronously; apply the
    // template after that load settles so the preset really wins.
    Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      for (final e in widget.presetSettings.entries) {
        _settingsRef?.set(e.key, e.value);
      }
    });
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: tool,
      fileType: fileType,
      extensions: extensions,
      allowMultiple: allowMultiple,
      minFiles: minFiles,
      requireFile: requireFile,
      initialFiles: widget.initialFiles,
      fileStepTitle: fileStepTitle,
      pickLabel: pickLabel,
      runLabel: runLabel,
      runIcon: runIcon,
      defaultSettings: {...defaultSettings, ...widget.presetSettings},
      settingsBuilder: (context, settings, files) {
        _captureSettings(settings);
        probe(files);
        final basic = basicSettings(context, settings, files);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (probeError != null) ...[
              Text(
                probeError!,
                style: TextStyle(color: AppColors.gold, fontSize: 13),
              ),
              const SizedBox(height: 12),
            ],
            ?basic,
          ],
        );
      },
      advancedBuilder: hasAdvanced
          ? (context, settings, files) {
              _captureSettings(settings);
              probe(files);
              return advancedSettings(context, settings, files) ??
                  const SizedBox.shrink();
            }
          : null,
      onRun: onRun,
    );
  }

  // ------------------------------------------------------------ job runner
  /// Runs [runner] as a JobManager job with a progress/cancel dialog
  /// (same shape as vid_compress). On success navigates to
  /// ResultScreen when [resultOf] returns a file; multi-output tools
  /// register their extra files inside the runner and return the
  /// last one. Returns the runner result, or null on cancel/error
  /// (already surfaced in Arabic). Incomplete outputs created before
  /// a cancel must be deleted by the runner via [deleteQuietly] /
  /// ctx.isCancelled checks; a single returned file produced after
  /// cancel is deleted here.
  Future<R?> runJob<R>({
    required String title,
    required Future<R> Function(JobContext ctx) runner,
    String outputKind = 'pdf',
    File? Function(R result)? resultOf,
    String? resultTitle,
    int? originalSizeBytes,
    bool showResult = true,
  }) async {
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

    final handle = JobManager.instance.submit<R>(
      title: title,
      toolId: toolId,
      kind: JobKind.pdf,
      outputKind: outputKind,
      outputPathOf: (r) => resultOf?.call(r)?.path,
      runner: (ctx) async {
        final result = await runner(ctx);
        if (ctx.isCancelled) {
          final f = resultOf?.call(result);
          if (f != null) await deleteQuietly(f);
          throw const JobCancelledException();
        }
        return result;
      },
    );

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        return PdfProgressDialog(
          title: title,
          progress: progress,
          stage: stage,
          onCancel: () {
            AppState.instance.tap();
            unawaited(JobManager.instance.cancel(handle.job.id));
          },
        );
      },
    );

    // Mirror job progress into the dialog.
    void listener() {
      final job = JobManager.instance.jobById(handle.job.id);
      if (job == null) return;
      progress.value = job.progress;
      stage.value = job.stage;
    }

    JobManager.instance.jobs.addListener(listener);
    try {
      final result = await handle.future;
      closeDialog();
      await AppState.instance.markToolUsed(toolId);
      if (!mounted) return result;
      final file = resultOf?.call(result);
      if (showResult && file != null) {
        await Navigator.of(context).push(
          fadeThroughRoute(
            ResultScreen(
              outputPath: file.path,
              kind: outputKind,
              originalSizeBytes: originalSizeBytes,
              title: resultTitle ?? 'تم بنجاح',
            ),
          ),
        );
      }
      return result;
    } on JobCancelledException {
      closeDialog();
      if (mounted) showSnack(context, 'تم إلغاء العملية');
      return null;
    } on PdfPasswordException {
      closeDialog();
      if (mounted) {
        showSnack(
          context,
          'الملف محمي بكلمة مرور أو كلمة المرور غلط. جرّب تاني.',
          error: true,
        );
      }
      return null;
    } on FormatException catch (e) {
      closeDialog();
      if (mounted) showSnack(context, e.message, error: true);
      return null;
    } catch (e) {
      closeDialog();
      if (mounted) showError(context, e, title);
      return null;
    } finally {
      JobManager.instance.jobs.removeListener(listener);
      progress.dispose();
      stage.dispose();
    }
  }

  /// Convenience for the common single-PDF-output tool.
  Future<File?> runPdfJob({
    required String title,
    required Future<File> Function(JobContext ctx) runner,
    String? resultTitle,
    int? originalSizeBytes,
  }) => runJob<File>(
    title: title,
    runner: runner,
    resultOf: (f) => f,
    resultTitle: resultTitle,
    originalSizeBytes: originalSizeBytes,
  );

  static Future<void> deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  void snack(String message, {bool error = false}) {
    if (mounted) showSnack(context, message, error: error);
  }
}
