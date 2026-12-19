/// نماذج العناصر فوق الفيديو والموسيقى والعلامات وإعدادات الصوت العامة.
/// نقي (بلا Flutter) — الألوان أعداد ARGB حتى يبقى النموذج قابلًا للاختبار
/// دون واجهة، وتحوّلها الواجهة/المرسّم إلى `Color` عند الحاجة.
library;

import 'dart:math' as math;

import 'edit_project.dart';

double _d(Object? v, double f) => v is num ? v.toDouble() : f;
bool _b(Object? v, bool f) => v is bool ? v : f;
String _s(Object? v, String f) => v is String ? v : f;

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// عنصر مرئي فوق الفيديو: نص أو ملصق أو شكل أو لوجو من المعرض.
/// الأزمنة على خط **الإخراج** (بعد القص والسرعة)، والموضع كسر من
/// عرض/ارتفاع الإطار (مركز العنصر)، والحجم كسر من عرض الإطار.
class EditElement {
  const EditElement({
    required this.id,
    required this.kind,
    this.text = '',
    this.stickerId = '',
    this.imagePath,
    required this.startSec,
    required this.endSec,
    this.x = 0.5,
    this.y = 0.8,
    this.scale = 0.5,
    this.rotationDeg = 0,
    this.colorArgb = 0xFFFFFFFF,
    this.backgroundArgb,
    this.opacity = 1,
    this.bold = true,
    this.animIn = EditElementAnim.fade,
    this.animOut = EditElementAnim.fade,
    this.animSec = 0.4,
  });

  final String id;
  final EditElementKind kind;

  /// للنص: المحتوى (عربي/إنجليزي). للملصق الإيموجي: الحرف نفسه.
  final String text;

  /// للملصق/الشكل: معرّف من كتالوج `edit_stickers.dart`.
  final String stickerId;

  /// للوجو: مسار الصورة من المعرض.
  final String? imagePath;
  final double startSec;
  final double endSec;
  final double x;
  final double y;

  /// عرض العنصر ككسر من عرض الإطار (0.05..1).
  final double scale;
  final double rotationDeg;
  final int colorArgb;
  final int? backgroundArgb;
  final double opacity;
  final bool bold;
  final EditElementAnim animIn;
  final EditElementAnim animOut;
  final double animSec;

  bool isVisibleAt(double outputSec) =>
      outputSec >= startSec && outputSec <= endSec;

  EditElement copyWith({
    String? text,
    String? stickerId,
    String? imagePath,
    double? startSec,
    double? endSec,
    double? x,
    double? y,
    double? scale,
    double? rotationDeg,
    int? colorArgb,
    int? backgroundArgb,
    bool clearBackground = false,
    double? opacity,
    bool? bold,
    EditElementAnim? animIn,
    EditElementAnim? animOut,
    double? animSec,
  }) => EditElement(
    id: id,
    kind: kind,
    text: text ?? this.text,
    stickerId: stickerId ?? this.stickerId,
    imagePath: imagePath ?? this.imagePath,
    startSec: startSec ?? this.startSec,
    endSec: endSec ?? this.endSec,
    x: x ?? this.x,
    y: y ?? this.y,
    scale: scale ?? this.scale,
    rotationDeg: rotationDeg ?? this.rotationDeg,
    colorArgb: colorArgb ?? this.colorArgb,
    backgroundArgb:
        clearBackground ? null : (backgroundArgb ?? this.backgroundArgb),
    opacity: opacity ?? this.opacity,
    bold: bold ?? this.bold,
    animIn: animIn ?? this.animIn,
    animOut: animOut ?? this.animOut,
    animSec: animSec ?? this.animSec,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'text': text,
    'stickerId': stickerId,
    'imagePath': imagePath,
    'start': startSec,
    'end': endSec,
    'x': x,
    'y': y,
    'scale': scale,
    'rotationDeg': rotationDeg,
    'colorArgb': colorArgb,
    'backgroundArgb': backgroundArgb,
    'opacity': opacity,
    'bold': bold,
    'animIn': animIn.name,
    'animOut': animOut.name,
    'animSec': animSec,
  };

  factory EditElement.fromJson(Map<String, dynamic> j) => EditElement(
    id: _s(j['id'], 'el'),
    kind: _enum(EditElementKind.values, j['kind'], EditElementKind.text),
    text: _s(j['text'], ''),
    stickerId: _s(j['stickerId'], ''),
    imagePath: j['imagePath'] as String?,
    startSec: math.max(0, _d(j['start'], 0)),
    endSec: math.max(0, _d(j['end'], 0)),
    x: _d(j['x'], 0.5).clamp(0, 1).toDouble(),
    y: _d(j['y'], 0.8).clamp(0, 1).toDouble(),
    scale: _d(j['scale'], 0.5).clamp(0.05, 1).toDouble(),
    rotationDeg: _d(j['rotationDeg'], 0),
    colorArgb: j['colorArgb'] is num
        ? (j['colorArgb'] as num).toInt()
        : 0xFFFFFFFF,
    backgroundArgb: j['backgroundArgb'] is num
        ? (j['backgroundArgb'] as num).toInt()
        : null,
    opacity: _d(j['opacity'], 1).clamp(0, 1).toDouble(),
    bold: _b(j['bold'], true),
    animIn: _enum(EditElementAnim.values, j['animIn'], EditElementAnim.fade),
    animOut:
        _enum(EditElementAnim.values, j['animOut'], EditElementAnim.fade),
    animSec: _d(j['animSec'], 0.4).clamp(0, 2).toDouble(),
  );
}

/// موسيقى خارجية تُخلط فوق صوت المقاطع.
class EditMusic {
  const EditMusic({
    required this.path,
    this.volume = 0.6,
    this.startOffsetSec = 0,
    this.timelineStartSec = 0,
    this.loop = false,
    this.fadeInSec = 0,
    this.fadeOutSec = 0,
  });

  final String path;
  final double volume;

  /// من أين تبدأ داخل ملف الموسيقى نفسه.
  final double startOffsetSec;

  /// أين تبدأ على خط الإخراج.
  final double timelineStartSec;
  final bool loop;
  final double fadeInSec;
  final double fadeOutSec;

  EditMusic copyWith({
    String? path,
    double? volume,
    double? startOffsetSec,
    double? timelineStartSec,
    bool? loop,
    double? fadeInSec,
    double? fadeOutSec,
  }) => EditMusic(
    path: path ?? this.path,
    volume: volume ?? this.volume,
    startOffsetSec: startOffsetSec ?? this.startOffsetSec,
    timelineStartSec: timelineStartSec ?? this.timelineStartSec,
    loop: loop ?? this.loop,
    fadeInSec: fadeInSec ?? this.fadeInSec,
    fadeOutSec: fadeOutSec ?? this.fadeOutSec,
  );

  Map<String, Object?> toJson() => {
    'path': path,
    'volume': volume,
    'startOffset': startOffsetSec,
    'timelineStart': timelineStartSec,
    'loop': loop,
    'fadeIn': fadeInSec,
    'fadeOut': fadeOutSec,
  };

  factory EditMusic.fromJson(Map<String, dynamic> j) => EditMusic(
    path: _s(j['path'], ''),
    volume: _d(j['volume'], 0.6).clamp(0, 2).toDouble(),
    startOffsetSec: math.max(0, _d(j['startOffset'], 0)),
    timelineStartSec: math.max(0, _d(j['timelineStart'], 0)),
    loop: _b(j['loop'], false),
    fadeInSec: math.max(0, _d(j['fadeIn'], 0)),
    fadeOutSec: math.max(0, _d(j['fadeOut'], 0)),
  );
}

/// علامة على خط الإخراج (نقطة مرجعية للمونتاج، لا تظهر في الناتج).
class EditMarker {
  const EditMarker({required this.id, required this.atSec, this.label = ''});
  final String id;
  final double atSec;
  final String label;

  Map<String, Object?> toJson() => {'id': id, 'at': atSec, 'label': label};

  factory EditMarker.fromJson(Map<String, dynamic> j) => EditMarker(
    id: _s(j['id'], 'mark'),
    atSec: math.max(0, _d(j['at'], 0)),
    label: _s(j['label'], ''),
  );
}

/// إعدادات صوت عامة فوق إعدادات كل مقطع.
class EditAudioSettings {
  const EditAudioSettings({
    this.masterVolume = 1,
    this.masterMuted = false,
    this.normalize = false,
    this.removeSilence = false,
    this.silenceThresholdDb = -40,
    this.silenceMinSec = 0.6,
    this.fadeInSec = 0,
    this.fadeOutSec = 0,
  });

  final double masterVolume;
  final bool masterMuted;

  /// تطبيع مستوى الصوت (loudnorm) عند التصدير.
  final bool normalize;

  /// إزالة فترات الصمت: تُنفَّذ بمسح silencedetect قبل التصدير ثم قصّ
  /// المقاطع فعليًا (حتى لا ينفصل الصوت عن الصورة) — انظر edit_export.
  final bool removeSilence;
  final double silenceThresholdDb;
  final double silenceMinSec;
  final double fadeInSec;
  final double fadeOutSec;

  EditAudioSettings copyWith({
    double? masterVolume,
    bool? masterMuted,
    bool? normalize,
    bool? removeSilence,
    double? silenceThresholdDb,
    double? silenceMinSec,
    double? fadeInSec,
    double? fadeOutSec,
  }) => EditAudioSettings(
    masterVolume: masterVolume ?? this.masterVolume,
    masterMuted: masterMuted ?? this.masterMuted,
    normalize: normalize ?? this.normalize,
    removeSilence: removeSilence ?? this.removeSilence,
    silenceThresholdDb: silenceThresholdDb ?? this.silenceThresholdDb,
    silenceMinSec: silenceMinSec ?? this.silenceMinSec,
    fadeInSec: fadeInSec ?? this.fadeInSec,
    fadeOutSec: fadeOutSec ?? this.fadeOutSec,
  );

  Map<String, Object?> toJson() => {
    'masterVolume': masterVolume,
    'masterMuted': masterMuted,
    'normalize': normalize,
    'removeSilence': removeSilence,
    'silenceThresholdDb': silenceThresholdDb,
    'silenceMinSec': silenceMinSec,
    'fadeIn': fadeInSec,
    'fadeOut': fadeOutSec,
  };

  factory EditAudioSettings.fromJson(Map<String, dynamic> j) =>
      EditAudioSettings(
        masterVolume: _d(j['masterVolume'], 1).clamp(0, 2).toDouble(),
        masterMuted: _b(j['masterMuted'], false),
        normalize: _b(j['normalize'], false),
        removeSilence: _b(j['removeSilence'], false),
        silenceThresholdDb:
            _d(j['silenceThresholdDb'], -40).clamp(-60, -20).toDouble(),
        silenceMinSec: _d(j['silenceMinSec'], 0.6).clamp(0.2, 3).toDouble(),
        fadeInSec: math.max(0, _d(j['fadeIn'], 0)),
        fadeOutSec: math.max(0, _d(j['fadeOut'], 0)),
      );
}
