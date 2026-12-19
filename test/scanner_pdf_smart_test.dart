import 'package:alaa_studio_pro/features/pdf/smart/smart_logic.dart';
import 'package:alaa_studio_pro/features/scanner/crop_overlay.dart';
import 'package:alaa_studio_pro/features/scanner/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('findRedactMatches', () {
    test('finds email, Egyptian phone and long number', () {
      const text =
          'تواصل على ahmed.test@example.com أو 01001234567 '
          'والرقم القومي 29001011234567 شكرًا';
      final matches = findRedactMatches(text);
      expect(matches.map((m) => m.kind), [
        RedactPatternKind.email,
        RedactPatternKind.phone,
        RedactPatternKind.longNumber,
      ]);
      expect(matches[0].text, 'ahmed.test@example.com');
      expect(matches[1].text, '01001234567');
      expect(matches[2].text, '29001011234567');
    });

    test('phone is not double-counted as long number', () {
      final matches = findRedactMatches('اتصل 01112345678 دلوقتي');
      expect(matches, hasLength(1));
      expect(matches.single.kind, RedactPatternKind.phone);
    });

    test('international and separated phones', () {
      final matches = findRedactMatches('+20 100 123 4567 و 0100-123-4567');
      expect(
        matches.where((m) => m.kind == RedactPatternKind.phone),
        isNotEmpty,
      );
    });

    test('short numbers and dates are ignored', () {
      final matches = findRedactMatches('صفحة 12 من 2026-12-19 والمبلغ 500');
      expect(matches, isEmpty);
    });

    test('user words match literally and case-insensitively', () {
      final matches = findRedactMatches(
        'عقد شركة الأمل مع AL-AMAL فرع القاهرة',
        words: ['شركة الأمل', 'al-amal'],
        emails: false,
        phones: false,
        longNumbers: false,
      );
      expect(matches, hasLength(2));
      expect(matches.every((m) => m.kind == RedactPatternKind.word), isTrue);
    });

    test('disabled patterns are skipped', () {
      final matches = findRedactMatches(
        'a@b.com و 01001234567',
        emails: false,
        phones: false,
      );
      expect(matches, isEmpty);
    });

    test('counts per kind', () {
      final counts = redactMatchCounts(
        findRedactMatches('a@b.com و c@d.org و 01001234567'),
      );
      expect(counts[RedactPatternKind.email], 2);
      expect(counts[RedactPatternKind.phone], 1);
    });
  });

  group('blank page ratio', () {
    test('white page has zero content', () {
      expect(blankContentRatio(List.filled(100, 255)), 0);
    });

    test('half dark page', () {
      expect(
        blankContentRatio([...List.filled(50, 0), ...List.filled(50, 255)]),
        0.5,
      );
    });

    test('sensitivity widens what counts as blank', () {
      expect(isBlankRatio(0.0, 0), isTrue);
      expect(isBlankRatio(0.02, 0), isFalse);
      expect(isBlankRatio(0.02, 1), isTrue);
      expect(blankThresholdFor(0), lessThan(blankThresholdFor(1)));
    });
  });

  group('split planning', () {
    test('splitGroupsBySize packs greedily within the limit', () {
      expect(splitGroupsBySize([4, 4, 4, 4], 10), [
        [0, 1],
        [2, 3],
      ]);
    });

    test('single oversize page stays alone', () {
      expect(splitGroupsBySize([3, 20, 3], 10), [
        [0],
        [1],
        [2],
      ]);
    });

    test('splitGroupsAtBlank drops separators', () {
      expect(splitGroupsAtBlank(7, {2, 5}), [
        [0, 1],
        [3, 4],
        [6],
      ]);
      expect(splitGroupsAtBlank(3, {0, 2}), [
        [1],
      ]);
      expect(splitGroupsAtBlank(2, {0, 1}), isEmpty);
    });
  });

  group('smart naming', () {
    test('first meaningful line wins', () {
      expect(
        smartNameFromText('\n12\nعقد إيجار شقة سكنية\nبين الطرفين…'),
        'عقد إيجار شقة سكنية',
      );
    });

    test('page-number lines are skipped', () {
      expect(
        smartNameFromText('صفحة 1\nتقرير المبيعات الشهري'),
        'تقرير المبيعات الشهري',
      );
    });

    test('no usable text falls back', () {
      expect(smartNameFromText('123 456\n!!!'), 'مستند');
      expect(smartNameFromText('', fallback: ''), '');
    });

    test('sanitize removes path characters and caps length', () {
      expect(sanitizeFileName('تقرير/2026: النهائي*'), 'تقرير 2026 النهائي');
      expect(sanitizeFileName('أ' * 100).length, lessThanOrEqualTo(60));
    });

    test('scan name carries date and time', () {
      expect(
        smartScanName(DateTime(2026, 12, 19, 18, 36)),
        'مستند ممسوح 2026-12-19 18-36',
      );
    });
  });

  group('scanner draft JSON', () {
    test('round-trips pages, edits and settings', () {
      final draft = ScanDraft(
        id: 'scan_1',
        title: 'مستند ممسوح 2026-12-19 18-36',
        createdAtMs: 1000,
        updatedAtMs: 2000,
        pageSize: ScanPageSize.fit,
        marginPt: 12,
        qualityIndex: 2,
        exportedPath: '/tmp/out.pdf',
        pages: [
          const ScanPageData(
            id: 'page_1',
            fileName: 'page_1.jpg',
            cropLeft: 0.1,
            cropTop: 0.05,
            cropRight: 0.9,
            cropBottom: 0.95,
            rotationTurns: 1,
            mode: ScanMode.bw,
          ),
          const ScanPageData(id: 'page_2', fileName: 'page_2.png'),
        ],
      );
      final restored = ScanDraft.decode(draft.encode());
      expect(restored.id, 'scan_1');
      expect(restored.title, draft.title);
      expect(restored.pageSize, ScanPageSize.fit);
      expect(restored.marginPt, 12);
      expect(restored.qualityIndex, 2);
      expect(restored.exportedPath, '/tmp/out.pdf');
      expect(restored.pages, hasLength(2));
      final first = restored.pages.first;
      expect(first.cropLeft, closeTo(0.1, 1e-9));
      expect(first.cropBottom, closeTo(0.95, 1e-9));
      expect(first.rotationTurns, 1);
      expect(first.mode, ScanMode.bw);
      expect(first.isCropped, isTrue);
      expect(restored.pages[1].mode, ScanMode.document);
    });

    test('unknown enum values fall back safely', () {
      final restored = ScanDraft.fromJson({
        'id': 'x',
        'pageSize': 'weird',
        'pages': [
          {'id': 'p', 'file': 'p.jpg', 'mode': 'weird'},
        ],
      });
      expect(restored.pageSize, ScanPageSize.a4);
      expect(restored.pages.single.mode, ScanMode.document);
    });

    test('copyWith clamps crop and rotation', () {
      const page = ScanPageData(id: 'p', fileName: 'p.jpg');
      final edited = page.copyWith(
        cropLeft: 0.99,
        cropRight: 0.1,
        rotationTurns: 5,
      );
      expect(edited.cropRight - edited.cropLeft, greaterThanOrEqualTo(0.05));
      expect(edited.rotationTurns, 1);
    });
  });

  group('crop rect clamping', () {
    test('keeps a minimum size inside the page', () {
      final r = clampCrop((left: 0.98, top: 0.98, right: 1.0, bottom: 1.0));
      expect(r.right - r.left, greaterThanOrEqualTo(0.08));
      expect(r.bottom - r.top, greaterThanOrEqualTo(0.08));
      expect(r.right, lessThanOrEqualTo(1));
    });
  });
}
