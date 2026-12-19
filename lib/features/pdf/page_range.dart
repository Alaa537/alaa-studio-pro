/// Parses a human page selection like "1-3, 5, 8-10" into sorted unique
/// 0-based page indices. Supports Arabic-Indic digits (١٢٣) too.
/// Throws [FormatException] with an Arabic message on invalid input.
List<int> parsePageRange(String input, int pageCount) {
  if (pageCount <= 0) {
    throw const FormatException('الملف لا يحتوي على صفحات.');
  }
  final normalized = input
      .replaceAllMapped(
        RegExp(r'[٠-٩]'),
        (m) => '${m.group(0)!.codeUnitAt(0) - 0x660}',
      )
      .replaceAll('،', ',')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .trim();
  if (normalized.isEmpty) {
    throw const FormatException('اكتب أرقام الصفحات الأول، زي: 1-3,5');
  }
  final result = <int>{};
  for (final part in normalized.split(',')) {
    final p = part.trim();
    if (p.isEmpty) continue;
    if (p.contains('-')) {
      final bits = p.split('-').map((e) => e.trim()).toList();
      if (bits.length != 2) {
        throw FormatException('صيغة غير صحيحة: "$p"');
      }
      final start = int.tryParse(bits[0]);
      final end = int.tryParse(bits[1]);
      if (start == null || end == null) {
        throw FormatException('أرقام غير صحيحة في: "$p"');
      }
      final lo = start < end ? start : end;
      final hi = start < end ? end : start;
      _checkPage(lo, pageCount);
      _checkPage(hi, pageCount);
      for (var i = lo; i <= hi; i++) {
        result.add(i - 1);
      }
    } else {
      final n = int.tryParse(p);
      if (n == null) {
        throw FormatException('رقم غير صحيح: "$p"');
      }
      _checkPage(n, pageCount);
      result.add(n - 1);
    }
  }
  if (result.isEmpty) {
    throw const FormatException('لم يتم اختيار أي صفحة.');
  }
  return result.toList()..sort();
}

void _checkPage(int page, int pageCount) {
  if (page < 1 || page > pageCount) {
    throw FormatException(
      'الصفحة $page غير موجودة. الملف فيه $pageCount صفحة.',
    );
  }
}
