/// Pure logic for the smart PDF tools (v5 part 4) — no IO, no Flutter,
/// fully unit-testable: redaction patterns, blank-page ratio, split
/// planning and smart file naming.
library;

// ---------------------------------------------------------------- redaction

enum RedactPatternKind { email, phone, longNumber, word }

extension RedactPatternKindX on RedactPatternKind {
  String get label => switch (this) {
    RedactPatternKind.email => 'بريد إلكتروني',
    RedactPatternKind.phone => 'رقم هاتف',
    RedactPatternKind.longNumber => 'رقم طويل',
    RedactPatternKind.word => 'كلمة محددة',
  };
}

/// One sensitive match inside a piece of text (character offsets).
class RedactMatch {
  const RedactMatch({
    required this.kind,
    required this.text,
    required this.start,
    required this.end,
  });

  final RedactPatternKind kind;
  final String text;
  final int start;
  final int end;

  @override
  String toString() => 'RedactMatch(${kind.name}, "$text", $start..$end)';
}

final RegExp _emailRe = RegExp(
  r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
);

/// Egyptian mobiles (01xxxxxxxxx, optionally +20/0020), international
/// numbers with a leading +, and separated groups like 0100-123-4567.
final RegExp _phoneRe = RegExp(
  r'(?:\+20|0020|0)?1[0125]\d{8}'
  r'|\+\d[\d\s\-]{7,}\d'
  r'|\d{3,4}[\s\-]\d{3,4}[\s\-]\d{3,4}',
);

/// Ten or more consecutive digits (Latin or Arabic-Indic): national ids,
/// card numbers, account numbers.
final RegExp _longNumberRe = RegExp(r'[\d٠-٩]{10,}');

int _digitCount(String s) =>
    s.runes.where((r) => (r >= 0x30 && r <= 0x39) || (r >= 0x660 && r <= 0x669)).length;

/// Finds every sensitive match in [text]: user [words] (literal,
/// case-insensitive) plus the enabled built-in patterns. Overlapping
/// matches are resolved keeping the stronger kind
/// (email > phone > long number > word), then the longer match, so a
/// phone number is not double-counted as a long number.
List<RedactMatch> findRedactMatches(
  String text, {
  List<String> words = const [],
  bool emails = true,
  bool phones = true,
  bool longNumbers = true,
}) {
  final found = <RedactMatch>[];
  bool isDigitAt(int i) {
    if (i < 0 || i >= text.length) return false;
    final r = text.codeUnitAt(i);
    return (r >= 0x30 && r <= 0x39) || (r >= 0x660 && r <= 0x669);
  }

  void collect(RegExp re, RedactPatternKind kind, {bool phoneCheck = false}) {
    for (final m in re.allMatches(text)) {
      final value = m.group(0)!;
      if (phoneCheck && _digitCount(value) < 9) continue;
      // A phone-shaped substring inside a longer digit run (national id)
      // is a long number, not a phone.
      if (phoneCheck && (isDigitAt(m.start - 1) || isDigitAt(m.end))) {
        continue;
      }
      // Phone-shaped numbers belong to the phone category even when that
      // category is disabled, so they are not re-reported as long numbers.
      if (kind == RedactPatternKind.longNumber &&
          RegExp(r'^01[0125]\d{8}$').hasMatch(value)) {
        continue;
      }
      found.add(
        RedactMatch(kind: kind, text: value, start: m.start, end: m.end),
      );
    }
  }

  if (emails) collect(_emailRe, RedactPatternKind.email);
  if (phones) collect(_phoneRe, RedactPatternKind.phone, phoneCheck: true);
  if (longNumbers) collect(_longNumberRe, RedactPatternKind.longNumber);
  for (final raw in words) {
    final word = raw.trim();
    if (word.isEmpty) continue;
    collect(
      RegExp(RegExp.escape(word), caseSensitive: false),
      RedactPatternKind.word,
    );
  }

  int rank(RedactPatternKind k) => switch (k) {
    RedactPatternKind.email => 0,
    RedactPatternKind.phone => 1,
    RedactPatternKind.longNumber => 2,
    RedactPatternKind.word => 3,
  };
  found.sort((a, b) {
    final byRank = rank(a.kind).compareTo(rank(b.kind));
    if (byRank != 0) return byRank;
    return (b.end - b.start).compareTo(a.end - a.start);
  });
  final kept = <RedactMatch>[];
  for (final m in found) {
    final overlaps = kept.any((k) => m.start < k.end && k.start < m.end);
    if (!overlaps) kept.add(m);
  }
  kept.sort((a, b) => a.start.compareTo(b.start));
  return kept;
}

/// Counts per kind, for the confirmation summary («لقينا ٣ أرقام هاتف…»).
Map<RedactPatternKind, int> redactMatchCounts(List<RedactMatch> matches) {
  final counts = <RedactPatternKind, int>{};
  for (final m in matches) {
    counts[m.kind] = (counts[m.kind] ?? 0) + 1;
  }
  return counts;
}

// ------------------------------------------------------------- blank pages

/// Fraction of sampled pixels that carry content (darker than
/// [darkThreshold] on a 0..255 gray scale). 0 = perfectly white page.
double blankContentRatio(List<int> graySamples, {int darkThreshold = 245}) {
  if (graySamples.isEmpty) return 0;
  var dark = 0;
  for (final v in graySamples) {
    if (v < darkThreshold) dark++;
  }
  return dark / graySamples.length;
}

/// Maps the sensitivity slider (0..1) to the content ratio below which
/// a page counts as blank: 0.05% (only truly empty) up to ~3% (pages
/// with a stray mark / page number also count).
double blankThresholdFor(double sensitivity) {
  final s = sensitivity.clamp(0.0, 1.0);
  return 0.0005 + s * s * 0.03;
}

bool isBlankRatio(double ratio, double sensitivity) =>
    ratio <= blankThresholdFor(sensitivity);

// ---------------------------------------------------------------- splitting

/// Greedy split plan: consecutive page groups whose estimated total
/// size stays within [maxBytes]. A single page bigger than the limit
/// forms its own group (it cannot be split further).
List<List<int>> splitGroupsBySize(List<int> pageBytes, int maxBytes) {
  if (maxBytes <= 0) {
    throw ArgumentError.value(maxBytes, 'maxBytes', 'لازم يكون أكبر من صفر');
  }
  final groups = <List<int>>[];
  var current = <int>[];
  var currentBytes = 0;
  for (var i = 0; i < pageBytes.length; i++) {
    final size = pageBytes[i] < 0 ? 0 : pageBytes[i];
    if (current.isNotEmpty && currentBytes + size > maxBytes) {
      groups.add(current);
      current = <int>[];
      currentBytes = 0;
    }
    current.add(i);
    currentBytes += size;
  }
  if (current.isNotEmpty) groups.add(current);
  return groups;
}

/// Split plan at blank separator pages: the blank pages themselves are
/// dropped and every run of content pages becomes one file.
List<List<int>> splitGroupsAtBlank(int pageCount, Set<int> blankIndices) {
  final groups = <List<int>>[];
  var current = <int>[];
  for (var i = 0; i < pageCount; i++) {
    if (blankIndices.contains(i)) {
      if (current.isNotEmpty) {
        groups.add(current);
        current = <int>[];
      }
    } else {
      current.add(i);
    }
  }
  if (current.isNotEmpty) groups.add(current);
  return groups;
}

// ------------------------------------------------------------------- naming

final RegExp _invalidNameChars = RegExp(r'[/\\:*?"<>|\x00-\x1F]');

/// Makes [name] safe as a file name (no path separators / reserved
/// characters), collapsing whitespace and capping the length.
String sanitizeFileName(String name, {int maxLength = 60}) {
  var out = name.replaceAll(_invalidNameChars, ' ');
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  out = out.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  if (out.length > maxLength) {
    out = out.substring(0, maxLength).trim();
    final lastSpace = out.lastIndexOf(' ');
    if (lastSpace > maxLength ~/ 2) out = out.substring(0, lastSpace);
  }
  return out;
}

bool _isMeaningfulLine(String line) {
  final letters = line.runes
      .where(
        (r) =>
            (r >= 0x41 && r <= 0x5A) ||
            (r >= 0x61 && r <= 0x7A) ||
            (r >= 0x620 && r <= 0x64A),
      )
      .length;
  if (letters < 3) return false;
  // Page-number-only / date-only lines carry no title.
  if (RegExp(r'^(صفحة|page)\s*\d+$', caseSensitive: false).hasMatch(line)) {
    return false;
  }
  return true;
}

/// Suggests a file name from the first meaningful line of extracted
/// document [text] (title / heading). Returns [fallback] when the
/// document has no usable text line (e.g. a scanned image PDF).
String smartNameFromText(String text, {String fallback = 'مستند'}) {
  for (final raw in text.split('\n')) {
    final line = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.isEmpty || !_isMeaningfulLine(line)) continue;
    final name = sanitizeFileName(
      line.replaceAll(RegExp(r'[:：\-–—•·]+$'), ''),
    );
    if (name.length >= 3) return name;
  }
  return fallback;
}

/// Default scanner document name with date + time, e.g.
/// «مستند ممسوح 2026-12-19 18-36».
String smartScanName(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'مستند ممسوح ${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}-${two(now.minute)}';
}
