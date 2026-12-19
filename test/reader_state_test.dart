import 'package:alaa_studio_pro/features/pdf/reader/reader_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReaderFileState persistence', () {
    test('encode/decode round-trip', () {
      const state = ReaderFileState(
        page: 41,
        mode: ReaderMode.spread,
        theme: ReadingTheme.sepia,
        brightness: 0.7,
        bookmarks: {3, 41, 9},
      );
      final restored = ReaderFileState.decode(state.encode());
      expect(restored.page, 41);
      expect(restored.mode, ReaderMode.spread);
      expect(restored.theme, ReadingTheme.sepia);
      expect(restored.brightness, 0.7);
      expect(restored.bookmarks, {3, 9, 41});
    });

    test('corrupt or missing data falls back to defaults', () {
      for (final raw in [null, '', 'garbage', '{"page":"x"}']) {
        final state = ReaderFileState.decode(raw);
        expect(state.page, 0);
        expect(state.mode, ReaderMode.horizontal);
        expect(state.theme, ReadingTheme.normal);
        expect(state.bookmarks, isEmpty);
      }
    });

    test('unknown enum names and out-of-range brightness are clamped', () {
      final state = ReaderFileState.decode(
        '{"page":5,"mode":"diagonal","theme":"neon","brightness":9}',
      );
      expect(state.page, 5);
      expect(state.mode, ReaderMode.horizontal);
      expect(state.theme, ReadingTheme.normal);
      expect(state.brightness, 1.0);
    });

    test('file key is stable and distinguishes files', () {
      expect(
        readerFileKey('/docs/book.pdf', 12345),
        readerFileKey('/docs/book.pdf', 12345),
      );
      expect(
        readerFileKey('/docs/book.pdf', 12345),
        isNot(readerFileKey('/docs/book.pdf', 999)),
      );
      expect(
        readerFileKey('/docs/book.pdf', 12345),
        isNot(readerFileKey('/docs/other.pdf', 12345)),
      );
    });
  });

  group('LruCache', () {
    test('evicts least recently used beyond capacity', () {
      final evicted = <int>[];
      final cache = LruCache<int, String>(
        3,
        onEvict: (k, v) => evicted.add(k),
      );
      cache
        ..put(1, 'a')
        ..put(2, 'b')
        ..put(3, 'c');
      expect(cache.get(1), 'a'); // 1 becomes most recent
      cache.put(4, 'd'); // evicts 2
      expect(evicted, [2]);
      expect(cache.keysOldestFirst, [3, 1, 4]);
      cache.put(5, 'e'); // evicts 3
      expect(evicted, [2, 3]);
      expect(cache.length, 3);
    });

    test('peek does not refresh recency; re-put does', () {
      final cache = LruCache<int, String>(2)
        ..put(1, 'a')
        ..put(2, 'b');
      expect(cache.peek(1), 'a');
      cache.put(3, 'c');
      expect(cache.contains(1), isFalse);
      cache.put(2, 'b2');
      cache.put(4, 'd');
      expect(cache.contains(2), isTrue);
      expect(cache.peek(2), 'b2');
    });
  });

  group('arabic search normalization', () {
    test('unifies alef forms, teh marbuta, maksura, strips harakat', () {
      expect(normalizeForSearch('الإسلام'), normalizeForSearch('الاسلام'));
      expect(normalizeForSearch('مدرسة'), normalizeForSearch('مدرسه'));
      expect(normalizeForSearch('موسى'), normalizeForSearch('موسي'));
      expect(normalizeForSearch('بِسْمِ ٱللَّهِ'), normalizeForSearch('بسم الله'));
      expect(normalizeForSearch('الصفحة ١٢'), contains('12'));
      expect(normalizeForSearch('Hello'), 'hello');
    });

    test('findHits matches across spelling variants with snippets', () {
      final pages = [
        'مقدمة الكتاب عن الإسلام وتاريخه الطويل في المنطقة',
        'فصل آخر لا علاقة له بالموضوع إطلاقا هنا',
        'وذكر الاسلام مرة أخرى في الخاتمة مع الاسلام أيضا',
      ];
      final hits = findHits(pages, 'الإسلام');
      expect(hits.map((h) => h.page), [0, 2, 2]);
      expect(hits.first.snippet, contains('الإسلام'));
    });

    test('empty query and no-match return nothing', () {
      expect(findHits(['نص'], '  '), isEmpty);
      expect(findHits(['نص قصير'], 'غير موجود'), isEmpty);
    });

    test('looksScanned detects image-only documents', () {
      expect(looksScanned(['', '  ', '']), isTrue);
      expect(looksScanned(['صفحة واحدة فيها نص حقيقي كفاية للبحث والقراءة']), isFalse);
    });
  });
}
