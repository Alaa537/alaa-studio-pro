import 'dart:convert';

/// Library collections / tags / favorites + batch rename (pure Dart).
///
/// Everything is keyed by absolute file PATH (the same key AppState
/// outputs and the library multi-select already use), so no OutputRecord
/// schema change is needed. [CollectionsState.renamePaths] keeps the
/// mapping correct when files are renamed through the library.

/// One user collection («شغل العميل»، «فيديوهات للرفع»…) with a color.
class LibraryCollection {
  const LibraryCollection({
    required this.id,
    required this.name,
    required this.colorArgb,
    required this.createdAtMs,
  });

  final String id;
  final String name;
  final int colorArgb;
  final int createdAtMs;

  LibraryCollection copyWith({String? name, int? colorArgb}) =>
      LibraryCollection(
        id: id,
        name: name ?? this.name,
        colorArgb: colorArgb ?? this.colorArgb,
        createdAtMs: createdAtMs,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'color': colorArgb,
    'at': createdAtMs,
  };

  static LibraryCollection? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || name is! String) return null;
    return LibraryCollection(
      id: id,
      name: name,
      colorArgb: (raw['color'] as num?)?.toInt() ?? kCollectionColors.first,
      createdAtMs: (raw['at'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Colors offered when creating a collection (ARGB).
const List<int> kCollectionColors = [
  0xFF7C4DFF,
  0xFF00B894,
  0xFFFF5E3A,
  0xFF1565FF,
  0xFFFF4D8D,
  0xFFF5A623,
  0xFF00D4FF,
  0xFFFF1744,
];

/// What the library list is filtered by.
class CollectionFilter {
  const CollectionFilter._(this.type, this.value);

  const CollectionFilter.all() : this._('all', null);
  const CollectionFilter.favorites() : this._('favorites', null);
  const CollectionFilter.collection(String id) : this._('collection', id);
  const CollectionFilter.tag(String tag) : this._('tag', tag);

  final String type; // all | favorites | collection | tag
  final String? value;

  bool get isAll => type == 'all';

  bool matches(CollectionsState state, String path) => switch (type) {
    'favorites' => state.favoritePaths.contains(path),
    'collection' => state.assignments[path]?.contains(value) ?? false,
    'tag' => state.tags[path]?.contains(value) ?? false,
    _ => true,
  };

  @override
  bool operator ==(Object other) =>
      other is CollectionFilter && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);
}

/// Immutable collections state; every mutation returns a new state.
class CollectionsState {
  const CollectionsState({
    this.collections = const [],
    this.assignments = const {},
    this.favoritePaths = const {},
    this.tags = const {},
  });

  final List<LibraryCollection> collections;

  /// path → collection ids.
  final Map<String, Set<String>> assignments;

  /// Favorite FILE paths (distinct from AppState.favorites = tool ids).
  final Set<String> favoritePaths;

  /// path → tags.
  final Map<String, Set<String>> tags;

  static const CollectionsState empty = CollectionsState();

  LibraryCollection? collectionById(String id) {
    for (final c in collections) {
      if (c.id == id) return c;
    }
    return null;
  }

  int countIn(String collectionId) =>
      assignments.values.where((ids) => ids.contains(collectionId)).length;

  List<String> get allTags {
    final set = <String>{for (final t in tags.values) ...t};
    return set.toList()..sort();
  }

  CollectionsState _copy({
    List<LibraryCollection>? collections,
    Map<String, Set<String>>? assignments,
    Set<String>? favoritePaths,
    Map<String, Set<String>>? tags,
  }) => CollectionsState(
    collections: collections ?? this.collections,
    assignments: assignments ?? this.assignments,
    favoritePaths: favoritePaths ?? this.favoritePaths,
    tags: tags ?? this.tags,
  );

  CollectionsState addCollection(LibraryCollection collection) =>
      _copy(collections: [...collections, collection]);

  CollectionsState renameCollection(String id, String name) => _copy(
    collections: [
      for (final c in collections) c.id == id ? c.copyWith(name: name) : c,
    ],
  );

  /// Deletes the collection; files themselves are never touched.
  CollectionsState deleteCollection(String id) {
    final next = <String, Set<String>>{};
    assignments.forEach((path, ids) {
      final kept = {...ids}..remove(id);
      if (kept.isNotEmpty) next[path] = kept;
    });
    return _copy(
      collections: collections.where((c) => c.id != id).toList(),
      assignments: next,
    );
  }

  CollectionsState toggleFavorite(String path) {
    final next = {...favoritePaths};
    if (!next.remove(path)) next.add(path);
    return _copy(favoritePaths: next);
  }

  /// Adds [paths] to every collection in [collectionIds] (multi-select).
  /// With [replace], each path ends up in exactly those collections.
  CollectionsState assign(
    Iterable<String> paths,
    Iterable<String> collectionIds, {
    bool replace = false,
  }) {
    final ids = collectionIds.toSet();
    final next = {
      for (final e in assignments.entries) e.key: {...e.value},
    };
    for (final path in paths) {
      final merged = replace ? {...ids} : {...?next[path], ...ids};
      if (merged.isEmpty) {
        next.remove(path);
      } else {
        next[path] = merged;
      }
    }
    return _copy(assignments: next);
  }

  CollectionsState setTags(String path, Iterable<String> newTags) {
    final clean = {
      for (final t in newTags)
        if (t.trim().isNotEmpty) t.trim(),
    };
    final next = {for (final e in tags.entries) e.key: {...e.value}};
    if (clean.isEmpty) {
      next.remove(path);
    } else {
      next[path] = clean;
    }
    return _copy(tags: next);
  }

  /// Re-keys everything after files moved/renamed (old path → new path).
  CollectionsState renamePaths(Map<String, String> oldToNew) {
    if (oldToNew.isEmpty) return this;
    String map(String path) => oldToNew[path] ?? path;
    return CollectionsState(
      collections: collections,
      assignments: {
        for (final e in assignments.entries) map(e.key): e.value,
      },
      favoritePaths: {for (final p in favoritePaths) map(p)},
      tags: {for (final e in tags.entries) map(e.key): e.value},
    );
  }

  /// Drops entries for files that no longer exist.
  CollectionsState pruneMissing(Set<String> existingPaths) {
    return CollectionsState(
      collections: collections,
      assignments: {
        for (final e in assignments.entries)
          if (existingPaths.contains(e.key)) e.key: e.value,
      },
      favoritePaths: favoritePaths.intersection(existingPaths),
      tags: {
        for (final e in tags.entries)
          if (existingPaths.contains(e.key)) e.key: e.value,
      },
    );
  }

  String encode() => jsonEncode({
    'v': 1,
    'collections': collections.map((c) => c.toJson()).toList(),
    'assignments': {
      for (final e in assignments.entries) e.key: e.value.toList(),
    },
    'favorites': favoritePaths.toList(),
    'tags': {for (final e in tags.entries) e.key: e.value.toList()},
  });

  /// Tolerant decode: corrupt/foreign JSON yields the empty state.
  static CollectionsState decode(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return empty;
      Map<String, Set<String>> sets(Object? v) {
        if (v is! Map) return {};
        return {
          for (final e in v.entries)
            if (e.value is List)
              '${e.key}': {for (final x in e.value as List) '$x'},
        };
      }

      return CollectionsState(
        collections: [
          for (final c in (j['collections'] as List? ?? const []))
            if (LibraryCollection.fromJson(c) != null)
              LibraryCollection.fromJson(c)!,
        ],
        assignments: sets(j['assignments']),
        favoritePaths: {
          for (final p in (j['favorites'] as List? ?? const [])) '$p',
        },
        tags: sets(j['tags']),
      );
    } catch (_) {
      return empty;
    }
  }
}

// ---------------------------------------------------------------------------
// Batch rename: pattern + number, e.g. «حلقة {n}» → حلقة 1.mp4, حلقة 2.mp4
// ---------------------------------------------------------------------------

class RenamePlan {
  const RenamePlan({
    required this.oldPath,
    required this.newName,
    required this.newPath,
  });

  final String oldPath;
  final String newName;
  final String newPath;

  bool get isNoop => oldPath == newPath;
}

String _dirOf(String path) {
  final slash = path.lastIndexOf(RegExp(r'[/\\]'));
  return slash < 0 ? '' : path.substring(0, slash + 1);
}

String _nameOf(String path) => path.split(RegExp(r'[/\\]')).last;

({String base, String ext}) _splitName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return (base: name, ext: '');
  return (base: name.substring(0, dot), ext: name.substring(dot));
}

String sanitizeFileName(String name) =>
    name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_').trim();

/// Plans a batch rename. Pattern placeholders: `{n}` number, `{name}`
/// original base name, `{ext}` extension with dot. When the pattern has
/// no `{n}`, ` {n}` is appended; when it has no `{ext}`, the original
/// extension is kept. Numbers start at [start], zero-padded to [padding]
/// digits. Collisions — against [existingNames] (names already in the
/// folder that are NOT being renamed) or within the batch — get a
/// ` (2)`, ` (3)`… suffix instead of overwriting anything.
List<RenamePlan> planBatchRename({
  required List<String> paths,
  required String pattern,
  int start = 1,
  int padding = 1,
  Set<String> existingNames = const {},
}) {
  final trimmed = pattern.trim().isEmpty ? '{name} {n}' : pattern.trim();
  final withNumber = trimmed.contains('{n}')
      ? trimmed
      : trimmed.contains('{ext}')
          ? trimmed.replaceFirst('{ext}', ' {n}{ext}')
          : '$trimmed {n}';
  final taken = {...existingNames};
  final plans = <RenamePlan>[];
  for (var i = 0; i < paths.length; i++) {
    final path = paths[i];
    final name = _nameOf(path);
    final parts = _splitName(name);
    final number = (start + i).toString().padLeft(padding.clamp(1, 6), '0');
    var newName = withNumber
        .replaceAll('{n}', number)
        .replaceAll('{name}', parts.base)
        .replaceAll('{ext}', parts.ext);
    if (!withNumber.contains('{ext}')) newName = '$newName${parts.ext}';
    newName = sanitizeFileName(newName);
    if (newName.isEmpty || newName == parts.ext) {
      newName = '${parts.base} $number${parts.ext}';
    }
    if (newName != name) {
      final candidate = _splitName(newName);
      var suffix = 2;
      var unique = newName;
      while (taken.contains(unique)) {
        unique = '${candidate.base} ($suffix)${candidate.ext}';
        suffix++;
      }
      newName = unique;
    }
    taken.add(newName);
    plans.add(
      RenamePlan(
        oldPath: path,
        newName: newName,
        newPath: '${_dirOf(path)}$newName',
      ),
    );
  }
  return plans;
}
