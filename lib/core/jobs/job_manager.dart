import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import '../native_bridge.dart';
import 'job.dart';

/// A submitted job plus the future of its runner's result.
///
/// [future] completes with the runner's value, with the runner's error, or
/// with [JobCancelledException] if the user cancels. The [job] is available
/// immediately so callers can open ProcessingScreen(job.id) right away.
class JobHandle<T> {
  const JobHandle(this.job, this.future);
  final Job job;
  final Future<T> future;
}

/// Native side-effects the manager needs (foreground-service notifications).
/// Abstracted so unit tests run with a fake and never touch platform
/// channels. The default implementation goes through [NativeBridge], whose
/// methods already swallow platform errors.
abstract class JobNativeGateway {
  Future<void> jobStart(Job job);

  /// [status] optionally updates the durable record status without
  /// finishing the notification (used for cancel-while-settling).
  Future<void> jobUpdate(Job job, {String? status});

  /// [status] is the durable-record status Kotlin writes:
  /// 'completed' | 'failed' | 'cancelled' (derived from [success]
  /// when omitted).
  Future<void> jobFinish(
    Job job, {
    required bool success,
    String? message,
    String? status,
  });
}

class _BridgeGateway implements JobNativeGateway {
  const _BridgeGateway();
  @override
  Future<void> jobStart(Job job) => NativeBridge.jobStart(
    jobId: job.id,
    title: job.title,
    stage: job.stage,
    toolId: job.toolId,
    kind: job.kind.name,
    outputKind: job.outputKind,
    outputPath: job.outputPath,
    startedAtMs: (job.startedAt ?? job.createdAt).millisecondsSinceEpoch,
  );
  @override
  Future<void> jobUpdate(Job job, {String? status}) => NativeBridge.jobUpdate(
    jobId: job.id,
    progress: job.progress,
    stage: job.stage,
    outputPath: job.outputPath,
    status: status,
  );
  @override
  Future<void> jobFinish(
    Job job, {
    required bool success,
    String? message,
    String? status,
  }) => NativeBridge.jobFinish(
    jobId: job.id,
    title: job.title,
    success: success,
    message: message,
    status: status,
    outputPath: job.outputPath,
  );
}

/// Registers a completed output file in the library. Injectable for tests;
/// defaults to AppState.registerOutput. (app_state.dart does not import
/// this file, so there is no import cycle.)
typedef JobOutputRegistrar = Future<void> Function(File file, String kind);

/// Loads the Kotlin-written per-job JSON records (see JobRecordStore in
/// JobForegroundService.kt for the contract) and deletes the ones whose
/// ids are passed to the cleaner after reconciliation. Injectable for
/// tests; the default reads `<filesDir>/job_records/*.json` through
/// [NativeBridge.jobRecordsDir].
typedef JobRecordLoader = Future<List<Map<String, dynamic>>> Function();
typedef JobRecordCleaner = Future<void> Function(List<String> jobIds);

/// Central queue for all heavy processing in Alaa Studio Pro.
///
/// ## Interface choice (documented as required)
/// The manager is a [ChangeNotifier] AND exposes [jobs] as a
/// `ValueNotifier<List<Job>>`. UI should prefer
/// `ValueListenableBuilder<List<Job>>(valueListenable: JobManager.instance.jobs, …)`
/// because it rebuilds only the listening subtree; the ChangeNotifier side
/// exists for code that already treats managers as listenables. Every
/// mutation updates [jobs] with a fresh unmodifiable list (newest first)
/// and calls notifyListeners(). Progress-only updates are throttled to
/// ~10/second; status changes notify immediately.
///
/// ## Concurrency
/// - [JobKind.ffmpeg]: at most 1 running (FFmpegKit is heavy).
/// - [JobKind.pdf] / [JobKind.image] / [JobKind.other]: shared pool, at
///   most 2 running.
/// Queued jobs start FIFO within their pool as slots free up.
///
/// ## Background execution & engine retention (honest limits)
/// We deliberately do NOT cache/retain the FlutterEngine beyond the
/// activity. Doing that safely requires an Application class owning a
/// FlutterEngineCache and MainActivity attaching to it; without that,
/// `shouldDestroyEngineWithHost() == false` leaks a second Dart isolate on
/// relaunch (two JobManager singletons, shared_preferences races, broken
/// shared-file intents). Instead:
/// - A native foreground service (JobForegroundService, dataSync type,
///   stopWithTask=false) + partial WakeLock keep the process alive while
///   the app is backgrounded, with an Arabic progress notification and a
///   cancel action. This covers the normal "كمّل في الخلفية" flow.
/// - If the user swipes the task away or the system kills the process, the
///   Dart isolate dies and the job is interrupted. Active-job metadata is
///   persisted in shared_preferences; [init] reconciles on next launch:
///   a non-empty output file is registered in the library and shown as
///   done, anything else is shown as failed with an Arabic explanation.
///   Native FFmpeg threads may actually finish the file after the isolate
///   dies — reconciliation is what rescues that case.
///
/// ## Wiring (done elsewhere, later)
/// Call `await JobManager.instance.init()` once at startup (after
/// AppState.load()). Set [onOpenJobRequested] to navigate to
/// ProcessingScreen when the user taps a job notification.
class JobManager extends ChangeNotifier {
  JobManager._({
    JobNativeGateway? gateway,
    JobOutputRegistrar? registrar,
    Future<SharedPreferences> Function()? prefsLoader,
    bool Function(String path)? outputExists,
    JobRecordLoader? recordLoader,
    JobRecordCleaner? recordCleaner,
  }) : _gateway = gateway ?? const _BridgeGateway(),
       _registrar = registrar ?? _defaultRegistrar,
       _prefsLoader = prefsLoader ?? SharedPreferences.getInstance,
       _outputExists = outputExists ?? _defaultOutputExists,
       _recordLoader = recordLoader ?? _defaultRecordLoader,
       _recordCleaner = recordCleaner ?? _defaultRecordCleaner;

  static final JobManager instance = JobManager._();

  /// Test constructor: inject fakes so no platform channel / real
  /// shared_preferences plugin is needed. Pass a prefsLoader returning a
  /// SharedPreferences backed by setMockInitialValues, or one that throws
  /// to simulate "persistence unavailable".
  @visibleForTesting
  factory JobManager.forTesting({
    JobNativeGateway? gateway,
    JobOutputRegistrar? registrar,
    Future<SharedPreferences> Function()? prefsLoader,
    bool Function(String path)? outputExists,
    JobRecordLoader? recordLoader,
    JobRecordCleaner? recordCleaner,
  }) => JobManager._(
    gateway: gateway ?? _NoopGateway(),
    registrar: registrar ?? ((_, _) async {}),
    prefsLoader: prefsLoader,
    outputExists: outputExists,
    // Tests never touch the platform channel unless they opt in.
    recordLoader: recordLoader ?? (() async => const []),
    recordCleaner: recordCleaner ?? ((_) async {}),
  );

  static Future<List<Map<String, dynamic>>> _defaultRecordLoader() async {
    try {
      final dirPath = await NativeBridge.jobRecordsDir();
      if (dirPath == null) return const [];
      final dir = Directory(dirPath);
      if (!await dir.exists()) return const [];
      final records = <Map<String, dynamic>>[];
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        try {
          final decoded = jsonDecode(await entity.readAsString());
          if (decoded is Map<String, dynamic>) records.add(decoded);
        } catch (_) {
          // Corrupt/partial record: delete it so it cannot wedge every
          // future launch, and move on.
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
      return records;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _defaultRecordCleaner(List<String> jobIds) async {
    try {
      final dirPath = await NativeBridge.jobRecordsDir();
      if (dirPath == null) return;
      for (final id in jobIds) {
        final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        try {
          await File('$dirPath/$safe.json').delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  static Future<void> _defaultRegistrar(File file, String kind) async {
    await AppState.instance.registerOutput(file, kind);
  }

  static bool _defaultOutputExists(String path) {
    try {
      final f = File(path);
      return f.existsSync() && f.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  static const String _prefsKey = 'jobs.active.v1';
  static const int maxConcurrentFfmpeg = 1;
  static const int maxConcurrentLight = 2;

  final JobNativeGateway _gateway;
  final JobOutputRegistrar _registrar;
  final Future<SharedPreferences> Function() _prefsLoader;
  final bool Function(String path) _outputExists;
  final JobRecordLoader _recordLoader;
  final JobRecordCleaner _recordCleaner;

  /// All known jobs, newest first. See class doc for why ValueNotifier.
  final ValueNotifier<List<Job>> jobs = ValueNotifier(const []);

  /// Set by the shell: navigate to ProcessingScreen(jobId) when the user
  /// taps a job notification. Also mirrored into [openJobRequests] for
  /// listeners that prefer a notifier.
  void Function(String jobId)? onOpenJobRequested;
  final ValueNotifier<String?> openJobRequests = ValueNotifier(null);

  final List<_Entry> _entries = []; // submission order (oldest first)
  int _seq = 0;
  bool _initialized = false;
  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  Job? jobById(String id) {
    for (final e in _entries) {
      if (e.job.id == id) return e.job;
    }
    return null;
  }

  List<Job> get activeJobs =>
      _entries.map((e) => e.job).where((j) => j.isActive).toList();

  bool get hasActiveJobs => _entries.any((e) => e.job.isActive);

  /// Load persisted active jobs and reconcile them (see class doc), and
  /// install the native cancel/open callbacks. Safe to call once; further
  /// calls are no-ops. Never throws — persistence/native failures degrade
  /// to "no reconciliation".
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _installNativeHandlers();
    List<Job> persisted = const [];
    try {
      final prefs = await _prefsLoader();
      final raw = prefs.getStringList(_prefsKey) ?? const [];
      persisted = [for (final r in raw) _tryDecodeJob(r)]
          .whereType<Job>()
          .toList();
    } catch (_) {
      persisted = const [];
    }
    // Kotlin-written durable records (part 5). They survive even when
    // shared_preferences was never flushed before the process died, and
    // a cancel tapped in the notification is recorded natively. Records
    // win over the prefs snapshot for the same job id.
    var records = const <Map<String, dynamic>>[];
    try {
      records = await _recordLoader();
    } catch (_) {
      records = const [];
    }
    final byId = <String, Job>{
      for (final job in persisted)
        if (job.isActive) job.id: job,
    };
    final recordStatus = <String, String>{};
    for (final record in records) {
      final job = _jobFromRecord(record);
      if (job == null) continue;
      recordStatus[job.id] = (record['status'] as String?) ?? 'running';
      final existing = byId[job.id];
      if (existing == null) {
        byId[job.id] = job;
      } else {
        // Fresher output path / title from the native record.
        existing.outputPath = job.outputPath ?? existing.outputPath;
      }
    }
    for (final job in byId.values) {
      await _reconcileOne(job, recordStatus[job.id]);
      _entries.add(_Entry(job, null));
    }
    _publish();
    await _persist();
    // Records are single-use: once reconciled (and any completed output
    // registered) delete them so the next launch does not re-register.
    if (recordStatus.isNotEmpty) {
      try {
        await _recordCleaner(recordStatus.keys.toList());
      } catch (_) {}
    }
  }

  static Job? _tryDecodeJob(String raw) {
    try {
      return Job.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Build a [Job] from a Kotlin record (contract documented on
  /// JobRecordStore). Returns null for malformed records.
  static Job? _jobFromRecord(Map<String, dynamic> r) {
    final id = r['id'] as String?;
    if (id == null || id.isEmpty) return null;
    final startedMs = (r['startedAtMs'] as num?)?.toInt();
    return Job(
      id: id,
      title: (r['title'] as String?) ?? 'عملية',
      toolId: (r['toolId'] as String?) ?? '',
      kind: JobKind.values.firstWhere(
        (k) => k.name == r['kind'],
        orElse: () => JobKind.other,
      ),
      outputKind: r['outputKind'] as String?,
      status: JobStatus.running,
      outputPath: r['outputPath'] as String?,
      createdAt: startedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(startedMs)
          : DateTime.now(),
      startedAt: startedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(startedMs)
          : null,
    );
  }

  /// Resolve one job found persisted/recorded at startup.
  ///
  /// - record 'cancelled'  -> cancelled; a partial output file is NEVER
  ///   registered in the library.
  /// - record 'failed'     -> failed with the recorded message.
  /// - 'completed', 'running', or prefs-only: the output file decides.
  ///   Existing + non-empty -> done and registered in the library (this
  ///   rescues jobs whose native work finished after the isolate died).
  ///   Missing or zero-size -> failed with an Arabic explanation. Note
  ///   the honest limit: a non-empty but truncated file (killed exactly
  ///   mid-write, e.g. disk full) cannot be distinguished here.
  Future<void> _reconcileOne(Job job, String? recordStatus) async {
    job.finishedAt = DateTime.now();
    job.eta = null;
    if (recordStatus == 'cancelled') {
      job.status = JobStatus.cancelled;
      job.stage = null;
      return;
    }
    if (recordStatus == 'failed') {
      job.status = JobStatus.failed;
      job.stage = null;
      job.error = 'توقفت العملية قبل اكتمالها. جرّب تشغيلها مرة أخرى.';
      return;
    }
    final out = job.outputPath;
    if (out != null && _outputExists(out)) {
      job.status = JobStatus.done;
      job.progress = 1;
      job.eta = Duration.zero;
      job.stage = null;
      try {
        await _registrar(File(out), job.effectiveOutputKind);
      } catch (_) {
        // Library registration is best-effort; the file still exists.
      }
    } else {
      job.status = JobStatus.failed;
      job.stage = null;
      job.error = 'توقفت العملية لأن التطبيق أُغلق قبل اكتمالها. جرّب تشغيلها مرة أخرى.';
    }
  }

  void _installNativeHandlers() {
    try {
      NativeBridge.onCancelRequested = (jobId) {
        // Fire-and-forget: cancel() itself never throws.
        unawaited(cancel(jobId));
      };
      NativeBridge.onOpenJob = (jobId) {
        openJobRequests.value = jobId;
        onOpenJobRequested?.call(jobId);
      };
      NativeBridge.ensureJobHandlersInstalled();
    } catch (_) {
      // No platform channel (tests/desktop): notifications simply absent.
    }
  }

  /// Submit a job and return its handle immediately.
  ///
  /// [runner] does the actual work (wrap existing services from outside —
  /// e.g. call VideoService inside the runner and forward its progress to
  /// ctx.reportProgress, and register its cancel via ctx.registerCancel).
  /// If the runner returns a [String] or [File] and no output path was set
  /// via ctx.setOutputPath, that value is taken as the output path.
  /// [outputPathOf] overrides that extraction for other result types.
  JobHandle<T> submit<T>({
    required String title,
    required String toolId,
    required JobKind kind,
    required Future<T> Function(JobContext ctx) runner,
    String? outputKind,
    String? Function(T result)? outputPathOf,
  }) {
    final job = Job(
      id: 'job_${DateTime.now().millisecondsSinceEpoch}_${_seq++}',
      title: title,
      toolId: toolId,
      kind: kind,
      outputKind: outputKind,
      createdAt: DateTime.now(),
    );
    final entry = _Entry(job, (ctx) async {
      final result = await runner(ctx);
      if (job.outputPath == null) {
        final extracted =
            outputPathOf?.call(result) ??
            (result is String
                ? result
                : result is File
                ? result.path
                : null);
        if (extracted != null && extracted.isNotEmpty) {
          job.outputPath = extracted;
        }
      }
      return result;
    });
    _entries.add(entry);
    _publish();
    unawaited(_persist());
    _pump();
    return JobHandle<T>(job, entry.completer.future.then((v) => v as T));
  }

  /// Convenience: submit and await the result directly.
  Future<T> run<T>({
    required String title,
    required String toolId,
    required JobKind kind,
    required Future<T> Function(JobContext ctx) runner,
    String? outputKind,
    String? Function(T result)? outputPathOf,
  }) => submit<T>(
    title: title,
    toolId: toolId,
    kind: kind,
    runner: runner,
    outputKind: outputKind,
    outputPathOf: outputPathOf,
  ).future;

  /// Cancel a queued or running job.
  ///
  /// Queued: removed from the queue, future completes with
  /// [JobCancelledException] immediately.
  /// Running: the runner's registered cancel callback is invoked and
  /// ctx.isCancelled becomes true. The job is shown as cancelled right
  /// away, but its concurrency slot is only freed once the runner actually
  /// settles (so we never run two FFmpeg jobs at once), and the handle's
  /// future completes with [JobCancelledException] at that point. Runners
  /// must therefore respond to cancellation (FFmpegKit.cancel does).
  Future<void> cancel(String id) async {
    _Entry? entry;
    for (final e in _entries) {
      if (e.job.id == id) entry = e;
    }
    if (entry == null || entry.job.isTerminal) return;
    final job = entry.job;
    entry.cancelRequested = true;
    if (job.status == JobStatus.queued) {
      job.status = JobStatus.cancelled;
      job.finishedAt = DateTime.now();
      if (!entry.completer.isCompleted) {
        entry.completer.completeError(const JobCancelledException());
      }
      _publish();
      await _persist();
      _pump();
      return;
    }
    // Running/finishing: flip the visible status now, clean up via callback.
    job.status = JobStatus.cancelled;
    job.stage = 'جارٍ الإلغاء…';
    job.eta = null;
    _publish();
    await _persist();
    // Record "cancelled" natively NOW: if the process dies while the
    // runner is still settling, reconcile must not register the partial
    // output file as a completed job.
    unawaited(_safeGateway(() => _gateway.jobUpdate(job, status: 'cancelled')));
    final cb = entry.cancelCallback;
    if (cb != null && !entry.cancelCallbackFired) {
      entry.cancelCallbackFired = true;
      try {
        await cb();
      } catch (_) {
        // Cleanup failure must not break cancellation.
      }
    }
  }

  /// Re-run a failed/cancelled job with its saved runner. Creates a NEW
  /// job (new id, same title/tool/kind) and returns its handle, or null if
  /// the job is unknown, still active, done, or was reconciled after a
  /// restart (runner no longer exists in memory).
  JobHandle<Object?>? retry(String id) {
    _Entry? entry;
    for (final e in _entries) {
      if (e.job.id == id) entry = e;
    }
    if (entry == null || entry.runner == null) return null;
    if (entry.job.status != JobStatus.failed &&
        entry.job.status != JobStatus.cancelled) {
      return null;
    }
    final old = entry.job;
    final job = Job(
      id: 'job_${DateTime.now().millisecondsSinceEpoch}_${_seq++}',
      title: old.title,
      toolId: old.toolId,
      kind: old.kind,
      outputKind: old.outputKind,
      createdAt: DateTime.now(),
    );
    final next = _Entry(job, entry.runner);
    _entries.add(next);
    _publish();
    unawaited(_persist());
    _pump();
    return JobHandle<Object?>(job, next.completer.future);
  }

  /// Remove a finished job from the list (history cleanup). Active jobs
  /// are ignored — cancel them first.
  void remove(String id) {
    _entries.removeWhere((e) => e.job.id == id && e.job.isTerminal);
    _publish();
  }

  void clearFinished() {
    _entries.removeWhere((e) => e.job.isTerminal);
    _publish();
  }

  // ---------------------------------------------------------------- queue

  int _runningCount(bool ffmpegPool) => _entries
      .where(
        (e) => e.slotHeld && ((e.job.kind == JobKind.ffmpeg) == ffmpegPool),
      )
      .length;

  void _pump() {
    for (final entry in _entries) {
      if (entry.job.status != JobStatus.queued || entry.cancelRequested) {
        continue;
      }
      final ffmpegPool = entry.job.kind == JobKind.ffmpeg;
      final limit = ffmpegPool ? maxConcurrentFfmpeg : maxConcurrentLight;
      if (_runningCount(ffmpegPool) >= limit) continue;
      _start(entry);
    }
  }

  void _start(_Entry entry) {
    final job = entry.job;
    entry.slotHeld = true;
    job.status = JobStatus.running;
    job.startedAt = DateTime.now();
    job.stage ??= 'جارٍ المعالجة…';
    _publish();
    unawaited(_persist());
    unawaited(_safeGateway(() => _gateway.jobStart(job)));
    final ctx = _JobContextImpl(this, entry);
    Future<Object?> result;
    try {
      result = entry.runner!(ctx);
    } catch (e, st) {
      result = Future.error(e, st);
    }
    result.then(
      (value) => unawaited(_onRunnerDone(entry, value: value)),
      onError: (Object e, StackTrace st) =>
          unawaited(_onRunnerDone(entry, error: e, stack: st)),
    );
  }

  Future<void> _onRunnerDone(
    _Entry entry, {
    Object? value,
    Object? error,
    StackTrace? stack,
  }) async {
    final job = entry.job;
    entry.slotHeld = false;
    job.finishedAt = DateTime.now();
    job.eta = null;

    if (entry.cancelRequested || error is JobCancelledException) {
      job.status = JobStatus.cancelled;
      job.stage = null;
      if (!entry.completer.isCompleted) {
        entry.completer.completeError(
          error is JobCancelledException
              ? error
              : const JobCancelledException(),
        );
      }
      _publish();
      await _persist();
      unawaited(
        _safeGateway(
          () => _gateway.jobFinish(
            job,
            success: false,
            message: 'تم الإلغاء',
            status: 'cancelled',
          ),
        ),
      );
      _pump();
      return;
    }

    if (error != null) {
      job.status = JobStatus.failed;
      job.error = _arabicError(error);
      job.stage = null;
      if (!entry.completer.isCompleted) {
        entry.completer.completeError(error, stack);
      }
      _publish();
      await _persist();
      unawaited(
        _safeGateway(
          () => _gateway.jobFinish(job, success: false, message: job.error),
        ),
      );
      _pump();
      return;
    }

    // Success: finishing → register output → done.
    job.status = JobStatus.finishing;
    job.progress = 1;
    job.stage = 'جارٍ الحفظ…';
    _publish();
    final out = job.outputPath;
    if (out != null && _outputExists(out)) {
      try {
        await _registrar(File(out), job.effectiveOutputKind);
      } catch (_) {
        // Best-effort: the produced file is what matters.
      }
    }
    if (entry.cancelRequested) {
      // Cancelled while registering the output: the file exists and is in
      // the library, but the user asked to cancel — report cancelled.
      job.status = JobStatus.cancelled;
      job.stage = null;
      if (!entry.completer.isCompleted) {
        entry.completer.completeError(const JobCancelledException());
      }
      _publish();
      await _persist();
      unawaited(
        _safeGateway(
          () => _gateway.jobFinish(
            job,
            success: false,
            message: 'تم الإلغاء',
            status: 'cancelled',
          ),
        ),
      );
      _pump();
      return;
    }
    job.status = JobStatus.done;
    job.stage = null;
    if (!entry.completer.isCompleted) entry.completer.complete(value);
    _publish();
    await _persist();
    unawaited(_safeGateway(() => _gateway.jobFinish(job, success: true)));
    _pump();
  }

  String _arabicError(Object error) {
    // Services in this app already throw Arabic user-facing messages
    // (e.g. VideoException). Keep those; wrap anything else generically
    // instead of leaking a raw English exception into the UI.
    final text = error.toString();
    final hasArabic = text.runes.any((r) => r >= 0x0600 && r <= 0x06FF);
    if (hasArabic) return text;
    return 'حدث خطأ أثناء المعالجة. تأكد من الملف وحاول مرة أخرى.';
  }

  // ------------------------------------------------------------- progress

  void _onProgress(_Entry entry, double? progress, String? stage) {
    final job = entry.job;
    if (job.isTerminal) return;
    if (stage != null) job.stage = stage;
    if (progress == null) {
      job.progress = null;
      job.eta = null;
      entry.emaRate = null;
      entry.lastProgress = null;
      entry.lastProgressAt = null;
    } else {
      final p = progress.clamp(0.0, 1.0).toDouble();
      // Never move backwards (some encoders report jittery progress).
      final current = job.progress ?? 0;
      final next = p < current ? current : p;
      job.progress = next;
      _updateEta(entry, next);
    }
    final now = DateTime.now();
    if (now.difference(_lastProgressNotify).inMilliseconds >= 100) {
      _lastProgressNotify = now;
      _publish();
    }
    // Native notification updates are throttled again in Kotlin (≤2/s);
    // throttle here too to keep channel traffic low.
    if (now.difference(entry.lastNativeUpdate).inMilliseconds >= 500) {
      entry.lastNativeUpdate = now;
      unawaited(_safeGateway(() => _gateway.jobUpdate(job)));
    }
  }

  /// ETA from an exponential moving average of the progress rate
  /// (progress-fraction per second), alpha = 0.3.
  void _updateEta(_Entry entry, double progress) {
    final job = entry.job;
    final now = DateTime.now();
    final lastP = entry.lastProgress;
    final lastAt = entry.lastProgressAt;
    if (lastP != null && lastAt != null && progress > lastP) {
      final dt = now.difference(lastAt).inMilliseconds / 1000.0;
      if (dt > 0.05) {
        final rate = (progress - lastP) / dt;
        entry.emaRate = entry.emaRate == null
            ? rate
            : entry.emaRate! * 0.7 + rate * 0.3;
      }
    }
    if (progress > (lastP ?? -1)) {
      entry.lastProgress = progress;
      entry.lastProgressAt = now;
    }
    final rate = entry.emaRate;
    if (rate != null && rate > 0 && progress > 0.01 && progress < 1) {
      job.eta = Duration(seconds: ((1 - progress) / rate).round());
    } else if (progress >= 1) {
      job.eta = Duration.zero;
    }
  }

  // ---------------------------------------------------------- persistence

  Future<void> _persist() async {
    try {
      final prefs = await _prefsLoader();
      final active = _entries
          .map((e) => e.job)
          .where((j) => j.isActive)
          .map((j) => jsonEncode(j.toJson()))
          .toList();
      await prefs.setStringList(_prefsKey, active);
    } catch (_) {
      // Persistence is best-effort (also keeps tests channel-free).
    }
  }

  Future<void> _safeGateway(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {
      // Notifications must never break processing.
    }
  }

  void _publish() {
    jobs.value = List.unmodifiable(
      _entries.map((e) => e.job).toList().reversed,
    );
    notifyListeners();
  }
}

class _NoopGateway implements JobNativeGateway {
  @override
  Future<void> jobStart(Job job) async {}
  @override
  Future<void> jobUpdate(Job job, {String? status}) async {}
  @override
  Future<void> jobFinish(
    Job job, {
    required bool success,
    String? message,
    String? status,
  }) async {}
}

class _Entry {
  _Entry(this.job, this.runner);
  final Job job;

  /// Type-erased runner; null for jobs reconciled after a restart.
  final Future<Object?> Function(JobContext ctx)? runner;
  final Completer<Object?> completer = Completer<Object?>();

  bool slotHeld = false;
  bool cancelRequested = false;
  bool cancelCallbackFired = false;
  FutureOr<void> Function()? cancelCallback;

  // ETA state.
  double? emaRate;
  double? lastProgress;
  DateTime? lastProgressAt;
  DateTime lastNativeUpdate = DateTime.fromMillisecondsSinceEpoch(0);
}

class _JobContextImpl implements JobContext {
  _JobContextImpl(this._manager, this._entry);
  final JobManager _manager;
  final _Entry _entry;

  @override
  String get jobId => _entry.job.id;

  @override
  bool get isCancelled => _entry.cancelRequested;

  @override
  void reportProgress(double? progress, {String? stage}) =>
      _manager._onProgress(_entry, progress, stage);

  @override
  void registerCancel(FutureOr<void> Function() onCancel) {
    _entry.cancelCallback = onCancel;
    // Cancel was requested before the runner registered its callback
    // (e.g. user tapped cancel in the notification instantly): fire now.
    if (_entry.cancelRequested && !_entry.cancelCallbackFired) {
      _entry.cancelCallbackFired = true;
      unawaited(Future.sync(onCancel).catchError((_) {}));
    }
  }

  @override
  void setOutputPath(String path) {
    _entry.job.outputPath = path;
    unawaited(_manager._persist());
    // Fill outputPath into the Kotlin JSON record immediately: if the
    // process dies after the native work finishes the file, reconcile
    // can still find and register it.
    unawaited(
      _manager._safeGateway(() => _manager._gateway.jobUpdate(_entry.job)),
    );
  }
}
