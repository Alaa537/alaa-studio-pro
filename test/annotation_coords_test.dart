import 'package:alaa_studio_pro/features/pdf/annotation/annotation_engine.dart';
import 'package:alaa_studio_pro/features/pdf/annotation/annotation_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('rotation transforms', () {
    const points = [
      NormPoint(0, 0),
      NormPoint(1, 0),
      NormPoint(0, 1),
      NormPoint(1, 1),
      NormPoint(0.25, 0.75),
      NormPoint(0.5, 0.5),
    ];

    test('display <-> page round-trips for every rotation', () {
      for (final rotation in [0, 90, 180, 270, 360, -90]) {
        for (final p in points) {
          final back = pageToDisplayNorm(
            displayToPageNorm(p, rotation),
            rotation,
          );
          expect(back.x, closeTo(p.x, 1e-9), reason: 'rot=$rotation p=$p');
          expect(back.y, closeTo(p.y, 1e-9), reason: 'rot=$rotation p=$p');
        }
      }
    });

    test('known corners: /Rotate 90 turns page clockwise on screen', () {
      // Unrotated top-left appears at display top-right.
      expect(pageToDisplayNorm(const NormPoint(0, 0), 90), const NormPoint(1, 0));
      // Unrotated top-right appears at display bottom-right.
      expect(pageToDisplayNorm(const NormPoint(1, 0), 90), const NormPoint(1, 1));
      // And the inverse mapping used when flattening.
      expect(displayToPageNorm(const NormPoint(1, 0), 90), const NormPoint(0, 0));
    });

    test('known corners: 180 and 270', () {
      expect(
        pageToDisplayNorm(const NormPoint(0, 0), 180),
        const NormPoint(1, 1),
      );
      expect(pageToDisplayNorm(const NormPoint(0, 0), 270), const NormPoint(0, 1));
      expect(displayToPageNorm(const NormPoint(0, 1), 270), const NormPoint(0, 0));
    });

    test('norm <-> pdf points round-trip with real page size', () {
      for (final rotation in [0, 90, 180, 270]) {
        final pdf = normToPdfPoint(
          const NormPoint(0.3, 0.6),
          595,
          842,
          rotation,
        );
        final back = pdfPointToNorm(pdf.x, pdf.y, 595, 842, rotation);
        expect(back.x, closeTo(0.3, 1e-9));
        expect(back.y, closeTo(0.6, 1e-9));
      }
    });

    test('center of page maps to center in points regardless of rotation', () {
      for (final rotation in [0, 90, 180, 270]) {
        final pdf = normToPdfPoint(
          const NormPoint(0.5, 0.5),
          600,
          800,
          rotation,
        );
        expect(pdf.x, closeTo(300, 1e-9));
        expect(pdf.y, closeTo(400, 1e-9));
      }
    });

    test('displayed aspect swaps on 90/270', () {
      expect(displayedAspect(595, 842, 0), closeTo(595 / 842, 1e-9));
      expect(displayedAspect(595, 842, 90), closeTo(842 / 595, 1e-9));
      expect(displayedAspect(595, 842, 180), closeTo(595 / 842, 1e-9));
      expect(displayedAspect(595, 842, 270), closeTo(842 / 595, 1e-9));
    });

    test('stroke width scales by displayed width', () {
      expect(normWidthToPdf(0.01, 600, 800, 0), closeTo(6, 1e-9));
      expect(normWidthToPdf(0.01, 600, 800, 90), closeTo(8, 1e-9));
    });
  });

  group('geometry', () {
    test('distance point to segment', () {
      expect(
        distancePointToSegment(
          const NormPoint(0.5, 0.5),
          const NormPoint(0, 0),
          const NormPoint(1, 0),
        ),
        closeTo(0.5, 1e-9),
      );
      // Beyond the end: distance to the endpoint.
      expect(
        distancePointToSegment(
          const NormPoint(2, 0),
          const NormPoint(0, 0),
          const NormPoint(1, 0),
        ),
        closeTo(1, 1e-9),
      );
    });

    test('eraser hit test: stroke, shape outline, text box', () {
      const stroke = Annotation(
        id: 's',
        kind: AnnotationKind.stroke,
        page: 0,
        points: [NormPoint(0.1, 0.1), NormPoint(0.9, 0.1)],
        colorArgb: 0xFF000000,
      );
      expect(annotationHitTest(stroke, const NormPoint(0.5, 0.11), 0.012), isTrue);
      expect(annotationHitTest(stroke, const NormPoint(0.5, 0.5), 0.012), isFalse);

      const rect = Annotation(
        id: 'r',
        kind: AnnotationKind.rect,
        page: 0,
        points: [NormPoint(0.2, 0.2), NormPoint(0.8, 0.8)],
        colorArgb: 0xFF000000,
      );
      expect(annotationHitTest(rect, const NormPoint(0.2, 0.5), 0.012), isTrue);
      expect(annotationHitTest(rect, const NormPoint(0.5, 0.5), 0.012), isFalse);

      const text = Annotation(
        id: 't',
        kind: AnnotationKind.text,
        page: 0,
        points: [NormPoint(0.1, 0.1)],
        colorArgb: 0xFF000000,
        text: 'ملاحظة',
      );
      expect(annotationHitTest(text, const NormPoint(0.15, 0.12), 0.01), isTrue);
      expect(annotationHitTest(text, const NormPoint(0.9, 0.9), 0.01), isFalse);
    });

    test('arrow head wings sit behind the tip', () {
      final (w1, w2) = arrowHeadPoints(
        const NormPoint(0, 0.5),
        const NormPoint(1, 0.5),
        0.05,
      );
      expect(w1.x, lessThan(1));
      expect(w2.x, lessThan(1));
      expect(w1.y, isNot(closeTo(w2.y, 0.001)));
    });
  });

  group('document draft json', () {
    test('encode/decode round-trips every kind', () {
      final doc = AnnotationDocument()
        ..add(
          const Annotation(
            id: '1',
            kind: AnnotationKind.stroke,
            page: 0,
            points: [NormPoint(0.1, 0.2), NormPoint(0.3, 0.4)],
            colorArgb: 0xFFE53935,
            width: 0.006,
          ),
        )
        ..add(
          const Annotation(
            id: '2',
            kind: AnnotationKind.highlighter,
            page: 2,
            points: [NormPoint(0.5, 0.5)],
            colorArgb: 0xFFFDD835,
            width: 0.028,
            opacity: 0.35,
          ),
        )
        ..add(
          const Annotation(
            id: '3',
            kind: AnnotationKind.text,
            page: 2,
            points: [NormPoint(0.7, 0.1)],
            colorArgb: 0xFF1E88E5,
            text: 'مهم جدًا',
            fontSize: 0.065,
          ),
        );
      final restored = AnnotationDocument.decode(doc.encode());
      expect(restored.totalCount, 3);
      expect(restored.annotatedPages, {0, 2});
      final text = restored.onPage(2).last;
      expect(text.kind, AnnotationKind.text);
      expect(text.text, 'مهم جدًا');
      expect(text.fontSize, 0.065);
      expect(restored.onPage(0).first.points.last, const NormPoint(0.3, 0.4));
      expect(restored.onPage(2).first.opacity, 0.35);
    });

    test('corrupt draft decodes to empty document', () {
      expect(AnnotationDocument.decode(null).isEmpty, isTrue);
      expect(AnnotationDocument.decode('').isEmpty, isTrue);
      expect(AnnotationDocument.decode('{not json').isEmpty, isTrue);
      expect(AnnotationDocument.decode('{"v":1}').isEmpty, isTrue);
    });
  });

  group('engine undo/redo + draft autosave', () {
    Annotation stroke(String id, int page, double y) => Annotation(
      id: id,
      kind: AnnotationKind.stroke,
      page: page,
      points: [NormPoint(0.1, y), NormPoint(0.9, y)],
      colorArgb: 0xFF000000,
    );

    test('add, undo, redo', () {
      final engine = AnnotationEngine();
      engine.add(stroke('a', 0, 0.2));
      engine.add(stroke('b', 0, 0.4));
      expect(engine.document.totalCount, 2);
      engine.undo();
      expect(engine.document.totalCount, 1);
      expect(engine.canRedo, isTrue);
      engine.redo();
      expect(engine.document.totalCount, 2);
      engine.dispose();
    });

    test('eraser removes topmost touched stroke, undo restores order', () {
      final engine = AnnotationEngine();
      engine.add(stroke('a', 0, 0.5));
      engine.add(stroke('b', 0, 0.5));
      expect(engine.eraseAt(0, const NormPoint(0.5, 0.5)), isTrue);
      expect(engine.document.onPage(0).single.id, 'a');
      engine.undo();
      expect(engine.document.onPage(0).map((a) => a.id), ['a', 'b']);
      expect(engine.eraseAt(0, const NormPoint(0.5, 0.05)), isFalse);
      engine.dispose();
    });

    test('clear page is one undo step', () {
      final engine = AnnotationEngine();
      engine.add(stroke('a', 1, 0.2));
      engine.add(stroke('b', 1, 0.4));
      engine.add(stroke('c', 2, 0.2));
      engine.clearPage(1);
      expect(engine.document.totalCount, 1);
      engine.undo();
      expect(engine.document.totalCount, 3);
      expect(engine.document.onPage(1).map((a) => a.id), ['a', 'b']);
      engine.dispose();
    });

    test('draft saver receives restorable json after flush', () async {
      String? saved;
      final engine = AnnotationEngine(
        draftSaver: (json) async => saved = json,
      );
      engine.add(stroke('a', 3, 0.3));
      await engine.flushDraft();
      expect(saved, isNotNull);
      final restored = AnnotationDocument.decode(saved);
      expect(restored.onPage(3).single.id, 'a');
      engine.dispose();
    });

    test('tool defaults: highlighter widens, pen narrows back', () {
      final engine = AnnotationEngine();
      engine.setTool(AnnotationTool.highlighter);
      expect(engine.widthNorm, greaterThan(0.02));
      engine.setTool(AnnotationTool.pen);
      expect(engine.widthNorm, lessThanOrEqualTo(0.02));
      engine.dispose();
    });
  });
}
