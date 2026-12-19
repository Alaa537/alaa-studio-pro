import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'job.dart';
import 'job_manager.dart';
import 'processing_screen.dart';

/// Floating capsule shown above the bottom navigation bar while any job
/// is active. Tap opens [ProcessingScreen] for the most relevant job
/// (running first, then queued). Swipe/drag down hides it temporarily —
/// it reappears when a new job starts or the active set changes.
///
/// Intended placement (shell, done elsewhere):
/// ```dart
/// Stack(children: [
///   body,
///   const Positioned(
///     left: 16, right: 16, bottom: 92, // above the bottom bar
///     child: JobMiniBar(),
///   ),
/// ])
/// ```
/// Renders [SizedBox.shrink] when nothing is active, so it is safe to
/// leave mounted permanently.
class JobMiniBar extends StatefulWidget {
  const JobMiniBar({super.key, this.onTapJob});

  /// Optional custom tap handler (e.g. shell-level navigation). When null,
  /// pushes [ProcessingScreen] on the nearest Navigator.
  final void Function(String jobId)? onTapJob;

  @override
  State<JobMiniBar> createState() => _JobMiniBarState();
}

class _JobMiniBarState extends State<JobMiniBar> {
  /// Signature of the active set at the moment the user hid the bar.
  /// The bar stays hidden only while that exact set is still active.
  String? _hiddenSignature;
  double _dragDy = 0;

  String _signature(List<Job> active) =>
      active.map((j) => j.id).join(',');

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Job>>(
      valueListenable: JobManager.instance.jobs,
      builder: (context, jobs, _) {
        final active = jobs.where((j) => j.isActive).toList();
        if (active.isEmpty) {
          _hiddenSignature = null;
          return const SizedBox.shrink();
        }
        if (_hiddenSignature == _signature(active)) {
          return const SizedBox.shrink();
        }
        // Most relevant: running/finishing before queued, newest first
        // (jobs list is already newest-first).
        final job = active.firstWhere(
          (j) => j.status != JobStatus.queued,
          orElse: () => active.first,
        );
        final queuedCount =
            active.where((j) => j.status == JobStatus.queued).length;
        final progress = job.progress;
        final accent = [Theme.of(context).colorScheme.primary];

        return GestureDetector(
          onVerticalDragUpdate: (d) {
            if (d.delta.dy > 0) {
              setState(() => _dragDy = (_dragDy + d.delta.dy).clamp(0, 80));
            }
          },
          onVerticalDragEnd: (_) {
            if (_dragDy > 36) {
              setState(() => _hiddenSignature = _signature(active));
            }
            setState(() => _dragDy = 0);
          },
          child: Transform.translate(
            offset: Offset(0, _dragDy),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: () {
                  if (widget.onTapJob != null) {
                    widget.onTapJob!(job.id);
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProcessingScreen(jobId: job.id),
                      ),
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: BoxDecoration(
                    color: AppColors.card.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.stroke),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        height: 34,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 3.5,
                          color: accent.first,
                          backgroundColor: AppColors.stroke.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              job.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _subtitle(job, queuedCount),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (progress != null)
                        Text(
                          '${(progress * 100).round()}٪',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_up_rounded,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _subtitle(Job job, int queuedCount) {
    final base = switch (job.status) {
      JobStatus.queued => 'في الانتظار…',
      JobStatus.finishing => 'جارٍ الحفظ…',
      _ => job.stage ?? 'جارٍ المعالجة…',
    };
    if (queuedCount > 0 && job.status != JobStatus.queued) {
      return '$base • و$queuedCount في الانتظار';
    }
    return base;
  }
}
