import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/jobs/job_manager.dart';
import '../../../core/jobs/processing_screen.dart';
import '../../../core/result_screen.dart';
import '../../../core/widgets.dart';
import 'image_common.dart';

export 'image_common.dart';

/// Job execution flow shared by all image tools: ToolScaffold collects
/// settings, the untouched image_ops compute wrapper runs inside a
/// JobManager job (foreground service + notification + cancel), and the
/// outcome is shown with ResultScreen.

/// Arabic, user-facing text for a processing error. image_ops throws
/// FormatException with an Arabic message; anything else gets a generic
/// Arabic line instead of leaking a raw exception.
String imageErrorText(Object e, String action) {
  if (e is FormatException && e.message.isNotEmpty) return e.message;
  final text = e.toString();
  if (text.runes.any((r) => r >= 0x0600 && r <= 0x06FF)) return text;
  return 'حصلت مشكلة أثناء $action. جرّب تاني أو اختر صورة تانية.';
}

/// Writes [bytes] to a fresh, never-overwriting output file in the
/// library Images folder (OutputDirs.newFile suffixes on collision).
Future<File> writeImageOutput(
  Uint8List bytes,
  String prefix,
  String ext,
) async {
  final file = await OutputDirs.newFile('image', prefix, ext);
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

void _throwIfCancelled(JobContext ctx) {
  if (ctx.isCancelled) throw const JobCancelledException();
}

/// Runs one image_ops compute wrapper inside a job and writes the result.
/// Cancellation is honoured before/after the isolate work (compute itself
/// cannot be interrupted); a cancelled run deletes its output file.
Future<String> runOpToFile(
  JobContext ctx, {
  required Uint8List Function(Map<String, Object?>) op,
  required Map<String, Object?> args,
  required String prefix,
  required String ext,
  String stage = 'جارٍ معالجة الصورة…',
}) async {
  _throwIfCancelled(ctx);
  ctx.reportProgress(null, stage: stage);
  final out = await compute(op, args);
  _throwIfCancelled(ctx);
  ctx.reportProgress(0.9, stage: 'جارٍ الحفظ…');
  final file = await writeImageOutput(out, prefix, ext);
  ctx.setOutputPath(file.path);
  if (ctx.isCancelled) {
    try {
      await file.delete();
    } catch (_) {}
    throw const JobCancelledException();
  }
  return file.path;
}

/// Writes a job output and honours cancellation after the write
/// (deleting the file), for runners that produce bytes themselves
/// (compositing, swatch cards, native crop).
Future<String> writeJobOutput(
  JobContext ctx,
  Uint8List bytes,
  String prefix,
  String ext,
) async {
  if (ctx.isCancelled) throw const JobCancelledException();
  ctx.reportProgress(0.9, stage: 'جارٍ الحفظ…');
  final file = await writeImageOutput(bytes, prefix, ext);
  ctx.setOutputPath(file.path);
  if (ctx.isCancelled) {
    try {
      await file.delete();
    } catch (_) {}
    throw const JobCancelledException();
  }
  return file.path;
}

/// Aggregated batch stage label, e.g. «3 من 8».
String batchStageLabel(int done, int total) => '$done من $total';

/// Processes [files] one by one inside a single job with aggregated
/// progress («3 من 8»). Each output is registered in the library as it
/// finishes; cancelling deletes every output this job created.
/// Partial failures are counted, not fatal, unless everything failed.
Future<({String lastPath, int ok, int failed})> runBatchToFiles(
  JobContext ctx, {
  required List<PickedFile> files,
  required Future<Uint8List> Function(PickedFile file) process,
  required String prefix,
  required String Function(PickedFile file) extFor,
  String stageVerb = 'جارٍ معالجة الصور',
}) async {
  final created = <OutputRecord>[];
  var failed = 0;
  try {
    for (var i = 0; i < files.length; i++) {
      _throwIfCancelled(ctx);
      ctx.reportProgress(
        i / files.length,
        stage: '$stageVerb… ${batchStageLabel(i + 1, files.length)}',
      );
      try {
        final out = await process(files[i]);
        _throwIfCancelled(ctx);
        final file = await writeImageOutput(out, prefix, extFor(files[i]));
        created.add(await AppState.instance.registerOutput(file, 'image'));
        ctx.setOutputPath(file.path);
      } on JobCancelledException {
        rethrow;
      } catch (e) {
        failed++;
        debugPrint('[image batch] ${files[i].name}: $e');
      }
      ctx.reportProgress(
        (i + 1) / files.length,
        stage: '$stageVerb… ${batchStageLabel(i + 1, files.length)}',
      );
    }
  } on JobCancelledException {
    // Cancel cleans up: remove everything this job produced.
    for (final rec in created) {
      await AppState.instance.removeOutput(rec, deleteFile: true);
    }
    rethrow;
  }
  if (created.isEmpty) {
    throw const FormatException(
      'مش قادر أعالج أي صورة من المجموعة دي. جرّب صور تانية بصيغة JPG أو PNG.',
    );
  }
  return (lastPath: created.last.path, ok: created.length, failed: failed);
}

/// The standard tool flow: submit [runner] to JobManager, show
/// ProcessingScreen (cancel / continue-in-background / retry), then
/// ResultScreen on success. [onCommit] adopts the result into the studio
/// session; it also fires when the user backgrounded the job and it
/// finishes later. Errors surface as Arabic snacks (the processing
/// screen already shows the failure, so no duplicate snack there).
Future<void> runImageJob(
  BuildContext context, {
  required String toolId,
  required String title,
  required Future<String> Function(JobContext ctx) runner,
  required String resultTitle,
  int? originalSizeBytes,
  ImageSessionCommit? onCommit,
  String? commitInputPath,
  bool markToolUsed = true,
}) async {
  final handle = JobManager.instance.submit<String>(
    title: title,
    toolId: toolId,
    kind: JobKind.image,
    runner: runner,
  );

  String? result;
  Object? error;
  var jobSettled = false;
  final jobFuture = handle.future.then<void>(
    (v) {
      result = v;
      jobSettled = true;
    },
    onError: (Object e) {
      error = e;
      jobSettled = true;
    },
  );

  void onSuccess(String path) {
    if (markToolUsed) AppState.instance.markToolUsed(toolId);
    if (onCommit != null && commitInputPath != null) {
      onCommit(path, commitInputPath);
    }
  }

  if (!context.mounted) {
    // Screen already gone: still adopt the result into the session.
    unawaited(
      jobFuture.then((_) {
        if (result != null) onSuccess(result!);
      }),
    );
    return;
  }
  String? routeResult;
  var routePopped = false;
  final routeFuture = Navigator.of(context)
      .push<String?>(
        fadeThroughRoute(
          ProcessingScreen(jobId: handle.job.id, autoCloseOnDone: true),
        ),
      )
      .then<void>((v) {
        routeResult = v;
        routePopped = true;
      });

  await Future.any([jobFuture, routeFuture]);

  if (routePopped && !jobSettled) {
    // User chose «كمّل في الخلفية»: don't hijack navigation when the job
    // finishes; just adopt the result and let the notification/mini-bar
    // announce it.
    unawaited(
      jobFuture.then((_) {
        final path = result;
        if (path != null) {
          onSuccess(path);
          if (context.mounted) {
            showSnack(context, 'خلصت «$title» والنتيجة في مكتبتي');
          }
        }
      }),
    );
    return;
  }

  // Job settled while its screen is up: wait for auto-close (success),
  // or for the user to close/retry after failure or cancellation. A
  // successful retry pops with the new output path.
  await routeFuture;
  final outPath = result ?? routeResult;
  if (outPath != null) {
    onSuccess(outPath);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      fadeThroughRoute(
        ResultScreen(
          outputPath: outPath,
          kind: 'image',
          originalSizeBytes: originalSizeBytes,
          title: resultTitle,
        ),
      ),
    );
    return;
  }
  if (!context.mounted) return;
  if (error is JobCancelledException) {
    showSnack(context, 'تم إلغاء العملية');
  }
  // Failure was already explained on ProcessingScreen (with retry).
}

/// Convenience for the common single-image op tool.
Future<void> runSingleOpTool(
  BuildContext context, {
  required String toolId,
  required String title,
  required PickedFile input,
  required Uint8List Function(Map<String, Object?>) op,
  required Map<String, Object?> Function(Uint8List bytes) argsFor,
  required String prefix,
  required String ext,
  required String resultTitle,
  ImageSessionCommit? onCommit,
  String stage = 'جارٍ معالجة الصورة…',
}) {
  return runImageJob(
    context,
    toolId: toolId,
    title: title,
    resultTitle: resultTitle,
    originalSizeBytes: input.sizeBytes,
    onCommit: onCommit,
    commitInputPath: input.path,
    runner: (ctx) async {
      final bytes = await imageBytes(input.path);
      return runOpToFile(
        ctx,
        op: op,
        args: argsFor(bytes),
        prefix: prefix,
        ext: ext,
        stage: stage,
      );
    },
  );
}

/// Runs a multi-image tool as one aggregated batch job (progress
/// «3 من 8») and shows the result. [onCommit] only fires for a
/// single-image run.
Future<void> runBatchImageJob(
  BuildContext context, {
  required String toolId,
  required String title,
  required List<PickedFile> files,
  required Future<Uint8List> Function(PickedFile file) process,
  required String prefix,
  required String Function(PickedFile file) extFor,
  required String resultTitle,
  required String stageVerb,
  ImageSessionCommit? onCommit,
}) async {
  final totalSize = files.fold(0, (a, f) => a + f.sizeBytes);
  await runImageJob(
    context,
    toolId: toolId,
    title: title,
    resultTitle: files.length > 1
        ? '$resultTitle (${files.length} صورة)'
        : resultTitle,
    originalSizeBytes: totalSize,
    onCommit: files.length == 1 ? onCommit : null,
    commitInputPath: files.first.path,
    runner: (ctx) async {
      final result = await runBatchToFiles(
        ctx,
        files: files,
        process: process,
        prefix: prefix,
        extFor: extFor,
        stageVerb: stageVerb,
      );
      if (result.failed > 0 && context.mounted) {
        // The job itself succeeded for the rest; tell the user plainly.
        showSnack(
          context,
          'تمت معالجة ${result.ok} صورة، وفشلت ${result.failed} صورة.',
          error: true,
        );
      }
      return result.lastPath;
    },
  );
}
