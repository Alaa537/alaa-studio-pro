/// نموذج مشروع التعديل غير الهدّام (JSON) — نقي تمامًا، بلا Flutter.
///
/// المشروع لا يلمس الملف الأصلي أبدًا: هو وصف فقط (مقاطع وألوان وتحويل
/// وعناصر وموسيقى وعلامات) يُحفظ تلقائيًا ويُترجم عند التصدير إلى أوامر
/// FFmpeg عبر `edit_compiler.dart`. كل الكلاسات ثابتة (immutable) ولها
/// `copyWith` و`toJson`/`fromJson`.
///
/// الإصدارات: الحالية [kEditSchemaVersion] = 2. النسخة 1 (قصّ واحد +
/// سرعة + فلتر + نصوص) تُهاجَر تلقائيًا في [EditProject.fromJson].
/// نسخة أحدث من المدعومة ترمي [FormatException] بدل تخمين معناها.
library;

import 'dart:math' as math;

const int kEditSchemaVersion = 2;

double _d(Object? v, double fallback) =>
    v is num ? v.toDouble() : fallback;
int _i(Object? v, int fallback) => v is num ? v.toInt() : fallback;
bool _b(Object? v, bool fallback) => v is bool ? v : fallback;
String _s(Object? v, String fallback) => v is String ? v : fallback;

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// فلتر لوني جاهز يُطبَّق بقوة 0..1 (تُستكمَل معاملاته خطيًا في المترجم).
enum EditFilterPreset {
  none('بدون فلتر'),
  bw('أبيض وأسود'),
  sepia('سيبيا'),
  negative('نيجاتيف'),
  vivid('حيوي'),
  warm('دافئ'),
  cool('بارد'),
  drama('دراما');

  const EditFilterPreset(this.label);
  final String label;
}

enum EditAspect {
  original('الأصلي', 0, 0),
  vertical9x16('9:16', 9, 16),
  square1x1('1:1', 1, 1),
  wide16x9('16:9', 16, 9),
  portrait4x5('4:5', 4, 5);

  const EditAspect(this.label, this.ratioW, this.ratioH);
  final String label;
  final int ratioW;
  final int ratioH;
}

/// كيف يُملأ إطار المقاس الجديد: قصّ الزائد أو خلفية ضبابية من الفيديو.
enum EditAspectMode {
  crop('قصّ'),
  blurPad('خلفية ضبابية');

  const EditAspectMode(this.label);
  final String label;
}

enum EditElementKind { text, sticker, shape, logo }

/// حركة دخول/خروج العنصر (تُقرَّب في المعاينة وتُنفَّذ في التصدير).
enum EditElementAnim {
  none('بدون'),
  fade('تلاشي'),
  slideUp('انزلاق لأعلى'),
  zoom('تكبير'),
  pop('نبضة');

  const EditElementAnim(this.label);
  final String label;
}

/// مقطع واحد من المصدر على خط الإخراج، بكل إعداداته الخاصة.
class EditClip {
  const EditClip({
    required this.id,
    required this.sourceStartSec,
    required this.sourceEndSec,
    this.speed = 1,
    this.reversed = false,
    this.freezeSec = 0,
    this.volume = 1,
    this.muted = false,
    this.fadeInSec = 0,
    this.fadeOutSec = 0,
    this.keepPitch = true,
  });

  final String id;
  final double sourceStartSec;
  final double sourceEndSec;

  /// 0.25..4
  final double speed;
  final bool reversed;

  /// ثواني تجميد لآخر إطار تُضاف بعد نهاية المقطع (0 = بدون).
  final double freezeSec;
  final double volume;
  final bool muted;
  final double fadeInSec;
  final double fadeOutSec;

  /// الحفاظ على طبقة الصوت عند تغيير السرعة (atempo) أو تغييرها معها.
  final bool keepPitch;

  double get sourceDurationSec =>
      math.max(0, sourceEndSec - sourceStartSec);
  double get outputDurationSec =>
      sourceDurationSec / speed.clamp(0.25, 4) + freezeSec;

  EditClip copyWith({
    double? sourceStartSec,
    double? sourceEndSec,
    double? speed,
    bool? reversed,
    double? freezeSec,
    double? volume,
    bool? muted,
    double? fadeInSec,
    double? fadeOutSec,
    bool? keepPitch,
  }) => EditClip(
    id: id,
    sourceStartSec: sourceStartSec ?? this.sourceStartSec,
    sourceEndSec: sourceEndSec ?? this.sourceEndSec,
    speed: speed ?? this.speed,
    reversed: reversed ?? this.reversed,
    freezeSec: freezeSec ?? this.freezeSec,
    volume: volume ?? this.volume,
    muted: muted ?? this.muted,
    fadeInSec: fadeInSec ?? this.fadeInSec,
    fadeOutSec: fadeOutSec ?? this.fadeOutSec,
    keepPitch: keepPitch ?? this.keepPitch,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'start': sourceStartSec,
    'end': sourceEndSec,
    'speed': speed,
    'reversed': reversed,
    'freeze': freezeSec,
    'volume': volume,
    'muted': muted,
    'fadeIn': fadeInSec,
    'fadeOut': fadeOutSec,
    'keepPitch': keepPitch,
  };

  factory EditClip.fromJson(Map<String, dynamic> j) => EditClip(
    id: _s(j['id'], 'clip'),
    sourceStartSec: _d(j['start'], 0),
    sourceEndSec: _d(j['end'], 0),
    speed: _d(j['speed'], 1).clamp(0.25, 4).toDouble(),
    reversed: _b(j['reversed'], false),
    freezeSec: math.max(0, _d(j['freeze'], 0)),
    volume: _d(j['volume'], 1).clamp(0, 2).toDouble(),
    muted: _b(j['muted'], false),
    fadeInSec: math.max(0, _d(j['fadeIn'], 0)),
    fadeOutSec: math.max(0, _d(j['fadeOut'], 0)),
    keepPitch: _b(j['keepPitch'], true),
  );
}

/// إعدادات الألوان العامة للمشروع كله.
class EditColor {
  const EditColor({
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.warmth = 0,
    this.sharpness = 0,
    this.preset = EditFilterPreset.none,
    this.presetStrength = 1,
    this.autoEnhance = false,
  });

  final double brightness; // -0.5..0.5
  final double contrast; // 0.5..1.5
  final double saturation; // 0..2
  final double warmth; // -1 بارد .. 1 دافئ
  final double sharpness; // 0..1
  final EditFilterPreset preset;
  final double presetStrength; // 0..1
  final bool autoEnhance;

  bool get isIdentity =>
      brightness == 0 &&
      contrast == 1 &&
      saturation == 1 &&
      warmth == 0 &&
      sharpness == 0 &&
      preset == EditFilterPreset.none &&
      !autoEnhance;

  EditColor copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? warmth,
    double? sharpness,
    EditFilterPreset? preset,
    double? presetStrength,
    bool? autoEnhance,
  }) => EditColor(
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    warmth: warmth ?? this.warmth,
    sharpness: sharpness ?? this.sharpness,
    preset: preset ?? this.preset,
    presetStrength: presetStrength ?? this.presetStrength,
    autoEnhance: autoEnhance ?? this.autoEnhance,
  );

  Map<String, Object?> toJson() => {
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'warmth': warmth,
    'sharpness': sharpness,
    'preset': preset.name,
    'presetStrength': presetStrength,
    'autoEnhance': autoEnhance,
  };

  factory EditColor.fromJson(Map<String, dynamic> j) => EditColor(
    brightness: _d(j['brightness'], 0).clamp(-0.5, 0.5).toDouble(),
    contrast: _d(j['contrast'], 1).clamp(0.5, 1.5).toDouble(),
    saturation: _d(j['saturation'], 1).clamp(0, 2).toDouble(),
    warmth: _d(j['warmth'], 0).clamp(-1, 1).toDouble(),
    sharpness: _d(j['sharpness'], 0).clamp(0, 1).toDouble(),
    preset: _enum(EditFilterPreset.values, j['preset'],
        EditFilterPreset.none),
    presetStrength: _d(j['presetStrength'], 1).clamp(0, 1).toDouble(),
    autoEnhance: _b(j['autoEnhance'], false),
  );
}

/// التحويل الهندسي العام: تدوير/قلب/اقتصاص/مقاس سوشيال.
class EditTransform {
  const EditTransform({
    this.rotationDeg = 0,
    this.flipH = false,
    this.flipV = false,
    this.cropLeft = 0,
    this.cropRight = 0,
    this.cropTop = 0,
    this.cropBottom = 0,
    this.aspect = EditAspect.original,
    this.aspectMode = EditAspectMode.crop,
  });

  /// 0 أو 90 أو 180 أو 270 (باتجاه عقارب الساعة).
  final int rotationDeg;
  final bool flipH;
  final bool flipV;

  /// كسور 0..0.45 من كل جهة.
  final double cropLeft;
  final double cropRight;
  final double cropTop;
  final double cropBottom;
  final EditAspect aspect;
  final EditAspectMode aspectMode;

  bool get isIdentity =>
      rotationDeg % 360 == 0 &&
      !flipH &&
      !flipV &&
      cropLeft == 0 &&
      cropRight == 0 &&
      cropTop == 0 &&
      cropBottom == 0 &&
      aspect == EditAspect.original;

  EditTransform copyWith({
    int? rotationDeg,
    bool? flipH,
    bool? flipV,
    double? cropLeft,
    double? cropRight,
    double? cropTop,
    double? cropBottom,
    EditAspect? aspect,
    EditAspectMode? aspectMode,
  }) => EditTransform(
    rotationDeg: rotationDeg ?? this.rotationDeg,
    flipH: flipH ?? this.flipH,
    flipV: flipV ?? this.flipV,
    cropLeft: cropLeft ?? this.cropLeft,
    cropRight: cropRight ?? this.cropRight,
    cropTop: cropTop ?? this.cropTop,
    cropBottom: cropBottom ?? this.cropBottom,
    aspect: aspect ?? this.aspect,
    aspectMode: aspectMode ?? this.aspectMode,
  );

  Map<String, Object?> toJson() => {
    'rotationDeg': rotationDeg,
    'flipH': flipH,
    'flipV': flipV,
    'cropLeft': cropLeft,
    'cropRight': cropRight,
    'cropTop': cropTop,
    'cropBottom': cropBottom,
    'aspect': aspect.name,
    'aspectMode': aspectMode.name,
  };

  factory EditTransform.fromJson(Map<String, dynamic> j) => EditTransform(
    rotationDeg: ((_i(j['rotationDeg'], 0) % 360) + 360) % 360,
    flipH: _b(j['flipH'], false),
    flipV: _b(j['flipV'], false),
    cropLeft: _d(j['cropLeft'], 0).clamp(0, 0.45).toDouble(),
    cropRight: _d(j['cropRight'], 0).clamp(0, 0.45).toDouble(),
    cropTop: _d(j['cropTop'], 0).clamp(0, 0.45).toDouble(),
    cropBottom: _d(j['cropBottom'], 0).clamp(0, 0.45).toDouble(),
    aspect: _enum(EditAspect.values, j['aspect'], EditAspect.original),
    aspectMode:
        _enum(EditAspectMode.values, j['aspectMode'], EditAspectMode.crop),
  );
}
