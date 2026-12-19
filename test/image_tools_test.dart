import 'dart:typed_data';

import 'package:alaa_studio_pro/features/image/image_screen.dart';
import 'package:alaa_studio_pro/features/image/tools/image_job.dart'
    show
        batchStageLabel,
        nearestWatermarkCorner,
        sniffImageExt,
        watermarkCornerCenter,
        ImageHistory;
import 'package:alaa_studio_pro/features/image/tools/image_tools_registry.dart';
import 'package:alaa_studio_pro/features/image/tools/live_preview.dart';
import 'package:alaa_studio_pro/features/image/tools/tool_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _png(int w, int h, int r, int g, int b) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return img.encodePng(image);
}

void main() {
  group('registry', () {
    test('all 22 image tool ids build a screen, unknown ids do not', () {
      expect(kImageToolIds.length, 22);
      expect(kImageToolIds.toSet().length, 22);
      for (final id in kImageToolIds) {
        expect(isImageToolId(id), isTrue, reason: id);
        expect(buildImageTool(id), isNotNull, reason: id);
      }
      expect(isImageToolId('vid_compress'), isFalse);
      expect(buildImageTool('vid_compress'), isNull);
    });

    test('email preset targets img_target_size at 200KB', () {
      expect(ImageToolPreset.emailSmall.toolId, 'img_target_size');
      expect(ImageToolPreset.emailSmall.targetKb, 200);
      expect(ImageToolPreset.emailSmall.label, 'للإيميل (حجم صغير)');
      expect(
        buildImageTool('img_target_size', preset: ImageToolPreset.emailSmall),
        isNotNull,
      );
    });
  });

  group('pure helpers', () {
    test('batchStageLabel is aggregated «done من total»', () {
      expect(batchStageLabel(3, 8), '3 من 8');
      expect(batchStageLabel(1, 1), '1 من 1');
    });

    test('sniffImageExt reads magic bytes', () {
      expect(sniffImageExt(_png(2, 2, 0, 0, 0)), 'png');
      expect(
        sniffImageExt(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
        'jpg',
      );
      expect(sniffImageExt(Uint8List.fromList([1, 2, 3])), 'jpg');
    });

    test('watermark drag snaps to nearest supported corner', () {
      expect(
        nearestWatermarkCorner(const Offset(0.9, 0.9), sizePct: 22),
        'bottomRight',
      );
      expect(
        nearestWatermarkCorner(const Offset(0.08, 0.08), sizePct: 22),
        'topLeft',
      );
      expect(
        nearestWatermarkCorner(const Offset(0.5, 0.5), sizePct: 22),
        'center',
      );
      final center = watermarkCornerCenter('bottomRight', sizePct: 20);
      expect(center.dx, closeTo(0.87, 0.001));
      expect(center.dy, closeTo(0.87, 0.001));
    });

    test('divider fraction is clamped', () {
      expect(clampDivider(-1), 0.04);
      expect(clampDivider(2), 0.96);
      expect(clampDivider(0.5), 0.5);
    });

    test('ImageHistory undo/redo is multi-step and capped', () {
      final history = ImageHistory(capacity: 3);
      ({Uint8List bytes, int width, int height}) snap(int n) =>
          (bytes: Uint8List.fromList([n]), width: n, height: n);
      var current = snap(0);
      for (var i = 1; i <= 5; i++) {
        history.pushUndo(current);
        current = snap(i);
      }
      expect(history.undoDepth, 3);
      current = history.undo(current)!;
      expect(current.width, 4);
      current = history.undo(current)!;
      expect(current.width, 3);
      expect(history.canRedo, isTrue);
      current = history.redo(current)!;
      expect(current.width, 4);
      // A fresh edit clears the redo stack.
      history.pushUndo(current);
      expect(history.canRedo, isFalse);
    });
  });

  group('widgets', () {
    testWidgets('before/after slider shows labels and survives drag', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LivePreview(
              cacheKey: 'test',
              directOriginal: _png(40, 30, 255, 0, 0),
              directPreview: _png(40, 30, 0, 0, 255),
              aspectRatio: 40 / 30,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('قبل'), findsOneWidget);
      expect(find.text('بعد'), findsOneWidget);
      final center = tester.getCenter(find.byType(LivePreview));
      await tester.dragFrom(center, const Offset(-90, 0));
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Long-press compare: original label stays, no crash on release.
      await tester.longPress(find.byType(LivePreview), warnIfMissed: false);
      await tester.pump();
      expect(find.text('قبل'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('slider row and color row do not overflow at 360dp/150%', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  ImageSliderRow(
                    label: 'سماكة الإطار',
                    value: 24,
                    min: 4,
                    max: 120,
                    display: '24px',
                    onChanged: (_) {},
                  ),
                  ImageColorRow(selected: Colors.white, onPick: (_) {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
