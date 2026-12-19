import 'package:alaa_studio_pro/features/pdf/page_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parsePageRange', () {
    test('single page', () {
      expect(parsePageRange('3', 10), [2]);
    });
    test('range', () {
      expect(parsePageRange('1-3', 10), [0, 1, 2]);
    });
    test('mixed list sorted unique', () {
      expect(parsePageRange('5, 1-3, 2', 10), [0, 1, 2, 4]);
    });
    test('reversed range', () {
      expect(parsePageRange('4-2', 10), [1, 2, 3]);
    });
    test('arabic-indic digits and arabic comma', () {
      expect(parsePageRange('١-٣، ٥', 10), [0, 1, 2, 4]);
    });
    test('spaces tolerated', () {
      expect(parsePageRange(' 2 - 4 , 7 ', 10), [1, 2, 3, 6]);
    });
    test('out of range throws', () {
      expect(() => parsePageRange('11', 10), throwsFormatException);
      expect(() => parsePageRange('0', 10), throwsFormatException);
    });
    test('empty throws', () {
      expect(() => parsePageRange('  ', 10), throwsFormatException);
    });
    test('garbage throws', () {
      expect(() => parsePageRange('abc', 10), throwsFormatException);
      expect(() => parsePageRange('1-x', 10), throwsFormatException);
    });
  });
}
