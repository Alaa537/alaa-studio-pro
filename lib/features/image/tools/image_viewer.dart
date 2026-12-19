import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen image viewer: pinch zoom, double-tap zoom toggle, and
/// free portrait/landscape rotation that exists ONLY inside this screen.
/// On exit the app-wide portrait lock (see main.dart) is restored.
class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({
    super.key,
    this.bytes,
    this.path,
    this.title = 'معاينة الصورة',
  }) : assert(bytes != null || path != null);

  final Uint8List? bytes;
  final String? path;
  final String title;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  final TransformationController _transform = TransformationController();
  bool _landscapeLocked = false;

  @override
  void initState() {
    super.initState();
    // Rotation is unlocked only while the viewer is open.
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    _transform.dispose();
    // Restore the app-wide portrait lock and system bars.
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _toggleOrientation() {
    setState(() => _landscapeLocked = !_landscapeLocked);
    SystemChrome.setPreferredOrientations(
      _landscapeLocked
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : DeviceOrientation.values,
    );
  }

  void _doubleTap(TapDownDetails details) {
    final current = _transform.value.getMaxScaleOnAxis();
    if (current > 1.05) {
      _transform.value = Matrix4.identity();
    } else {
      final p = details.localPosition;
      _transform.value = Matrix4.identity()
        ..translateByDouble(-p.dx * 1.5, -p.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 2.5, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.bytes != null
        ? Image.memory(widget.bytes!, fit: BoxFit.contain)
        : Image.file(
            File(widget.path!),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const _ViewerError(),
          );
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: _doubleTap,
              child: InteractiveViewer(
                transformationController: _transform,
                minScale: 1,
                maxScale: 6,
                child: Center(child: image),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _landscapeLocked
                        ? 'السماح بالدوران الحر'
                        : 'قفل على الوضع الأفقي',
                    onPressed: _toggleOrientation,
                    icon: Icon(
                      _landscapeLocked
                          ? Icons.screen_lock_rotation_rounded
                          : Icons.screen_rotation_rounded,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    tooltip: 'إعادة الزوم',
                    onPressed: () => _transform.value = Matrix4.identity(),
                    icon: const Icon(
                      Icons.zoom_out_map_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Positioned(
            bottom: 18,
            left: 0,
            right: 0,
            child: Text(
              'كبّر بإصبعين أو اضغط مرتين، ودوّر الموبايل براحتك هنا بس',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewerError extends StatelessWidget {
  const _ViewerError();

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image_rounded, color: Colors.white54, size: 56),
        SizedBox(height: 12),
        Text(
          'مش قادر أعرض الصورة دي. جرّب صورة تانية.',
          style: TextStyle(color: Colors.white70),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
