part of 'result_screen.dart';

/// Preview, sizes card and painters for [ResultScreen], split out
/// to keep result_screen.dart small. Same library, same API.
extension _ResultPreview on _ResultScreenState {
  Widget _preview(ThemeData theme) {
    switch (widget.kind) {
      case 'video':
        return ProPlayer(widget.outputPath, compact: true);
      case 'audio':
        return ProPlayer(widget.outputPath, isAudio: true, compact: true);
      case 'image':
        return ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.file(
            File(widget.outputPath),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _iconPreview(Icons.broken_image_rounded),
          ),
        );
      case 'pdf':
        return GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              if (_pdfThumbPath != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    File(_pdfThumbPath!),
                    height: 300,
                    fit: BoxFit.contain,
                  ),
                )
              else if (_pdfThumbFailed)
                _iconPreview(Icons.picture_as_pdf_rounded)
              else
                const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _open,
                icon: const Icon(Icons.menu_book_rounded),
                label: const Text('افتح في القارئ'),
              ),
            ],
          ),
        );
      default:
        return _iconPreview(Icons.insert_drive_file_rounded);
    }
  }

  Widget _iconPreview(IconData icon) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Center(
        child: GradientIcon(
          icon: icon,
          colors: _colors,
          size: 76,
          iconSize: 38,
        ),
      ),
    );
  }

  Widget _sizesCard(ThemeData theme) {
    final out = _outputSize;
    final orig = widget.originalSizeBytes;
    Widget cell(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        children: [
          Row(
            children: [
              if (orig != null) ...[
                cell('قبل', formatBytes(orig)),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: AppColors.muted,
                  size: 20,
                ),
              ],
              cell('بعد', out == null ? '…' : formatBytes(out)),
            ],
          ),
          if (orig != null && out != null && orig > 0) ...[
            const SizedBox(height: 12),
            _savingsBadge(orig, out),
          ],
        ],
      ),
    );
  }

  Widget _savingsBadge(int orig, int out) {
    final saved = orig - out;
    final pct = (saved.abs() / orig * 100).round();
    final smaller = saved > 0;
    final color = smaller ? const Color(0xFF00B894) : AppColors.gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        smaller
            ? 'وفّرت $pct% من الحجم (${formatBytes(saved)})'
            : saved == 0
            ? 'نفس الحجم تقريبًا'
            : 'الحجم زاد $pct% (${formatBytes(-saved)})',
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Draws a gradient disc, then strokes the check mark with [progress].
class _CheckPainter extends CustomPainter {
  const _CheckPainter({required this.progress, required this.colors});
  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final disc = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: colors,
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, disc);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    if (progress <= 0) return;
    final w = size.width;
    final path = Path()
      ..moveTo(w * 0.30, w * 0.52)
      ..lineTo(w * 0.45, w * 0.67)
      ..lineTo(w * 0.72, w * 0.36);
    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress);
    canvas.drawPath(
      drawn,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.085
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
    // Soft glow ring that expands as the check completes.
    canvas.drawCircle(
      center,
      radius * (0.9 + 0.25 * progress),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = colors.first.withValues(
          alpha: 0.35 * math.sin(progress * math.pi),
        ),
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.colors != colors;
}

class _MediaPreviewPage extends StatelessWidget {
  const _MediaPreviewPage({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    );
  }
}
