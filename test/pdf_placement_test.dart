import 'package:alaa_studio_pro/features/pdf/tools/pdf_placement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cornerForCenter', () {
    test('quadrants map to service corners (page space, x rightwards)', () {
      expect(cornerForCenter(0.9, 0.9), 'bottomRight');
      expect(cornerForCenter(0.1, 0.9), 'bottomLeft');
      expect(cornerForCenter(0.9, 0.1), 'topRight');
      expect(cornerForCenter(0.1, 0.1), 'topLeft');
    });

    test('middle box is center', () {
      expect(cornerForCenter(0.5, 0.5), 'center');
      expect(cornerForCenter(0.4, 0.6), 'center');
      expect(cornerForCenter(0.5, 0.2), 'topRight');
    });

    test('out-of-range centers clamp', () {
      expect(cornerForCenter(2, -1), 'topRight');
      expect(cornerForCenter(-2, 2), 'bottomLeft');
    });
  });

  group('centerForCorner', () {
    const aspect = 2.0; // element twice as wide as tall
    const pageAspect = 210 / 297;

    test('bottomRight sits inside the page with service margin', () {
      final c = centerForCorner(
        'bottomRight',
        widthFrac: 0.3,
        elementAspect: aspect,
        pageAspect: pageAspect,
      );
      expect(c.x, closeTo(1 - 36 / 595 - 0.15, 0.001));
      expect(c.y, greaterThan(0.8));
      expect(c.y, lessThan(1));
    });

    test('center is the page center', () {
      final c = centerForCorner(
        'center',
        widthFrac: 0.3,
        elementAspect: aspect,
        pageAspect: pageAspect,
      );
      expect(c.x, 0.5);
      expect(c.y, 0.5);
    });

    test('corner centers round-trip through cornerForCenter', () {
      for (final corner in kStampCorners) {
        final c = centerForCorner(
          corner,
          widthFrac: 0.25,
          elementAspect: aspect,
          pageAspect: pageAspect,
        );
        expect(cornerForCenter(c.x, c.y), corner, reason: corner);
      }
    });

    test('snapToCorner keeps width and rotation', () {
      const raw = Placement(
        centerX: 0.85,
        centerY: 0.12,
        widthFrac: 0.3,
        rotationDeg: 30,
      );
      final snapped = snapToCorner(
        raw,
        elementAspect: aspect,
        pageAspect: pageAspect,
      );
      expect(snapped.widthFrac, 0.3);
      expect(snapped.rotationDeg, 30);
      expect(cornerForCenter(snapped.centerX, snapped.centerY), 'topRight');
    });
  });

  group('stamp width conversion', () {
    test('fraction and points round-trip', () {
      expect(stampWidthPt(150 / 595), closeTo(150, 0.5));
      expect(widthFracForStampPt(150), closeTo(150 / 595, 0.001));
    });

    test('clamps to service-safe range', () {
      expect(stampWidthPt(0), 40);
      expect(stampWidthPt(5), 520);
      expect(widthFracForStampPt(10000), 1);
    });
  });

  group('add-text bands', () {
    test('drag Y maps to top/center/bottom thirds', () {
      expect(textBandForY(0.1), 'top');
      expect(textBandForY(0.5), 'center');
      expect(textBandForY(0.9), 'bottom');
      expect(textBandForY(-1), 'top');
      expect(textBandForY(2), 'bottom');
    });

    test('band centers stay in their third', () {
      expect(textBandCenterY('top', 22), lessThan(1 / 3));
      expect(textBandCenterY('center', 22), closeTo(0.5, 0.05));
      expect(textBandCenterY('bottom', 22), greaterThan(2 / 3));
    });

    test('font size and width fraction round-trip', () {
      for (final size in [10.0, 22.0, 40.0, 64.0]) {
        expect(
          fontSizeForWidthFrac(widthFracForFontSize(size)),
          closeTo(size, 0.5),
        );
      }
      expect(fontSizeForWidthFrac(0), 10);
      expect(fontSizeForWidthFrac(1), 64);
    });
  });

  group('fixed-placement services', () {
    test('watermark is centered and rotated -35 like the service', () {
      final p = watermarkPlacement(54);
      expect(p.centerX, 0.5);
      expect(p.centerY, 0.5);
      expect(p.rotationDeg, -35);
    });

    test('page numbers sit at bottom center', () {
      expect(pageNumberPlacement.centerX, 0.5);
      expect(pageNumberPlacement.centerY, greaterThan(0.9));
    });

    test('header band is above footer band', () {
      expect(headerBandCenterY(12), lessThan(0.1));
      expect(footerBandCenterY(12), greaterThan(0.9));
    });
  });

  group('redact fractions', () {
    const pageAspect = 210 / 297;

    test('placement converts to top-left fractions', () {
      const p = Placement(centerX: 0.5, centerY: 0.5, widthFrac: 0.6);
      final f = redactFractions(p, elementAspect: 6, pageAspect: pageAspect);
      expect(f.x, closeTo(0.2, 0.001));
      expect(f.w, closeTo(0.6, 0.001));
      expect(f.y + f.h / 2, closeTo(0.5, 0.001));
    });

    test('box never leaves the page', () {
      const p = Placement(centerX: 0.98, centerY: 0.02, widthFrac: 0.8);
      final f = redactFractions(p, elementAspect: 2, pageAspect: pageAspect);
      expect(f.x + f.w, lessThanOrEqualTo(1.0001));
      expect(f.y, greaterThanOrEqualTo(0));
    });

    test('fractions round-trip through placementForRedact', () {
      final p = placementForRedact(
        x: 0.1,
        y: 0.2,
        w: 0.6,
        h: 0.08,
        pageAspect: pageAspect,
      );
      final aspect = redactAspect(w: 0.6, h: 0.08, pageAspect: pageAspect);
      final f = redactFractions(
        p,
        elementAspect: aspect,
        pageAspect: pageAspect,
      );
      expect(f.x, closeTo(0.1, 0.001));
      expect(f.y, closeTo(0.2, 0.001));
      expect(f.w, closeTo(0.6, 0.001));
      expect(f.h, closeTo(0.08, 0.001));
    });
  });

  group('angles', () {
    test('normalize to (-180, 180]', () {
      expect(normalizeAngle(190), -170);
      expect(normalizeAngle(-190), 170);
      expect(normalizeAngle(360), 0);
      expect(normalizeAngle(180), 180);
    });

    test('snap to 15-degree steps', () {
      expect(snapAngle(7), 0);
      expect(snapAngle(8), 15);
      expect(snapAngle(-44), -45);
      expect(snapAngle(0), 0);
    });
  });

  group('indicesToRangeText', () {
    test('compresses consecutive runs', () {
      expect(indicesToRangeText([0, 1, 2, 4]), '1-3,5');
      expect(indicesToRangeText([0]), '1');
      expect(indicesToRangeText([2, 0, 1, 1]), '1-3');
      expect(indicesToRangeText([]), '');
    });
  });

  group('compress estimate', () {
    test('stronger level estimates smaller size', () {
      final none = compressEstimateFrac('none');
      final normal = compressEstimateFrac('normal');
      final best = compressEstimateFrac('best');
      expect(best.maxFrac, lessThan(normal.maxFrac));
      expect(normal.maxFrac, lessThan(none.maxFrac));
      expect(best.minFrac, greaterThan(0));
    });
  });

  group('Placement.clamped', () {
    test('keeps center and width in range', () {
      const p = Placement(
        centerX: 2,
        centerY: -1,
        widthFrac: 5,
        rotationDeg: 370,
      );
      final c = p.clamped();
      expect(c.centerX, 1);
      expect(c.centerY, 0);
      expect(c.widthFrac, 1);
      expect(c.rotationDeg, 10);
    });
  });
}
