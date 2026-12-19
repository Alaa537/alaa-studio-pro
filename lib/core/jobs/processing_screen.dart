import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'job.dart';
import 'job_manager.dart';

/// Full-screen progress view for one job.
///
/// Shows a local progress ring (deliberately self-contained — no dependency
/// on other teams' progress widgets), the Arabic stage label, ETA, a
/// «كمّل في الخلفية» button (just pops; the job keeps running under the
/// foreground service) and «إلغاء» with confirmation. On success it offers
/// an optional open-result action; on failure/cancel it offers retry
/// (when the runner is still in memory).
///
/// Usage:
/// ```dart
/// final handle = JobManager.instance.submit(...);
/// Navigator.push(context, MaterialPageRoute(
///   builder: (_) => ProcessingScreen(
///     jobId: handle.job.id,
///     onOpenOutput: (path) => openResult(path),
///   ),
/// ));
/// ```
class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({
    super.key,
    required this.jobId,
    this.onOpenOutput,
    this.autoCloseOnDone = false,
  });

  final String jobId;

  /// Called with the output path when the user taps «فتح النتيجة».
  /// If null, that button is hidden.
  final void Function(String outputPath)? onOpenOutput;

  /// When true, pops automatically ~900ms after success, returning the
  /// output path as the route result.
  final bool autoCloseOnDone;

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  late String _jobId = widget.jobId;
  bool _autoCloseScheduled = false;

  Job? get _job => JobManager.instance.jobById(_jobId);

  Future<void> _confirmCancel(Job job) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء العملية؟'),
        content: Text('سيتم إيقاف «${job.title}» ولن يتم حفظ أي نتيجة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('متابعة المعالجة'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إلغاء العملية'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await JobManager.instance.cancel(_jobId);
    }
  }

  void _retry() {
    final handle = JobManager.instance.retry(_jobId);
    if (handle == null) return;
    // Swallow the result here; the original caller already got its error,
    // and this screen follows the new job by id.
    unawaited(handle.future.catchError((_) => null));
    setState(() {
      _jobId = handle.job.id;
      _autoCloseScheduled = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Job>>(
      valueListenable: JobManager.instance.jobs,
      builder: (context, jobs, _) {
        final job = _job;
        return Scaffold(
          appBar: AppBar(title: Text(job?.title ?? 'المعالجة')),
          body: SafeArea(
            child: job == null
                ? const Center(child: Text('هذه العملية لم تعد موجودة.'))
                : _body(context, job),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, Job job) {
    if (job.status == JobStatus.done &&
        widget.autoCloseOnDone &&
        !_autoCloseScheduled) {
      _autoCloseScheduled = true;
      Timer(const Duration(milliseconds: 900), () {
        if (mounted) Navigator.of(context).pop(job.outputPath);
      });
    }
    final scheme = Theme.of(context).colorScheme;
    final accent = [scheme.primary, scheme.secondary];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: Column(
        children: [
          const Spacer(),
          _ProgressRing(
            progress: job.isActive ? job.progress : (job.status == JobStatus.done ? 1 : job.progress),
            colors: accent,
            center: _ringCenter(job),
          ),
          const SizedBox(height: 28),
          Text(
            _headline(job),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (job.stage != null && job.isActive)
            Text(
              job.stage!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.muted),
            ),
          if (job.status == JobStatus.queued)
            Text(
              'في الانتظار… ستبدأ تلقائيًا عند انتهاء العملية الحالية.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.muted),
            ),
          if (job.isActive && job.eta != null && job.eta! > Duration.zero)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'الوقت المتبقي تقريبًا ${_formatEta(job.eta!)}',
                style: TextStyle(fontSize: 14, color: AppColors.muted),
              ),
            ),
          if (job.status == JobStatus.failed && job.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                job.error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          const Spacer(),
          ..._actions(context, job),
        ],
      ),
    );
  }

  Widget _ringCenter(Job job) {
    switch (job.status) {
      case JobStatus.done:
        return const Icon(Icons.check_rounded, size: 56);
      case JobStatus.failed:
        return const Icon(Icons.error_outline_rounded, size: 56);
      case JobStatus.cancelled:
        return const Icon(Icons.cancel_outlined, size: 56);
      case JobStatus.queued:
        return const Icon(Icons.hourglass_top_rounded, size: 48);
      case JobStatus.running:
      case JobStatus.finishing:
        final p = job.progress;
        return Text(
          p == null ? '…' : '${(p * 100).round()}٪',
          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800),
        );
    }
  }

  String _headline(Job job) => switch (job.status) {
    JobStatus.queued => 'في قائمة الانتظار',
    JobStatus.running => job.title,
    JobStatus.finishing => 'جارٍ الحفظ…',
    JobStatus.done => 'تم بنجاح 🎉',
    JobStatus.failed => 'لم تكتمل العملية',
    JobStatus.cancelled => 'تم الإلغاء',
  };

  List<Widget> _actions(BuildContext context, Job job) {
    if (job.isActive) {
      return [
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.layers_outlined),
          label: const Text('كمّل في الخلفية'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _confirmCancel(job),
          icon: const Icon(Icons.close_rounded),
          label: const Text('إلغاء'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'تقدر تخرج من الشاشة أو تصغّر التطبيق، والمعالجة هتكمل في الخلفية وهيوصلك إشعار عند الانتهاء.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
      ];
    }
    return [
      if (job.status == JobStatus.done &&
          job.outputPath != null &&
          widget.onOpenOutput != null) ...[
        FilledButton.icon(
          onPressed: () => widget.onOpenOutput!(job.outputPath!),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('فتح النتيجة'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (job.status == JobStatus.failed ||
          job.status == JobStatus.cancelled) ...[
        FilledButton.icon(
          onPressed: _retry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('إعادة المحاولة'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
        ),
        const SizedBox(height: 12),
      ],
      OutlinedButton(
        onPressed: () => Navigator.of(context).pop(job.outputPath),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
        ),
        child: const Text('إغلاق'),
      ),
    ];
  }

  static String _formatEta(Duration d) {
    if (d.inHours > 0) {
      return '${d.inHours} س ${d.inMinutes.remainder(60)} د';
    }
    if (d.inMinutes > 0) {
      return '${d.inMinutes} د ${d.inSeconds.remainder(60)} ث';
    }
    return '${d.inSeconds} ث';
  }
}

/// Self-contained gradient progress ring. Determinate when [progress] is
/// 0..1; otherwise a rotating arc (indeterminate).
class _ProgressRing extends StatefulWidget {
  const _ProgressRing({
    required this.progress,
    required this.colors,
    required this.center,
  });

  final double? progress;
  final List<Color> colors;
  final Widget center;

  @override
  State<_ProgressRing> createState() => _ProgressRingState();
}

class _ProgressRingState extends State<_ProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.progress == null) _spin.repeat();
  }

  @override
  void didUpdateWidget(_ProgressRing old) {
    super.didUpdateWidget(old);
    if (widget.progress == null && !_spin.isAnimating) {
      _spin.repeat();
    } else if (widget.progress != null && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      height: 190,
      child: AnimatedBuilder(
        animation: _spin,
        builder: (context, _) => CustomPaint(
          painter: _RingPainter(
            progress: widget.progress,
            spin: _spin.value,
            colors: widget.colors,
            trackColor: AppColors.stroke,
          ),
          child: Center(child: widget.center),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.spin,
    required this.colors,
    required this.trackColor,
  });

  final double? progress;
  final double spin;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = trackColor.withValues(alpha: 0.45);
    canvas.drawCircle(rect.center, arcRect.width / 2, track);

    final sweep = progress == null
        ? math.pi * 0.7
        : math.pi * 2 * progress!.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    final start = progress == null
        ? -math.pi / 2 + spin * math.pi * 2
        : -math.pi / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: start,
        endAngle: start + sweep,
        colors: colors,
      ).createShader(rect);
    canvas.drawArc(arcRect, start, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.spin != spin || old.colors != colors;
}
