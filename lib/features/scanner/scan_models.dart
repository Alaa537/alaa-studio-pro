/// Scanner data model + draft JSON format (v5 part 3).
///
/// Draft format (for the drafts center): one folder per draft at
/// `<appDocuments>/AlaaStudioPro/Drafts/scanner/<draftId>/` containing
/// `draft.json` (this schema, `version: 1`) and `pages/<pageId>.jpg`
/// (the original captured/imported page images, untouched). Page edits
/// (crop fractions, rotation, mode) live only in the JSON, so a draft
/// can be resumed exactly where the user left it. See
/// scan_draft_store.dart for the reader/writer.
library;

import 'dart:convert';

/// Per-page enhancement mode.
enum ScanMode { original, document, gray, bw }

extension ScanModeX on ScanMode {
  String get label => switch (this) {
    ScanMode.original => 'أصلي',
    ScanMode.document => 'مستند',
    ScanMode.gray => 'رمادي',
    ScanMode.bw => 'أبيض وأسود',
  };

  String get hint => switch (this) {
    ScanMode.original => 'الصورة زي ما هي من غير معالجة',
    ScanMode.document => 'ألوان أوضح وخلفية أنضف للمستندات',
    ScanMode.gray => 'درجات رمادي، حجم أصغر',
    ScanMode.bw => 'أبيض وأسود صريح، أصغر حجم للطباعة',
  };
}

/// Output page size for the scanned PDF.
enum ScanPageSize { a4, fit }

extension ScanPageSizeX on ScanPageSize {
  String get label => switch (this) {
    ScanPageSize.a4 => 'A4',
    ScanPageSize.fit => 'ملاءمة الصورة',
  };
}

/// One scanned page: an image file inside the draft folder plus its
/// non-destructive edits. Crop fractions are in the ROTATED page space
/// (rotation is applied first, then the crop), each 0..1 from the
/// top-left, with right > left and bottom > top.
class ScanPageData {
  const ScanPageData({
    required this.id,
    required this.fileName,
    this.cropLeft = 0,
    this.cropTop = 0,
    this.cropRight = 1,
    this.cropBottom = 1,
    this.rotationTurns = 0,
    this.mode = ScanMode.document,
  });

  final String id;

  /// File name inside `<draft>/pages/` (never an absolute path, so the
  /// draft folder can move).
  final String fileName;
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;

  /// Quarter turns clockwise, 0..3.
  final int rotationTurns;
  final ScanMode mode;

  bool get isCropped =>
      cropLeft > 0.001 || cropTop > 0.001 || cropRight < 0.999 || cropBottom < 0.999;

  ScanPageData copyWith({
    double? cropLeft,
    double? cropTop,
    double? cropRight,
    double? cropBottom,
    int? rotationTurns,
    ScanMode? mode,
  }) {
    var l = (cropLeft ?? this.cropLeft).clamp(0.0, 0.95);
    var t = (cropTop ?? this.cropTop).clamp(0.0, 0.95);
    var r = (cropRight ?? this.cropRight).clamp(0.05, 1.0);
    var b = (cropBottom ?? this.cropBottom).clamp(0.05, 1.0);
    if (r - l < 0.05) r = (l + 0.05).clamp(0.0, 1.0);
    if (b - t < 0.05) b = (t + 0.05).clamp(0.0, 1.0);
    if (r - l < 0.05) l = r - 0.05;
    if (b - t < 0.05) t = b - 0.05;
    return ScanPageData(
      id: id,
      fileName: fileName,
      cropLeft: l,
      cropTop: t,
      cropRight: r,
      cropBottom: b,
      rotationTurns: (rotationTurns ?? this.rotationTurns) % 4,
      mode: mode ?? this.mode,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'file': fileName,
    'crop': [cropLeft, cropTop, cropRight, cropBottom],
    'rotation': rotationTurns,
    'mode': mode.name,
  };

  factory ScanPageData.fromJson(Map<String, dynamic> json) {
    final crop = (json['crop'] as List?) ?? const [0, 0, 1, 1];
    double at(int i, double fallback) =>
        i < crop.length && crop[i] is num
            ? (crop[i] as num).toDouble()
            : fallback;
    return ScanPageData(
      id: json['id'] as String? ?? '',
      fileName: json['file'] as String? ?? '',
      cropLeft: at(0, 0),
      cropTop: at(1, 0),
      cropRight: at(2, 1),
      cropBottom: at(3, 1),
      rotationTurns: (json['rotation'] as num?)?.toInt() ?? 0,
      mode: ScanMode.values.firstWhere(
        (m) => m.name == json['mode'],
        orElse: () => ScanMode.document,
      ),
    );
  }
}

/// A resumable scanner draft: pages + output settings + title.
class ScanDraft {
  ScanDraft({
    required this.id,
    required this.title,
    required this.createdAtMs,
    required this.updatedAtMs,
    List<ScanPageData>? pages,
    this.pageSize = ScanPageSize.a4,
    this.marginPt = 24,
    this.qualityIndex = 1,
    this.exportedPath,
  }) : pages = pages ?? <ScanPageData>[];

  static const int schemaVersion = 1;

  final String id;
  String title;
  final int createdAtMs;
  int updatedAtMs;
  final List<ScanPageData> pages;
  ScanPageSize pageSize;

  /// Page margin in PDF points (A4 mode).
  double marginPt;

  /// 0 = متوسطة, 1 = عالية, 2 = قصوى (see scan_image_ops tiers).
  int qualityIndex;

  /// Last exported PDF path, if the draft was already turned into a
  /// PDF (the draft stays resumable so more pages can be added).
  String? exportedPath;

  Map<String, Object?> toJson() => {
    'version': schemaVersion,
    'kind': 'scanner',
    'id': id,
    'title': title,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
    'pageSize': pageSize.name,
    'marginPt': marginPt,
    'qualityIndex': qualityIndex,
    'exportedPath': exportedPath,
    'pages': [for (final p in pages) p.toJson()],
  };

  String encode() => jsonEncode(toJson());

  factory ScanDraft.fromJson(Map<String, dynamic> json) {
    final rawPages = (json['pages'] as List?) ?? const [];
    return ScanDraft(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'مستند ممسوح',
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      pages: [
        for (final p in rawPages)
          if (p is Map<String, dynamic>) ScanPageData.fromJson(p),
      ],
      pageSize: ScanPageSize.values.firstWhere(
        (s) => s.name == json['pageSize'],
        orElse: () => ScanPageSize.a4,
      ),
      marginPt: (json['marginPt'] as num?)?.toDouble() ?? 24,
      qualityIndex: (json['qualityIndex'] as num?)?.toInt() ?? 1,
      exportedPath: json['exportedPath'] as String?,
    );
  }

  factory ScanDraft.decode(String raw) =>
      ScanDraft.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
