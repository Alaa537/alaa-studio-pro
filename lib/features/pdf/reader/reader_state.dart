import 'dart:convert';

/// Pure reader logic (no Flutter imports): per-file persisted state, the
/// page-image LRU cache, and Arabic-aware text search. Everything here is
/// unit-tested in test/reader_state_test.dart.

/// How pages are laid out. [spread] shows two pages side by side and is
/// meant for landscape; the reader falls back to [horizontal] in portrait.
enum ReaderMode { vertical, horizontal, spread }

/// Reading color themes applied to the page image via ColorFilter.
enum ReadingTheme { normal, night, sepia, gray }

/// Stable per-file key for shared_preferences. FNV-1a over path + size:
/// String.hashCode is not guaranteed stable across runs, this is.
String readerFileKey(String path, int sizeBytes) {
  var hash = 0x811c9dc5;
  final input = '$path|$sizeBytes';
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Everything remembered per file: last page, layout, theme, brightness
/// and bookmarks.
class ReaderFileState {
  const ReaderFileState({
    this.page = 0,
    this.mode = ReaderMode.horizontal,
    this.theme = ReadingTheme.normal,
    this.brightness = 1.0,
    this.bookmarks = const {},
  });

  /// Zero-based last-read page.
  final int page;
  final ReaderMode mode;
  final ReadingTheme theme;

  /// Internal brightness 0.25..1 (dim overlay, not system brightness).
  final double brightness;

  /// Zero-based bookmarked pages.
  final Set<int> bookmarks;

  ReaderFileState copyWith({
    int? page,
    ReaderMode? mode,
    ReadingTheme? theme,
    double? brightness,
    Set<int>? bookmarks,
  }) => ReaderFileState(
    page: page ?? this.page,
    mode: mode ?? this.mode,
    theme: theme ?? this.theme,
    brightness: brightness ?? this.brightness,
    bookmarks: bookmarks ?? this.bookmarks,
  );

  String encode() => jsonEncode({
    'page': page,
    'mode': mode.name,
    'theme': theme.name,
    'brightness': brightness,
    'bookmarks': bookmarks.toList()..sort(),
  });

  /// Tolerant decode: anything unexpected falls back to defaults.
  static ReaderFileState decode(String? raw) {
    if (raw == null || raw.isEmpty) return const ReaderFileState();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return ReaderFileState(
        page: (j['page'] as num?)?.toInt() ?? 0,
        mode: ReaderMode.values.firstWhere(
          (m) => m.name == j['mode'],
          orElse: () => ReaderMode.horizontal,
        ),
        theme: ReadingTheme.values.firstWhere(
          (t) => t.name == j['theme'],
          orElse: () => ReadingTheme.normal,
        ),
        brightness: ((j['brightness'] as num?)?.toDouble() ?? 1.0).clamp(
          0.25,
          1.0,
        ),
        bookmarks: {
          for (final b in j['bookmarks'] as List<dynamic>? ?? const [])
            (b as num).toInt(),
        },
      );
    } catch (_) {
      return const ReaderFileState();
    }
  }
}

/// Small LRU cache for rendered page images. [onEvict] lets the owner drop
/// decoded bitmaps (ImageCache eviction) when an entry falls out.
class LruCache<K, V> {
  LruCache(this.capacity, {this.onEvict});

  final int capacity;
  final void Function(K key, V value)? onEvict;
  final Map<K, V> _entries = {}; // insertion order = recency

  int get length => _entries.length;
  bool contains(K key) => _entries.containsKey(key);
  List<K> get keysOldestFirst => _entries.keys.toList();

  V? get(K key) {
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value; // mark most-recently used
    return value;
  }

  /// Peeks without touching recency (for build methods).
  V? peek(K key) => _entries[key];

  void put(K key, V value) {
    _entries.remove(key);
    _entries[key] = value;
    while (_entries.length > capacity) {
      final oldest = _entries.keys.first;
      final evicted = _entries.remove(oldest) as V;
      onEvict?.call(oldest, evicted);
    }
  }

  void clear() {
    if (onEvict != null) {
      _entries.forEach((k, v) => onEvict!(k, v));
    }
    _entries.clear();
  }
}

// ---------------------------------------------------------------------------
// Arabic-aware search.
// ---------------------------------------------------------------------------

/// Normalizes text for search matching: strips harakat/tatweel, unifies
/// alef forms, teh marbuta/heh, alef maksura/yeh, and Arabic-Indic digits,
/// then lowercases Latin. Applied to both query and page text.
String normalizeForSearch(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    // Harakat, superscript alef, tatweel.
    if ((rune >= 0x064B && rune <= 0x0652) ||
        rune == 0x0670 ||
        rune == 0x0640) {
      continue;
    }
    final mapped = switch (rune) {
      0x0622 || 0x0623 || 0x0625 || 0x0671 => 0x0627, // آ أ إ ٱ -> ا
      0x0629 => 0x0647, // ة -> ه
      0x0649 => 0x064A, // ى -> ي
      0x0624 => 0x0648, // ؤ -> و
      0x0626 => 0x064A, // ئ -> ي
      _ when rune >= 0x0660 && rune <= 0x0669 => 0x30 + (rune - 0x0660),
      _ when rune >= 0x06F0 && rune <= 0x06F9 => 0x30 + (rune - 0x06F0),
      _ => rune,
    };
    buffer.writeCharCode(mapped);
  }
  return buffer.toString().toLowerCase();
}

/// One search match: page + a readable snippet around the match.
class SearchHit {
  const SearchHit({
    required this.page,
    required this.snippet,
    this.rectNorm,
  });

  /// Zero-based page index.
  final int page;
  final String snippet;

  /// Highlight rectangle in display-normalized coords (l, t, r, b), when
  /// the extractor provided line bounds.
  final (double, double, double, double)? rectNorm;
}

/// Finds [query] in per-page extracted [pageTexts]. Matching is done on
/// normalized text; snippets come from the original. Note: normalization
/// can change string length (diacritics removed), so snippet offsets are
/// approximate — good enough for a preview line.
List<SearchHit> findHits(
  List<String> pageTexts,
  String query, {
  int maxHits = 200,
}) {
  final needle = normalizeForSearch(query.trim());
  if (needle.isEmpty) return const [];
  final hits = <SearchHit>[];
  for (var page = 0; page < pageTexts.length; page++) {
    final original = pageTexts[page];
    final haystack = normalizeForSearch(original);
    var from = 0;
    while (true) {
      final at = haystack.indexOf(needle, from);
      if (at < 0) break;
      final start = (at - 40).clamp(0, original.length);
      final end = (at + needle.length + 40).clamp(0, original.length);
      final snippet = original
          .substring(start, end)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      hits.add(SearchHit(page: page, snippet: snippet));
      if (hits.length >= maxHits) return hits;
      from = at + needle.length;
    }
  }
  return hits;
}

/// True when extraction produced (almost) no text — a scanned/image PDF
/// where search cannot work without OCR.
bool looksScanned(List<String> pageTexts) {
  var chars = 0;
  for (final t in pageTexts) {
    chars += t.trim().length;
    if (chars > 40) return false;
  }
  return true;
}
