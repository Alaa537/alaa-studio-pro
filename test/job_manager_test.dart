import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alaa_studio_pro/core/jobs/job.dart';
import 'package:alaa_studio_pro/core/jobs/job_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tick([int ms = 10]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  JobManager freshManager({
    JobOutputRegistrar? registrar,
    bool Function(String path)? outputExists,
  }) {
    SharedPreferences.setMockInitialValues({});
    return JobManager.forTesting(
      registrar: registrar,
      // No real files in tests unless a test says otherwise.
      outputExists: outputExists ?? (_) => false,
    );
  }

  group('queue & concurrency', () {
    test('only one ffmpeg job runs at a time', () async {
      final manager = freshManager();
      final gate1 = Completer<void>();
      final gate2 = Completer<void>();
      final h1 = manager.submit<void>(
        title: 'فيديو ١',
        toolId: 't1',
        kind: JobKind.ffmpeg,
        runner: (_) => gate1.future,
      );
      final h2 = manager.submit<void>(
        title: 'فيديو ٢',
        toolId: 't2',
        kind: JobKind.ffmpeg,
        runner: (_) => gate2.future,
      );
      await tick();
      expect(h1.job.status, JobStatus.running);
      expect(h2.job.status, JobStatus.queued);

      gate1.complete();
      await h1.future;
      await tick();
      expect(h1.job.status, JobStatus.done);
      expect(h2.job.status, JobStatus.running);

      gate2.complete();
      await h2.future;
      expect(h2.job.status, JobStatus.done);
    });

    test('pdf/image pool allows two, third waits', () async {
      final manager = freshManager();
      final gates = [Completer<void>(), Completer<void>(), Completer<void>()];
      final handles = [
        for (var i = 0; i < 3; i++)
          manager.submit<void>(
            title: 'عملية $i',
            toolId: 't$i',
            kind: i.isEven ? JobKind.pdf : JobKind.image,
            runner: (_) => gates[i].future,
          ),
      ];
      await tick();
      expect(handles[0].job.status, JobStatus.running);
      expect(handles[1].job.status, JobStatus.running);
      expect(handles[2].job.status, JobStatus.queued);
      for (final g in gates) {
        g.complete();
      }
      await Future.wait(handles.map((h) => h.future));
      expect(manager.hasActiveJobs, isFalse);
    });

    test('ffmpeg and light pools do not block each other', () async {
      final manager = freshManager();
      final gate = Completer<void>();
      final video = manager.submit<void>(
        title: 'فيديو',
        toolId: 'v',
        kind: JobKind.ffmpeg,
        runner: (_) => gate.future,
      );
      final pdf = manager.submit<String>(
        title: 'PDF',
        toolId: 'p',
        kind: JobKind.pdf,
        runner: (_) async => 'done',
      );
      await tick();
      expect(video.job.status, JobStatus.running);
      expect(await pdf.future, 'done');
      gate.complete();
      await video.future;
    });
  });

  group('cancel', () {
    test('cancelling a queued job never runs it', () async {
      final manager = freshManager();
      final gate = Completer<void>();
      final blocker = manager.submit<void>(
        title: 'حاجز',
        toolId: 'b',
        kind: JobKind.ffmpeg,
        runner: (_) => gate.future,
      );
      var ran = false;
      final queued = manager.submit<void>(
        title: 'منتظرة',
        toolId: 'q',
        kind: JobKind.ffmpeg,
        runner: (_) async => ran = true,
      );
      final expectation = expectLater(
        queued.future,
        throwsA(isA<JobCancelledException>()),
      );
      await tick();
      await manager.cancel(queued.job.id);
      await expectation;
      expect(queued.job.status, JobStatus.cancelled);
      expect(ran, isFalse);
      gate.complete();
      await blocker.future;
    });

    test('cancelling a running job fires its cancel callback and '
        'frees the slot after it settles', () async {
      final manager = freshManager();
      final gate = Completer<void>();
      var cancelFired = false;
      final running = manager.submit<void>(
        title: 'جارية',
        toolId: 'r',
        kind: JobKind.ffmpeg,
        runner: (ctx) async {
          ctx.registerCancel(() {
            cancelFired = true;
            if (!gate.isCompleted) gate.complete();
          });
          await gate.future;
          throw const JobCancelledException();
        },
      );
      final next = manager.submit<String>(
        title: 'التالي',
        toolId: 'n',
        kind: JobKind.ffmpeg,
        runner: (_) async => 'ok',
      );
      final expectation = expectLater(
        running.future,
        throwsA(isA<JobCancelledException>()),
      );
      await tick();
      expect(next.job.status, JobStatus.queued);
      await manager.cancel(running.job.id);
      expect(cancelFired, isTrue);
      expect(running.job.status, JobStatus.cancelled);
      await expectation;
      expect(await next.future, 'ok');
      expect(next.job.status, JobStatus.done);
    });
  });

  group('retry & failure', () {
    test('failed job keeps Arabic error and retry re-runs the runner',
        () async {
      final manager = freshManager();
      var attempts = 0;
      final handle = manager.submit<String>(
        title: 'محاولة',
        toolId: 'x',
        kind: JobKind.pdf,
        runner: (_) async {
          attempts++;
          if (attempts == 1) throw Exception('الملف تالف');
          return 'نجحت';
        },
      );
      await expectLater(handle.future, throwsA(isA<Exception>()));
      expect(handle.job.status, JobStatus.failed);
      expect(handle.job.error, contains('الملف تالف'));

      final retried = manager.retry(handle.job.id);
      expect(retried, isNotNull);
      expect(retried!.job.id, isNot(handle.job.id));
      expect(await retried.future, 'نجحت');
      expect(retried.job.status, JobStatus.done);
      expect(attempts, 2);
    });

    test('retry returns null for done/unknown jobs', () async {
      final manager = freshManager();
      final handle = manager.submit<void>(
        title: 'تمام',
        toolId: 'x',
        kind: JobKind.other,
        runner: (_) async {},
      );
      await handle.future;
      expect(manager.retry(handle.job.id), isNull);
      expect(manager.retry('nope'), isNull);
    });
  });

  group('progress, ETA, output', () {
    test('progress is monotonic and ETA appears from EMA rate', () async {
      final manager = freshManager();
      final gate = Completer<void>();
      late JobContext captured;
      final handle = manager.submit<void>(
        title: 'تقدم',
        toolId: 'p',
        kind: JobKind.pdf,
        runner: (ctx) async {
          captured = ctx;
          await gate.future;
        },
      );
      await tick();
      captured.reportProgress(0.1, stage: 'جارٍ…');
      await tick(150);
      captured.reportProgress(0.3);
      expect(handle.job.progress, 0.3);
      expect(handle.job.stage, 'جارٍ…');
      expect(handle.job.eta, isNotNull);
      captured.reportProgress(0.2); // regression is ignored
      expect(handle.job.progress, 0.3);
      gate.complete();
      await handle.future;
      expect(handle.job.progress, 1);
    });

    test('string result is taken as output path and registered', () async {
      final registered = <String>[];
      final manager = freshManager(
        registrar: (file, kind) async =>
            registered.add('${file.path}|$kind'),
        outputExists: (_) => true,
      );
      final handle = manager.submit<String>(
        title: 'تصدير',
        toolId: 'e',
        kind: JobKind.ffmpeg,
        outputKind: 'audio',
        runner: (_) async => '/tmp/out.mp3',
      );
      expect(await handle.future, '/tmp/out.mp3');
      expect(handle.job.outputPath, '/tmp/out.mp3');
      expect(registered, ['/tmp/out.mp3|audio']);
    });
  });

  group('persistence & reconcile', () {
    test('active job is persisted, removed when done', () async {
      final manager = freshManager();
      final gate = Completer<void>();
      final handle = manager.submit<void>(
        title: 'محفوظة',
        toolId: 's',
        kind: JobKind.pdf,
        runner: (ctx) async {
          ctx.setOutputPath('/tmp/out.pdf');
          await gate.future;
        },
      );
      await tick(30);
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList('jobs.active.v1') ?? [];
      expect(raw.length, 1);
      final saved = jsonDecode(raw.single) as Map<String, dynamic>;
      expect(saved['id'], handle.job.id);
      expect(saved['outputPath'], '/tmp/out.pdf');

      gate.complete();
      await handle.future;
      await tick(30);
      expect(prefs.getStringList('jobs.active.v1'), isEmpty);
    });

    test('reconcile: completed output registered as done, '
        'interrupted job failed with Arabic message', () async {
      final doneJob = Job(
        id: 'old_done',
        title: 'فيديو قديم',
        toolId: 'v',
        kind: JobKind.ffmpeg,
        createdAt: DateTime.now(),
        status: JobStatus.running,
        outputPath: '/tmp/finished.mp4',
      );
      final lostJob = Job(
        id: 'old_lost',
        title: 'PDF قديم',
        toolId: 'p',
        kind: JobKind.pdf,
        createdAt: DateTime.now(),
        status: JobStatus.running,
        outputPath: '/tmp/missing.pdf',
      );
      SharedPreferences.setMockInitialValues({
        'jobs.active.v1': [
          jsonEncode(doneJob.toJson()),
          jsonEncode(lostJob.toJson()),
        ],
      });
      final registered = <String>[];
      final manager = JobManager.forTesting(
        registrar: (file, kind) async =>
            registered.add('${file.path}|$kind'),
        outputExists: (path) => path == '/tmp/finished.mp4',
      );
      await manager.init();

      final done = manager.jobById('old_done');
      final lost = manager.jobById('old_lost');
      expect(done?.status, JobStatus.done);
      expect(registered, ['/tmp/finished.mp4|video']);
      expect(lost?.status, JobStatus.failed);
      expect(lost?.error, contains('أُغلق'));
      // Reconciled jobs have no runner to retry.
      expect(manager.retry('old_lost'), isNull);
      // Persisted active list is cleared after reconciliation.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('jobs.active.v1'), isEmpty);
      expect(File('/tmp/finished.mp4').existsSync(), isFalse); // sanity
    });
  });
}
