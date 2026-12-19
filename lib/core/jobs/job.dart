import 'dart:async';

/// What kind of heavy work a [Job] does. Drives the concurrency pools in
/// JobManager: at most ONE [ffmpeg] job runs at a time (FFmpegKit sessions
/// are heavy and the device has limited cores/memory), while [pdf], [image]
/// and [other] share a pool of at most TWO concurrent jobs.
enum JobKind { ffmpeg, pdf, image, other }

/// Lifecycle of a [Job]:
/// queued → running → finishing → done | failed | cancelled.
/// [finishing] means the runner returned and the manager is registering the
/// output file / posting the completion notification.
enum JobStatus { queued, running, finishing, done, failed, cancelled }

/// Thrown into the future returned by JobManager.run/submit when the user
/// cancels the job. Runners may also throw it themselves after their cancel
/// callback fires; the manager treats it as a cancellation, not a failure.
class JobCancelledException implements Exception {
  const JobCancelledException([this.message = 'تم إلغاء العملية']);
  final String message;
  @override
  String toString() => message;
}

/// The handle a runner receives. It is the ONLY channel between a runner
/// (e.g. a wrapper around VideoService / PdfService / image ops) and the
/// JobManager: report progress, register how to cancel, and declare the
/// output path as soon as it is known (so crash/close reconciliation can
/// register a completed file even if the app dies right after).
abstract class JobContext {
  String get jobId;

  /// True once the user asked to cancel. Long loops should poll this
  /// between chunks and bail out (throw [JobCancelledException] or just
  /// return — the manager still marks the job cancelled).
  bool get isCancelled;

  /// Report progress in 0..1, or null for "indeterminate". [stage] is a
  /// short Arabic label shown in the UI and the notification, e.g.
  /// 'جارٍ ضغط الفيديو…'. Progress never moves backwards.
  void reportProgress(double? progress, {String? stage});

  /// Register the cleanup/cancel action for this job, e.g.
  /// `ctx.registerCancel(() => FFmpegKit.cancel(sessionId))`.
  /// Called at most once, when the user cancels. May be async; the manager
  /// waits for the runner itself to settle before freeing the pool slot.
  void registerCancel(FutureOr<void> Function() onCancel);

  /// Declare the output file path as soon as it is known (before writing
  /// finishes is fine — reconciliation checks existence + non-zero size).
  void setOutputPath(String path);
}

/// One unit of background work tracked by JobManager.
///
/// Instances are mutable and owned by the manager; UI should listen to
/// JobManager.jobs (a ValueNotifier) instead of holding a Job and expecting
/// it to notify by itself.
class Job {
  Job({
    required this.id,
    required this.title,
    required this.toolId,
    required this.kind,
    required this.createdAt,
    this.outputKind,
    this.status = JobStatus.queued,
    this.progress,
    this.stage,
    this.eta,
    this.outputPath,
    this.error,
    this.startedAt,
    this.finishedAt,
  });

  final String id;

  /// Arabic, user-facing title, e.g. 'ضغط فيديو'.
  final String title;

  /// Catalog tool id that started the job, e.g. 'video_compress'.
  final String toolId;

  final JobKind kind;

  /// Library kind for AppState.registerOutput: pdf|video|image|audio|text.
  /// Null means "derive from [kind]" (ffmpeg→video, pdf→pdf, image→image,
  /// other→text). Pass explicitly for audio extraction etc.
  final String? outputKind;

  JobStatus status;

  /// 0..1, or null when indeterminate / not started.
  double? progress;

  /// Short Arabic stage label, e.g. 'جارٍ التصدير…'.
  String? stage;

  /// Estimated time remaining (EMA-smoothed), null until enough samples.
  Duration? eta;

  String? outputPath;

  /// Arabic, user-facing error message when [status] is failed.
  String? error;

  final DateTime createdAt;
  DateTime? startedAt;
  DateTime? finishedAt;

  bool get isActive =>
      status == JobStatus.queued ||
      status == JobStatus.running ||
      status == JobStatus.finishing;

  bool get isTerminal => !isActive;

  String get effectiveOutputKind =>
      outputKind ??
      switch (kind) {
        JobKind.ffmpeg => 'video',
        JobKind.pdf => 'pdf',
        JobKind.image => 'image',
        JobKind.other => 'text',
      };

  /// Persisted snapshot of an ACTIVE job (shared_preferences). Only the
  /// metadata needed for reconciliation after process death is stored;
  /// the runner itself obviously cannot be persisted.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'toolId': toolId,
    'kind': kind.name,
    'outputKind': outputKind,
    'status': status.name,
    'progress': progress,
    'stage': stage,
    'outputPath': outputPath,
    'createdAtMs': createdAt.millisecondsSinceEpoch,
  };

  factory Job.fromJson(Map<String, dynamic> j) => Job(
    id: j['id'] as String,
    title: (j['title'] as String?) ?? 'عملية',
    toolId: (j['toolId'] as String?) ?? '',
    kind: JobKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => JobKind.other,
    ),
    outputKind: j['outputKind'] as String?,
    status: JobStatus.values.firstWhere(
      (s) => s.name == j['status'],
      orElse: () => JobStatus.failed,
    ),
    progress: (j['progress'] as num?)?.toDouble(),
    stage: j['stage'] as String?,
    outputPath: j['outputPath'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (j['createdAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    ),
  );

  @override
  String toString() => 'Job($id, $title, ${status.name}, $progress)';
}
