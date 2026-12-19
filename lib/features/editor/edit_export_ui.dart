/// واجهة التصدير: تأكيد بالتقديرات والتحذيرات، مهمة JobManager،
/// ثم ResultScreen مع زر «كمّل التعديل».
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/file_service.dart';
import '../../core/jobs/job.dart';
import '../../core/jobs/job_manager.dart';
import '../../core/jobs/processing_screen.dart';
import '../../core/result_screen.dart';
import '../../core/widgets.dart';
import 'edit_compiler.dart';
import 'edit_export.dart';
import 'edit_project_doc.dart';

/// تدفق التصدير من الواجهة: تأكيد بالتقديرات والتحذيرات، ثم مهمة
/// JobManager وشاشة تقدم، ثم النتيجة مع زر «كمّل التعديل».
Future<void> exportEditProject(
  BuildContext context,
  EditProject project,
) async {
  final facts = await probeEditSource(project);
  if (!context.mounted) return;
  final pre = EditCompiler.preflight(project, facts);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final palette = ctx.palette;
      return AlertDialog(
        title: const Text('تصدير الفيديو'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'المدة ${pre.outputDurationSec.toStringAsFixed(1)} ثانية • '
                '${pre.outputWidth}×${pre.outputHeight}',
              ),
              Text('الحجم المتوقع تقريبًا ${formatBytes(pre.estimatedSizeBytes)}'),
              Text(
                'الوقت المتوقع تقريبًا '
                '${pre.estimatedTimeSec.ceil()} ثانية'
                '${pre.stageCount > 1 ? ' على مرحلتين' : ''}',
              ),
              for (final error in pre.errors)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error,
                    style: TextStyle(color: palette.error),
                  ),
                ),
              for (final warning in pre.warnings)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    warning,
                    style: TextStyle(color: palette.warning),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: pre.canExport ? () => Navigator.pop(ctx, true) : null,
            child: const Text('صدّر'),
          ),
        ],
      );
    },
  );
  if (confirmed != true || !context.mounted) return;

  final handle = JobManager.instance.submit<File>(
    title: 'تصدير فيديو معدّل',
    toolId: 'video_editor',
    kind: JobKind.ffmpeg,
    outputKind: 'video',
    runner: (ctx) => runEditExportJob(project, ctx),
  );
  final screenFuture = Navigator.of(context).push<String?>(
    fadeThroughRoute(
      ProcessingScreen(jobId: handle.job.id, autoCloseOnDone: true),
    ),
  );
  File? output;
  Object? error;
  try {
    output = await handle.future;
  } catch (e) {
    error = e;
  }
  final screenPath = await screenFuture;
  if (!context.mounted) return;
  final resultPath = screenPath ?? output?.path;
  if (resultPath != null && error == null) {
    await Navigator.of(context).push(
      fadeThroughRoute(
        _EditResultScreen(
          outputPath: resultPath,
          originalSizeBytes: facts.sizeBytes > 0 ? facts.sizeBytes : null,
        ),
      ),
    );
  } else if (error != null && error is! JobCancelledException) {
    showSnack(
      context,
      error is EditExportException
          ? error.message
          : 'حصلت مشكلة أثناء التصدير. جرّب تاني.',
      error: true,
    );
  }
}

/// ResultScreen الموجودة مع شريط سفلي فيه «كمّل التعديل» صراحةً —
/// يرجع للاستوديو والمشروع كما هو (غير هدّام).
class _EditResultScreen extends StatelessWidget {
  const _EditResultScreen({required this.outputPath, this.originalSizeBytes});
  final String outputPath;
  final int? originalSizeBytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ResultScreen(
        outputPath: outputPath,
        kind: 'video',
        originalSizeBytes: originalSizeBytes,
        title: 'تم تصدير الفيديو',
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: PrimaryButton(
            label: 'كمّل التعديل',
            icon: Icons.content_cut_rounded,
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
      ),
    );
  }
}
