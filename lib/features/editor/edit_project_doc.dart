/// جذر مشروع التعديل: يجمع المقاطع والألوان والتحويل والعناصر والموسيقى
/// والعلامات، مع JSON بهجرة من النسخة 1، وخريطة خط الإخراج التي تستخدمها
/// المعاينة التقريبية (زمن إخراج ← مقطع + زمن مصدر).
library;

import 'dart:convert';
import 'dart:math' as math;

import 'edit_element_models.dart';
import 'edit_project.dart';

export 'edit_element_models.dart';
export 'edit_project.dart';

/// موضع على خط الإخراج مترجمًا إلى المصدر، للمعاينة.
class EditPlayheadMap {
  const EditPlayheadMap({
    required this.clipIndex,
    required this.clip,
    required this.sourceSec,
    required this.inFreeze,
  });
  final int clipIndex;
  final EditClip clip;
  final double sourceSec;

  /// داخل ثواني التجميد المضافة بعد المقطع (الصورة ثابتة).
  final bool inFreeze;
}

class EditProject {
  const EditProject({
    required this.id,
    required this.sourcePath,
    required this.sourceDurationSec,
    this.sourceWidth = 0,
    this.sourceHeight = 0,
    this.hasAudio = true,
    required this.clips,
    this.color = const EditColor(),
    this.transform = const EditTransform(),
    this.elements = const [],
    this.music,
    this.audio = const EditAudioSettings(),
    this.markers = const [],
    this.captionsPath,
    this.burnCaptions = false,
    this.createdAtMs = 0,
    this.updatedAtMs = 0,
  });

  final String id;
  final String sourcePath;
  final double sourceDurationSec;
  final int sourceWidth;
  final int sourceHeight;
  final bool hasAudio;
  final List<EditClip> clips;
  final EditColor color;
  final EditTransform transform;
  final List<EditElement> elements;
  final EditMusic? music;
  final EditAudioSettings audio;
  final List<EditMarker> markers;

  /// ملف ترجمة SRT اختياري يُحرق في الصورة عند التصدير (إن دعمته النسخة).
  final String? captionsPath;
  final bool burnCaptions;
  final int createdAtMs;
  final int updatedAtMs;

  /// مشروع جديد: مقطع واحد بكامل المصدر.
  factory EditProject.fresh({
    required String sourcePath,
    required double sourceDurationSec,
    int sourceWidth = 0,
    int sourceHeight = 0,
    bool hasAudio = true,
    int nowMs = 0,
  }) => EditProject(
    id: 'proj_$nowMs',
    sourcePath: sourcePath,
    sourceDurationSec: sourceDurationSec,
    sourceWidth: sourceWidth,
    sourceHeight: sourceHeight,
    hasAudio: hasAudio,
    clips: [
      EditClip(
        id: 'clip_0',
        sourceStartSec: 0,
        sourceEndSec: sourceDurationSec,
      ),
    ],
    createdAtMs: nowMs,
    updatedAtMs: nowMs,
  );

  double get outputDurationSec =>
      clips.fold(0.0, (sum, c) => sum + c.outputDurationSec);

  /// بداية كل مقطع على خط الإخراج.
  List<double> get clipOffsets {
    final out = <double>[];
    var acc = 0.0;
    for (final c in clips) {
      out.add(acc);
      acc += c.outputDurationSec;
    }
    return out;
  }

  int clipIndexById(String id) => clips.indexWhere((c) => c.id == id);

  /// يترجم زمن إخراج إلى (مقطع، زمن مصدر) مع مراعاة السرعة والعكس
  /// والتجميد. خارج النطاق يُثبَّت على أقرب طرف.
  EditPlayheadMap mapOutput(double outputSec) {
    if (clips.isEmpty) {
      throw StateError('مشروع بدون مقاطع');
    }
    var acc = 0.0;
    for (var i = 0; i < clips.length; i++) {
      final clip = clips[i];
      final dur = clip.outputDurationSec;
      final isLast = i == clips.length - 1;
      if (outputSec < acc + dur || isLast) {
        final local = (outputSec - acc).clamp(0.0, dur).toDouble();
        final moving = clip.sourceDurationSec / clip.speed;
        if (local >= moving && clip.freezeSec > 0) {
          return EditPlayheadMap(
            clipIndex: i,
            clip: clip,
            sourceSec:
                clip.reversed ? clip.sourceStartSec : clip.sourceEndSec,
            inFreeze: true,
          );
        }
        final progressed = local * clip.speed;
        final source = clip.reversed
            ? clip.sourceEndSec - progressed
            : clip.sourceStartSec + progressed;
        return EditPlayheadMap(
          clipIndex: i,
          clip: clip,
          sourceSec: source
              .clamp(clip.sourceStartSec, clip.sourceEndSec)
              .toDouble(),
          inFreeze: false,
        );
      }
      acc += dur;
    }
    throw StateError('لا يمكن الوصول هنا');
  }

  /// هل المشروع بلا أي تعديل فعلي؟ (لإخفاء سؤال «كمّل التعديل؟»)
  bool get isPristine =>
      clips.length == 1 &&
      clips.first.sourceStartSec == 0 &&
      (clips.first.sourceEndSec - sourceDurationSec).abs() < 0.05 &&
      clips.first.speed == 1 &&
      !clips.first.reversed &&
      clips.first.freezeSec == 0 &&
      clips.first.volume == 1 &&
      !clips.first.muted &&
      color.isIdentity &&
      transform.isIdentity &&
      elements.isEmpty &&
      music == null &&
      markers.isEmpty &&
      !audio.normalize &&
      !audio.removeSilence &&
      !burnCaptions;

  EditProject copyWith({
    String? sourcePath,
    List<EditClip>? clips,
    EditColor? color,
    EditTransform? transform,
    List<EditElement>? elements,
    EditMusic? music,
    bool clearMusic = false,
    EditAudioSettings? audio,
    List<EditMarker>? markers,
    String? captionsPath,
    bool clearCaptions = false,
    bool? burnCaptions,
    int? updatedAtMs,
    double? sourceDurationSec,
    int? sourceWidth,
    int? sourceHeight,
    bool? hasAudio,
  }) => EditProject(
    id: id,
    sourcePath: sourcePath ?? this.sourcePath,
    sourceDurationSec: sourceDurationSec ?? this.sourceDurationSec,
    sourceWidth: sourceWidth ?? this.sourceWidth,
    sourceHeight: sourceHeight ?? this.sourceHeight,
    hasAudio: hasAudio ?? this.hasAudio,
    clips: clips ?? this.clips,
    color: color ?? this.color,
    transform: transform ?? this.transform,
    elements: elements ?? this.elements,
    music: clearMusic ? null : (music ?? this.music),
    audio: audio ?? this.audio,
    markers: markers ?? this.markers,
    captionsPath: clearCaptions ? null : (captionsPath ?? this.captionsPath),
    burnCaptions: burnCaptions ?? this.burnCaptions,
    createdAtMs: createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );

  Map<String, Object?> toJson() => {
    'schemaVersion': kEditSchemaVersion,
    'id': id,
    'sourcePath': sourcePath,
    'sourceDurationSec': sourceDurationSec,
    'sourceWidth': sourceWidth,
    'sourceHeight': sourceHeight,
    'hasAudio': hasAudio,
    'clips': [for (final c in clips) c.toJson()],
    'color': color.toJson(),
    'transform': transform.toJson(),
    'elements': [for (final e in elements) e.toJson()],
    'music': music?.toJson(),
    'audio': audio.toJson(),
    'markers': [for (final m in markers) m.toJson()],
    'captionsPath': captionsPath,
    'burnCaptions': burnCaptions,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
  };

  String encode() => jsonEncode(toJson());

  static EditProject decode(String text) =>
      EditProject.fromJson(jsonDecode(text) as Map<String, dynamic>);

  factory EditProject.fromJson(Map<String, dynamic> j) {
    final version = j['schemaVersion'] is num
        ? (j['schemaVersion'] as num).toInt()
        : (j['version'] is num ? (j['version'] as num).toInt() : 1);
    if (version > kEditSchemaVersion) {
      throw FormatException(
        'نسخة مشروع أحدث ($version) من المدعومة ($kEditSchemaVersion)',
      );
    }
    if (version < 2) return _migrateV1(j);
    Map<String, dynamic> mapOf(Object? v) =>
        v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};
    List<Map<String, dynamic>> listOf(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map) e.cast<String, dynamic>(),
    ];
    final duration = (j['sourceDurationSec'] as num?)?.toDouble() ?? 0;
    var clips = [for (final c in listOf(j['clips'])) EditClip.fromJson(c)];
    if (clips.isEmpty) {
      clips = [
        EditClip(id: 'clip_0', sourceStartSec: 0, sourceEndSec: duration),
      ];
    }
    return EditProject(
      id: (j['id'] as String?) ?? 'proj',
      sourcePath: (j['sourcePath'] as String?) ?? '',
      sourceDurationSec: duration,
      sourceWidth: (j['sourceWidth'] as num?)?.toInt() ?? 0,
      sourceHeight: (j['sourceHeight'] as num?)?.toInt() ?? 0,
      hasAudio: j['hasAudio'] is bool ? j['hasAudio'] as bool : true,
      clips: clips,
      color: EditColor.fromJson(mapOf(j['color'])),
      transform: EditTransform.fromJson(mapOf(j['transform'])),
      elements: [
        for (final e in listOf(j['elements'])) EditElement.fromJson(e),
      ],
      music: j['music'] is Map
          ? EditMusic.fromJson(mapOf(j['music']))
          : null,
      audio: EditAudioSettings.fromJson(mapOf(j['audio'])),
      markers: [
        for (final m in listOf(j['markers'])) EditMarker.fromJson(m),
      ],
      captionsPath: j['captionsPath'] as String?,
      burnCaptions: j['burnCaptions'] == true,
      createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (j['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  /// النسخة 1 كانت: {version:1, source, duration, trimStart, trimEnd,
  /// speed, filter:'bw'|..., texts:[{text,start,end,x,y}]}.
  static EditProject _migrateV1(Map<String, dynamic> j) {
    double d(Object? v, double f) => v is num ? v.toDouble() : f;
    final duration = d(j['duration'] ?? j['sourceDurationSec'], 0);
    final start = d(j['trimStart'], 0).clamp(0, math.max(0, duration));
    final end = d(j['trimEnd'], duration).clamp(start, math.max(0, duration));
    final preset = EditFilterPreset.values.firstWhere(
      (p) => p.name == j['filter'],
      orElse: () => EditFilterPreset.none,
    );
    final texts = <EditElement>[];
    if (j['texts'] is List) {
      var i = 0;
      for (final t in j['texts'] as List) {
        if (t is! Map) continue;
        final m = t.cast<String, dynamic>();
        texts.add(
          EditElement(
            id: 'el_v1_$i',
            kind: EditElementKind.text,
            text: (m['text'] as String?) ?? '',
            startSec: d(m['start'], 0),
            endSec: d(m['end'], 3),
            x: d(m['x'], 0.5).clamp(0, 1).toDouble(),
            y: d(m['y'], 0.8).clamp(0, 1).toDouble(),
          ),
        );
        i++;
      }
    }
    return EditProject(
      id: (j['id'] as String?) ?? 'proj_v1',
      sourcePath: (j['source'] as String?) ??
          (j['sourcePath'] as String?) ??
          '',
      sourceDurationSec: duration,
      hasAudio: j['hasAudio'] is bool ? j['hasAudio'] as bool : true,
      clips: [
        EditClip(
          id: 'clip_0',
          sourceStartSec: start.toDouble(),
          sourceEndSec: end.toDouble(),
          speed: d(j['speed'], 1).clamp(0.25, 4).toDouble(),
        ),
      ],
      color: EditColor(preset: preset),
      elements: texts,
      createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (j['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}
