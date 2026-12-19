import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// Small painters/clippers for LivePreview (before/after divider,
/// transparency checkerboard, floating labels).

class PreviewChip extends StatelessWidget {
  const PreviewChip({super.key, required this.icon, required this.label});
  final IconData? icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon == null && label.startsWith('جارٍ'))
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Clips to the region right of [fraction] (the "before" side).
class RightClipper extends CustomClipper<Rect> {
  const RightClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(size.width * fraction, 0, size.width, size.height);

  @override
  bool shouldReclip(RightClipper old) => old.fraction != fraction;
}

/// Transparency checkerboard behind previews (rounded corners, PNG…).
class CheckerboardPainter extends CustomPainter {
  const CheckerboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 14.0;
    final light = Paint()..color = const Color(0xFF2A3358);
    final dark = Paint()..color = const Color(0xFF171D38);
    canvas.drawRect(Offset.zero & size, dark);
    for (var y = 0; y < size.height / cell; y++) {
      for (var x = 0; x < size.width / cell; x++) {
        if ((x + y).isEven) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), light);
        }
      }
    }
  }

  @override
  bool shouldRepaint(CheckerboardPainter old) => false;
}

/// Placeholder while the proxy is being prepared.
class PreviewLoading extends StatelessWidget {
  const PreviewLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 220,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('جارٍ تجهيز المعاينة…'),
          ],
        ),
      ),
    );
  }
}

/// Arabic error placeholder with retry, shown when the source image
/// cannot be read for preview.
class PreviewError extends StatelessWidget {
  const PreviewError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_rounded,
              size: 44,
              color: context.palette.muted,
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(message, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
