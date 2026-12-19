/// تنفيذ التصدير: فحص المصدر، مسح الصمت، رسم العناصر PNG، ترجمة المشروع،
/// تشغيل المراحل عبر JobManager مع تقدم وإلغاء وتنظيف مؤقتات، ثم
/// ResultScreen مع زر «كمّل التعديل» يرجع للاستوديو بنفس المشروع.
library;

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/app_state.dart';
import '../../core/jobs/job.dart';
import 'edit_compiler.dart';
import 'edit_ops.dart';
import 'edit_overlay_renderer.dart';
import 'edit_project_doc.dart';

class EditExportException implements Exception {
  const EditExportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// فحص المصدر ببيانات المترجم الإضافية (دوران/ VFR/معدل عينة).
Future<EditSourceFacts> probeEditSource(EditProject project) async {
  final file = File(project.sourcePath);
  final exists = await file.exists();
  var size = 0;
  if (exists) {
    try {
      size = await file.length();
    } catch (_) {}
  }
  var hasAudio = project.hasAudio;
  var width = project.sourceWidth;
  var height = project.sourceHeight;
  var duration = project.sourceDurationSec;
  var rotation = 0;
  var isVfr = false;
  var sampleRate = 44100;
  try {
    final session = await FFprobeKit.getMediaInformation(project.sourcePath);
    final info = session.getMediaInformation();
    if (info != null) {
      duration = double.tryParse(info.getDuration() ?? '') ?? duration;
      for (final stream in info.getStreams()) {
        if (stream.getType() == 'video' && width == 0) {
          width = stream.getWidth() ?? width;
          height = stream.getHeight() ?? height;
          final tags = stream.getTags();
          rotation = int.tryParse('${tags?['rotate'] ?? 0}') ?? 0;
          final sideData = stream.getAllProperties()?['side_data_list'];
          if (sideData is List) {
            for (final entry in sideData) {
              if (entry is Map && entry['rotation'] is num) {
                rotation = (entry['rotation'] as num).toInt().abs();
              }
            }
          }
          double rate(String? v) {
            if (v == null) return 0;
            final parts = v.split('/');
            if (parts.length == 2) {
              final den = double.tryParse(parts[1]) ?? 0;
              return den == 0
                  ? 0
                  : (double.tryParse(parts[0]) ?? 0) / den;
            }
            return double.tryParse(v) ?? 0;
          }

          final avg = rate(stream.getAverageFrameRate());
          final real = rate(stream.getRealFrameRate());
          if (avg > 0 && real > 0 && (avg - real).abs() / real > 0.02) {
            isVfr = true;
          }
        }
        if (stream.getType() == 'audio') {
          hasAudio = true;
          sampleRate =
              int.tryParse(stream.getSampleRate() ?? '') ?? sampleRate;
        }
      }
    }
  } catch (e) {
    debugPrint('[edit_export] probe: $e');
  }
  final musicExists = project.music == null ||
      await File(project.music!.path).exists();
  return EditSourceFacts(
    exists: exists,
    hasAudio: hasAudio,
    width: width,
    height: height,
    durationSec: duration,
    sizeBytes: size,
    rotationDeg: rotation,
    isVfr: isVfr,
    sampleRate: sampleRate,
    // لا واجهة مساحة حرة في الحزم الحالية؛ preflight يتخطى الفحص.
    freeSpaceBytes: null,
    musicExists: musicExists,
  );
}

Future<bool>? _captionsSupport;

/// هل تدعم نسخة FFmpeg المدمجة فلتر subtitles (حرق الترجمة)؟
/// فحصنا الخاص عبر FFmpegKit — لا اعتماد على ملف فريق آخر.
Future<bool> editCaptionsSupported() {
  return _captionsSupport ??= () async {
    try {
      final session =
          await FFmpegKit.executeWithArguments(['-hide_banner', '-filters']);
      final output = await session.getOutput() ?? '';
      return RegExp(r'\bsubtitles\b').hasMatch(output);
    } catch (e) {
      debugPrint('[edit_export] captions check: $e');
      return false;
    }
  }();
}

/// يمسح الصمت بـ silencedetect ويرجع نطاقاته بزمن المصدر.
Future<List<(double, double)>> _scanSilence(
  EditProject project,
  void Function(int? sessionId) onSession,
) async {
  final completer = Completer<List<(double, double)>>();
  final session = await FFmpegKit.executeWithArgumentsAsync(
    [
      '-hide_banner', '-i', project.sourcePath,
      '-af',
      'silencedetect=noise=${project.audio.silenceThresholdDb}dB'
          ':d=${project.audio.silenceMinSec}',
      '-f', 'null', '-',
    ],
    (session) async {
      if (completer.isCompleted) return;
      final output = await session.getOutput() ?? '';
      completer.complete(
        parseSilencedetectLog(output, project.sourceDurationSec),
      );
    },
    null,
    null,
  );
  onSession(session.getSessionId());
  return completer.future;
}

/// يشغّل مرحلة واحدة ويربط تقدمها وإلغاءها بسياق المهمة.
Future<void> _runStage(
  EditStage stage, {
  required JobContext ctx,
  required double progressFrom,
  required double progressTo,
  required void Function(int? sessionId) onSession,
}) async {
  final completer = Completer<void>();
  final session = await FFmpegKit.executeWithArgumentsAsync(
    stage.args,
    (session) async {
      if (completer.isCompleted) return;
      final rc = await session.getReturnCode();
      if (ReturnCode.isSuccess(rc)) {
        completer.complete();
      } else if (ReturnCode.isCancel(rc) || ctx.isCancelled) {
        completer.completeError(const JobCancelledException());
      } else {
        final log = await session.getOutput();
        debugPrint('[edit_export] ${stage.labelAr} rc=${rc?.getValue()}\n$log');
        completer.completeError(
          const EditExportException(
            'تصدير الفيديو فشل. ممكن المساحة مش كفاية أو صيغة المصدر '
            'غير مدعومة، جرّب تاني.',
          ),
        );
      }
    },
    null,
    (statistics) {
      if (stage.expectedDurationSec <= 0) return;
      final frac = (statistics.getTime() / 1000 / stage.expectedDurationSec)
          .clamp(0.0, 1.0);
      ctx.reportProgress(
        progressFrom + (progressTo - progressFrom) * frac,
        stage: stage.labelAr,
      );
    },
  );
  onSession(session.getSessionId());
  await completer.future;
  final out = File(stage.outputPath);
  if (!await out.exists() || await out.length() == 0) {
    throw const EditExportException('التصدير خلص بس مفيش ملف ناتج.');
  }
}

/// جسم مهمة التصدير داخل JobManager. يرجع ملف الناتج المسجل بالمكتبة
/// (المدير يسجّله عند الانتهاء عبر setOutputPath/القيمة المرجعة).
Future<File> runEditExportJob(EditProject project, JobContext ctx) async {
  int? sessionId;
  var cancelWanted = false;
  ctx.registerCancel(() async {
    cancelWanted = true;
    await FFmpegKit.cancel(sessionId);
  });
  void onSession(int? id) {
    sessionId = id;
    if (cancelWanted || ctx.isCancelled) {
      unawaited(FFmpegKit.cancel(id));
    }
  }

  final tmpRoot = await getTemporaryDirectory();
  final workDir = Directory(
    '${tmpRoot.path}/editor_export_${DateTime.now().millisecondsSinceEpoch}',
  );
  await workDir.create(recursive: true);
  try {
    ctx.reportProgress(0.01, stage: 'فحص الفيديو');
    var effective = project;
    final facts = await probeEditSource(project);
    if (project.audio.removeSilence && facts.hasAudio) {
      ctx.reportProgress(0.03, stage: 'مسح فترات الصمت');
      final ranges = await _scanSilence(project, onSession);
      if (ctx.isCancelled) throw const JobCancelledException();
      // قصّ فعلي للمقاطع حول الصمت حتى تبقى الصورة والصوت متزامنين.
      effective = project.removeSourceRanges(ranges);
    }
    final pre = EditCompiler.preflight(effective, facts);
    if (!pre.canExport) {
      throw EditExportException(pre.errors.first);
    }
    final (outW, outH) = (pre.outputWidth, pre.outputHeight);
    final overlayPaths = <String, String>{};
    for (final element in effective.elements) {
      if (element.kind == EditElementKind.logo) continue;
      final width = (outW * element.scale).round().clamp(16, 3840);
      final path = '${workDir.path}/overlay_${element.id}.png';
      await EditOverlayRenderer.render(
        element,
        widthPx: width,
        outPath: path,
        frameAspect: outH == 0 ? 16 / 9 : outW / outH,
      );
      overlayPaths[element.id] = path;
    }
    final output = await OutputDirs.newFile('video', 'edited', 'mp4');
    ctx.setOutputPath(output.path);
    final plan = EditCompiler.compile(
      project: effective,
      facts: facts,
      outputPath: output.path,
      tempDir: workDir.path,
      overlayPaths: overlayPaths,
    );
    final stageCount = plan.stages.length;
    for (var i = 0; i < stageCount; i++) {
      if (ctx.isCancelled) throw const JobCancelledException();
      await _runStage(
        plan.stages[i],
        ctx: ctx,
        progressFrom: 0.05 + 0.93 * i / stageCount,
        progressTo: 0.05 + 0.93 * (i + 1) / stageCount,
        onSession: onSession,
      );
    }
    if (cancelWanted || ctx.isCancelled) {
      try {
        if (await output.exists()) await output.delete();
      } catch (_) {}
      throw const JobCancelledException();
    }
    ctx.reportProgress(1, stage: 'تم التصدير');
    return output;
  } finally {
    // تنظيف المؤقتات دائمًا: صور العناصر والملف الوسيط.
    try {
      if (await workDir.exists()) await workDir.delete(recursive: true);
    } catch (e) {
      debugPrint('[edit_export] cleanup: $e');
    }
  }
}

