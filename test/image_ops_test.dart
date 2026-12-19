import 'dart:typed_data';

import 'package:alaa_studio_pro/features/image/image_ops.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Solid-color PNG of [w]x[h].
Uint8List solidPng(int w, int h, int r, int g, int b) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return img.encodePng(image);
}

void main() {
  group('image_ops', () {
    test('bw filter makes r == g == b', () {
      final out = applyFilterAndAdjust(
        solidPng(8, 8, 200, 40, 90),
        ImageFilter.bw,
        const Adjustments(),
        format: 'png',
      );
      final c = pixelColor(out, 0.5, 0.5);
      expect(c.r, c.g);
      expect(c.g, c.b);
    });

    test('invert flips channel values', () {
      final out = applyFilterAndAdjust(
        solidPng(8, 8, 200, 40, 90),
        ImageFilter.invert,
        const Adjustments(),
        format: 'png',
      );
      final c = pixelColor(out, 0.5, 0.5);
      expect(c.r, 55);
      expect(c.g, 215);
      expect(c.b, 165);
    });

    test('resize 50% halves dimensions', () {
      final out = resizeImage(
        solidPng(40, 20, 10, 20, 30),
        scalePercent: 50,
        format: 'png',
      );
      final size = imageSize(out);
      expect(size.width, 20);
      expect(size.height, 10);
    });

    test('frame grows the image by 2*thickness on each axis', () {
      final out = addFrame(
        solidPng(30, 20, 255, 0, 0),
        thickness: 5,
        colorArgb: 0xFFFFFFFF,
        format: 'png',
      );
      final size = imageSize(out);
      expect(size.width, 40);
      expect(size.height, 30);
      // Corner pixel is the frame color, center is the original red.
      expect(pixelColor(out, 0.01, 0.01).hex, '#FFFFFF');
      expect(pixelColor(out, 0.5, 0.5).hex, '#FF0000');
    });

    test('collage of 2 images is wider than tall-ish side by side', () {
      final out = makeCollage([
        solidPng(20, 20, 255, 0, 0),
        solidPng(20, 20, 0, 0, 255),
      ], format: 'png');
      final size = imageSize(out);
      expect(size.width, 1080);
      expect(size.width, greaterThan(size.height));
      // Left half red-ish, right half blue-ish.
      expect(pixelColor(out, 0.25, 0.5).r, greaterThan(200));
      expect(pixelColor(out, 0.75, 0.5).b, greaterThan(200));
    });

    test('collage rejects fewer than 2 images', () {
      expect(
        () => makeCollage([solidPng(8, 8, 1, 2, 3)]),
        throwsFormatException,
      );
    });

    test('socialPad 9:16 produces a 1080x1920 canvas', () {
      final out = socialPad(
        solidPng(100, 60, 30, 120, 200),
        aspectW: 9,
        aspectH: 16,
        format: 'png',
      );
      final size = imageSize(out);
      expect(size.width, 1080);
      expect(size.height, 1920);
      expect(size.width / size.height, closeTo(9 / 16, 0.01));
    });

    test('pixelColor returns the hex of a solid color', () {
      final c = pixelColor(solidPng(8, 8, 0x1A, 0x2B, 0x3C), 0.5, 0.5);
      expect(c.r, 0x1A);
      expect(c.g, 0x2B);
      expect(c.b, 0x3C);
      expect(c.hex, '#1A2B3C');
    });

    test('rotateFlip quarter turn swaps dimensions', () {
      final out = rotateFlip(
        solidPng(40, 20, 9, 9, 9),
        quarterTurns: 1,
        format: 'png',
      );
      final size = imageSize(out);
      expect(size.width, 20);
      expect(size.height, 40);
    });

    test('undecodable input throws an Arabic FormatException', () {
      expect(
        () => applyFilterAndAdjust(
          Uint8List.fromList([1, 2, 3, 4]),
          ImageFilter.none,
          const Adjustments(),
        ),
        throwsFormatException,
      );
    });

    test('compute wrappers accept plain maps', () {
      final out = opApplyFilter({
        'bytes': solidPng(8, 8, 200, 40, 90),
        'filter': ImageFilter.bw.index,
        'format': 'png',
      });
      final c = opPixelColor({'bytes': out, 'fx': 0.5, 'fy': 0.5});
      expect(c['r'], c['g']);
      expect(c['g'], c['b']);
    });
  });
}
