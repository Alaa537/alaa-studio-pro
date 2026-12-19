import 'dart:io';

import 'package:alaa_studio_pro/core/jobs/job.dart';
import 'package:alaa_studio_pro/core/jobs/job_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Part 5: reconcile of Kotlin-written per-job JSON records
/// (contract documented on JobRecordStore in JobForegroundService.kt).
/// Real temp files are used so the default output check
/// (exists + non-zero size) is exercised, not faked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late List<String> registered;
  late List<String> cleaned;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('reconcile_test_');
    registered = [];
    cleaned = [];
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Map<String, dynamic> record({
    required String id,
    required String status,
    String? outputPath,
  }) => {
    'version': 1,
    'id': id,
    'title': 'عملية $id',
    'toolId': 'vid_compress',
    'kind': 'ffmpeg',
    'outputKind': 'video',
    'outputPath': outputPath,
    'startedAtMs': DateTime.now().millisecondsSinceEpoch,
    'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    'status': status,
  };

  Future<JobManager> managerWith(List<Map<String, dynamic>> records) async {
    final manager = JobManager.forTesting(
      registrar: (file, kind) async => registered.add('${file.path}|$kind'),
      recordLoader: () async => records,
      recordCleaner: (ids) async => cleaned.addAll(ids),
    );
    await manager.init();
    return manager;
  }

  test(
    'completed record with real output: done + registered + cleaned',
    () async {
      final out = File('${tmp.path}/done.mp4');
      await out.writeAsBytes([1, 2, 3]);
      final manager = await managerWith([
        record(id: 'j_done', status: 'completed', outputPath: out.path),
      ]);
      expect(manager.jobById('j_done')?.status, JobStatus.done);
      expect(manager.jobById('j_done')?.progress, 1);
      expect(registered, ['${out.path}|video']);
      expect(cleaned, ['j_done']);
    },
  );

  test('running record whose output finished after isolate death: '
      'rescued as done and registered', () async {
    final out = File('${tmp.path}/rescued.mp4');
    await out.writeAsBytes(List.filled(1024, 7));
    final manager = await managerWith([
      record(id: 'j_run', status: 'running', outputPath: out.path),
    ]);
    expect(manager.jobById('j_run')?.status, JobStatus.done);
    expect(registered, ['${out.path}|video']);
    expect(cleaned, ['j_run']);
  });

  test('zero-size output: failed, not registered', () async {
    final out = File('${tmp.path}/empty.mp4');
    await out.create();
    expect(await out.length(), 0);
    final manager = await managerWith([
      record(id: 'j_zero', status: 'running', outputPath: out.path),
    ]);
    expect(manager.jobById('j_zero')?.status, JobStatus.failed);
    expect(manager.jobById('j_zero')?.error, contains('أُغلق'));
    expect(registered, isEmpty);
    expect(cleaned, ['j_zero']);
  });

  test('deleted/missing output: failed, not registered', () async {
    final manager = await managerWith([
      record(
        id: 'j_gone',
        status: 'completed',
        outputPath: '${tmp.path}/nope.mp4',
      ),
    ]);
    expect(manager.jobById('j_gone')?.status, JobStatus.failed);
    expect(registered, isEmpty);
    expect(cleaned, ['j_gone']);
  });

  test('cancelled record: cancelled even if a partial file exists, '
      'never registered', () async {
    final out = File('${tmp.path}/partial.mp4');
    await out.writeAsBytes(List.filled(512, 1));
    final manager = await managerWith([
      record(id: 'j_cancel', status: 'cancelled', outputPath: out.path),
    ]);
    expect(manager.jobById('j_cancel')?.status, JobStatus.cancelled);
    expect(registered, isEmpty);
    expect(cleaned, ['j_cancel']);
  });

  test('failed record: failed with Arabic error, not registered', () async {
    final out = File('${tmp.path}/whatever.mp4');
    await out.writeAsBytes([9]);
    final manager = await managerWith([
      record(id: 'j_fail', status: 'failed', outputPath: out.path),
    ]);
    expect(manager.jobById('j_fail')?.status, JobStatus.failed);
    expect(manager.jobById('j_fail')?.error, isNotEmpty);
    expect(registered, isEmpty);
  });

  test('malformed records are ignored, valid ones still reconciled', () async {
    final out = File('${tmp.path}/ok.mp4');
    await out.writeAsBytes([1]);
    final manager = await managerWith([
      {'status': 'running'}, // no id
      {'id': '', 'status': 'running'},
      record(id: 'j_ok', status: 'completed', outputPath: out.path),
    ]);
    expect(manager.jobs.value.length, 1);
    expect(manager.jobById('j_ok')?.status, JobStatus.done);
    expect(cleaned, ['j_ok']);
  });
}
