import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/file_service.dart';
import '../../../core/jobs/job.dart';
import '../../../core/jobs/job_manager.dart';
import '../../../core/jobs/processing_screen.dart';
import '../../../core/result_screen.dart';
import '../../../core/widgets.dart';
import '../video_service.dart';

/// Shared execution path for every video/audio tool (v4 pattern):
/// submit to [JobManager] → [ProcessingScreen] (progress, cancel,
/// «كمّل في الخلفية», retry) → [ResultScreen] on success.
///
/// Processing itself stays the untouched v3 logic: callers build the
/// argument list with `FfmpegArgs` and this runner executes it through
/// [VideoService.run], which creates a fresh timestamped output name
/// (never overwriting an existing file) and deletes the partial output
/// on failure/cancellation. On top of that, cancellation is registered
/// with the job *before* the FFmpeg session exists, so cancelling from
/// the notification/mini-bar in the first moments still stops the
/// session as soon as it starts, and a file produced in the cancel race
/// is deleted instead of being kept.
Future<void> runVideoJob(
  BuildContext context, {
  required String toolId,
  required String title,
  required String kind,
  required String prefix,
  required String ext,
  required List<String> args,
  double? expectedDurationSec,
  int? originalSizeBytes,
  String? resultTitle,
}) async {
  final handle = JobManager.instance.submit<File>(
    title: title,
    toolId: toolId,
    kind: JobKind.ffmpeg,
    outputKind: kind,
    runner: (ctx) async {
      if (ctx.isCancelled) throw const JobCancelledException();
      int? sessionId;
      var cancelWanted = false;
      ctx.registerCancel(() async {
        cancelWanted = true;
        await VideoService.cancel(sessionId);
      });
      final file = await VideoService.run(
        args: args,
        kind: kind,
        prefix: prefix,
        ext: ext,
        expectedDurationSec: expectedDurationSec,
        onProgress: (p) => ctx.reportProgress(p, stage: title),
        onSession: (id) {
          sessionId = id;
          if (cancelWanted || ctx.isCancelled) {
            unawaited(VideoService.cancel(id));
          }
        },
      );
      if (cancelWanted || ctx.isCancelled) {
        // Cancel landed just as FFmpeg finished: do not keep the output.
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          // Best effort; the job is still reported as cancelled.
        }
        throw const JobCancelledException();
      }
      ctx.setOutputPath(file.path);
      return file;
    },
  );

  DateTime? screenPoppedAt;
  String? screenPath;
  final screenFuture = Navigator.of(context)
      .push<String?>(
        fadeThroughRoute(
          ProcessingScreen(jobId: handle.job.id, autoCloseOnDone: true),
        ),
      )
      .then((path) {
        screenPoppedAt = DateTime.now();
        screenPath = path;
      });

  File? output;
  Object? error;
  try {
    output = await handle.future;
  } catch (e) {
    error = e;
  }
  final jobDoneAt = DateTime.now();
  await screenFuture;
  if (!context.mounted) return;

  // A retry from ProcessingScreen produces its own job; its output path
  // comes back as the route result even though the original future threw.
  final resultPath = screenPath ?? output?.path;
  final poppedBeforeDone =
      screenPoppedAt != null && screenPoppedAt!.isBefore(jobDoneAt);

  if ((resultPath != null && error == null) || screenPath != null) {
    await AppState.instance.markToolUsed(toolId);
    if (!context.mounted) return;
    if (poppedBeforeDone && screenPath == null) {
      // User chose «كمّل في الخلفية»: confirm quietly, do not yank them
      // into the result screen.
      showSnack(context, 'خلصت «$title»، النتيجة موجودة في مكتبتي');
      return;
    }
    await Navigator.of(context).push(
      fadeThroughRoute(
        ResultScreen(
          outputPath: resultPath!,
          kind: kind,
          originalSizeBytes: originalSizeBytes,
          title: resultTitle ?? 'تم بنجاح',
        ),
      ),
    );
    return;
  }

  if (poppedBeforeDone) {
    // The terminal state was never shown (background + cancel/failure
    // from the notification), so surface it here in Arabic.
    if (error is JobCancelledException || error is VideoCancelledException) {
      showSnack(context, 'تم إلغاء «$title»');
    } else if (error != null) {
      showSnack(
        context,
        error is VideoException
            ? error.message
            : 'حصلت مشكلة أثناء «$title». جرّب تاني أو اختر ملف تاني.',
        error: true,
      );
      debugPrint('[$toolId] $error');
    }
  }
  // Otherwise ProcessingScreen already showed the cancelled/failed state
  // (with retry) and the user closed it manually.
}

/// Probe cache shared by all tool screens, keyed by path. Probing is
/// only for info lines, validation and progress estimates.
class MediaProbeCache {
  MediaProbeCache._();

  static final _cache = <String, Future<MediaInfo>>{};

  static Future<MediaInfo> probe(String path) {
    return _cache.putIfAbsent(path, () async {
      try {
        return await VideoService.probe(path);
      } catch (_) {
        _cache.remove(path);
        rethrow;
      }
    });
  }
}

/// Probes [path] (null = no file yet) and rebuilds [builder] with the
/// result. [info] is null while loading or when probing failed; tools
/// that need certainty probe again inside their run callback.
class MediaProbe extends StatefulWidget {
  const MediaProbe({super.key, required this.path, required this.builder});

  final String? path;
  final Widget Function(BuildContext context, MediaInfo? info) builder;

  @override
  State<MediaProbe> createState() => _MediaProbeState();
}

class _MediaProbeState extends State<MediaProbe> {
  MediaInfo? _info;
  String? _probedPath;

  @override
  void initState() {
    super.initState();
    _maybeProbe();
  }

  @override
  void didUpdateWidget(MediaProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path) _maybeProbe();
  }

  void _maybeProbe() {
    final path = widget.path;
    if (path == null) {
      _info = null;
      _probedPath = null;
      return;
    }
    if (_probedPath == path) return;
    _probedPath = path;
    _info = null;
    MediaProbeCache.probe(path)
        .then((info) {
          if (mounted && _probedPath == path) {
            setState(() => _info = info);
          }
        })
        .catchError((Object _) {
          // Info line only; the job itself surfaces real errors.
        });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _info);
}
