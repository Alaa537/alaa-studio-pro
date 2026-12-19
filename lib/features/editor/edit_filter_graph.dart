/// بناء سلاسل فلاتر FFmpeg للمترجم — نقي وقابل للاختبار.
///
/// ملاحظات مهمة:
/// * النصوص لا تُرسم بـ drawtext أبدًا (العربي ينكسر فيه)؛ تصل هنا كصور
///   PNG شفافة مرسومة بـ Canvas/TextPainter وتُركَّب بـ overlay مع
///   `enable='between(t,...)'`.
/// * قوة الفلتر الجاهز تُستكمَل في معاملاته (مصفوفة ألوان/eq) بدل خلط
///   صورتين، فتبقى السلسلة خفيفة على الهاتف.
/// * كل المقاطع تُوحَّد (fps/format/sar/صوت 44.1k ستيريو) قبل concat.
library;

import 'dart:math' as math;

import 'edit_project_doc.dart';

/// تنسيق رقم لـ FFmpeg بلا أصفار زائدة.
String ffNum(double v) {
  var s = v.toStringAsFixed(4);
  if (s.contains('.')) {
    s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
  return (s.isEmpty || s == '-0') ? '0' : s;
}

/// سلسلة atempo لسرعة خارج 0.5..2 (حدّ الفلتر الواحد).
String atempoChain(double factor) {
  final parts = <String>[];
  var rest = factor.clamp(0.25, 4).toDouble();
  while (rest > 2.0) {
    parts.add('atempo=2');
    rest /= 2;
  }
  while (rest < 0.5) {
    parts.add('atempo=0.5');
    rest /= 0.5;
  }
  parts.add('atempo=${ffNum(rest)}');
  return parts.join(',');
}

/// سلسلة فيديو مقطع واحد: قصّ ثم عكس ثم سرعة ثم تجميد ثم تلاشي.
/// [label] اسم مخرج السلسلة مثل `v0`.
String clipVideoChain(EditClip clip, int fps, String label) {
  final outDur = clip.outputDurationSec;
  final filters = <String>[
    'trim=start=${ffNum(clip.sourceStartSec)}'
        ':end=${ffNum(clip.sourceEndSec)}',
    'setpts=PTS-STARTPTS',
    if (clip.reversed) 'reverse',
    if (clip.speed != 1) 'setpts=PTS/${ffNum(clip.speed)}',
    'fps=$fps',
    'scale=trunc(iw/2)*2:trunc(ih/2)*2',
    'setsar=1',
    'format=yuv420p',
    if (clip.freezeSec > 0)
      'tpad=stop_mode=clone:stop_duration=${ffNum(clip.freezeSec)}',
    if (clip.fadeInSec > 0)
      'fade=t=in:st=0:d=${ffNum(math.min(clip.fadeInSec, outDur))}',
    if (clip.fadeOutSec > 0)
      'fade=t=out:st=${ffNum(math.max(0, outDur - clip.fadeOutSec))}'
          ':d=${ffNum(math.min(clip.fadeOutSec, outDur))}',
  ];
  return '[0:v]${filters.join(',')}[$label]';
}

/// سلسلة صوت مقطع واحد (المصدر له صوت فعلًا).
String clipAudioChain(
  EditClip clip,
  String label, {
  required int sampleRate,
}) {
  final outDur = clip.outputDurationSec;
  final volume = clip.muted ? 0.0 : clip.volume;
  final filters = <String>[
    'atrim=start=${ffNum(clip.sourceStartSec)}'
        ':end=${ffNum(clip.sourceEndSec)}',
    'asetpts=PTS-STARTPTS',
    if (clip.reversed) 'areverse',
    if (clip.speed != 1 && clip.keepPitch) atempoChain(clip.speed),
    if (clip.speed != 1 && !clip.keepPitch)
      'asetrate=${(sampleRate * clip.speed).round()},aresample=$sampleRate',
    'volume=${ffNum(volume)}',
    if (clip.fadeInSec > 0)
      'afade=t=in:st=0:d=${ffNum(math.min(clip.fadeInSec, outDur))}',
    if (clip.fadeOutSec > 0)
      'afade=t=out:st=${ffNum(math.max(0, outDur - clip.fadeOutSec))}'
          ':d=${ffNum(math.min(clip.fadeOutSec, outDur))}',
    // توحيد الطول بدقة (يشمل ثواني التجميد صمتًا) حتى لا ينزاح concat.
    'apad',
    'atrim=0:${ffNum(outDur)}',
    'aresample=44100',
    'aformat=sample_fmts=fltp:channel_layouts=stereo',
  ];
  return '[0:a]${filters.join(',')}[$label]';
}

/// صمت مولَّد بطول المقطع (مصدر بلا صوت لكن توجد موسيقى تُخلط).
String silentClipChain(double durationSec, String label) =>
    'anullsrc=channel_layout=stereo:sample_rate=44100,'
    'atrim=0:${ffNum(durationSec)},asetpts=PTS-STARTPTS,'
    'aformat=sample_fmts=fltp:channel_layouts=stereo[$label]';

/// فلاتر الألوان: تحسين تلقائي تقريبي ثم فلتر جاهز بقوته ثم المنزلقات.
List<String> colorFilters(EditColor color) {
  final out = <String>[];
  if (color.autoEnhance) {
    // تقريب آمن بلا تحليل هيستوغرام: تباين/تشبع خفيف + حدة + تنقية.
    out.addAll([
      'hqdn3d=2:1.5:3:2.25',
      'eq=brightness=0.02:contrast=1.08:saturation=1.18',
      'unsharp=5:5:0.6:5:5:0',
    ]);
  }
  final s = color.presetStrength.clamp(0, 1).toDouble();
  if (s > 0) {
    switch (color.preset) {
      case EditFilterPreset.none:
        break;
      case EditFilterPreset.bw:
        out.add('hue=s=${ffNum(1 - s)}');
        out.add('eq=contrast=${ffNum(1 + 0.08 * s)}');
      case EditFilterPreset.sepia:
        // استكمال خطي بين مصفوفة الهوية ومصفوفة السيبيا.
        double m(double target, double identity) =>
            identity + (target - identity) * s;
        final rows = [
          [m(0.393, 1), m(0.769, 0), m(0.189, 0)],
          [m(0.349, 0), m(0.686, 1), m(0.168, 0)],
          [m(0.272, 0), m(0.534, 0), m(0.131, 1)],
        ];
        out.add(
          'colorchannelmixer='
          '${rows.map((r) => r.map(ffNum).join(':')).join(':0:')}:0',
        );
      case EditFilterPreset.negative:
        final keep = ffNum(1 - s);
        final inv = ffNum(s);
        out.add(
          "lutrgb=r='$keep*val+$inv*(255-val)'"
          ":g='$keep*val+$inv*(255-val)'"
          ":b='$keep*val+$inv*(255-val)'",
        );
      case EditFilterPreset.vivid:
        out.add(
          'eq=brightness=${ffNum(0.02 * s)}'
          ':contrast=${ffNum(1 + 0.12 * s)}'
          ':saturation=${ffNum(1 + 0.55 * s)}',
        );
      case EditFilterPreset.warm:
        out.add(
          'colorbalance=rs=${ffNum(0.12 * s)}:gs=${ffNum(0.02 * s)}'
          ':bs=${ffNum(-0.12 * s)}',
        );
        out.add(
          'eq=contrast=${ffNum(1 + 0.05 * s)}'
          ':saturation=${ffNum(1 + 0.15 * s)}',
        );
      case EditFilterPreset.cool:
        out.add(
          'colorbalance=rs=${ffNum(-0.1 * s)}:gs=${ffNum(0.02 * s)}'
          ':bs=${ffNum(0.14 * s)}',
        );
        out.add(
          'eq=brightness=${ffNum(0.01 * s)}'
          ':saturation=${ffNum(1 + 0.05 * s)}',
        );
      case EditFilterPreset.drama:
        out.add(
          'eq=brightness=${ffNum(-0.03 * s)}'
          ':contrast=${ffNum(1 + 0.35 * s)}'
          ':saturation=${ffNum(1 - 0.25 * s)}',
        );
        if (s > 0.05) out.add('vignette=angle=${ffNum(0.2 + 0.5 * s)}');
    }
  }
  if (color.brightness != 0 || color.contrast != 1 ||
      color.saturation != 1) {
    out.add(
      'eq=brightness=${ffNum(color.brightness)}'
      ':contrast=${ffNum(color.contrast)}'
      ':saturation=${ffNum(color.saturation)}',
    );
  }
  if (color.warmth != 0) {
    final w = color.warmth;
    out.add(
      'colorbalance=rs=${ffNum(0.15 * w)}:bs=${ffNum(-0.15 * w)}',
    );
  }
  if (color.sharpness > 0) {
    out.add('unsharp=5:5:${ffNum(1.2 * color.sharpness)}:5:5:0');
  }
  return out;
}

/// فلاتر التحويل البسيطة (تدوير/قلب/اقتصاص) — المقاس يُعالج منفصلًا
/// لأن الخلفية الضبابية تحتاج split.
List<String> transformFilters(EditTransform t) {
  final out = <String>[];
  switch (((t.rotationDeg % 360) + 360) % 360) {
    case 90:
      out.add('transpose=1');
    case 180:
      out.addAll(['hflip', 'vflip']);
    case 270:
      out.add('transpose=2');
  }
  if (t.flipH) out.add('hflip');
  if (t.flipV) out.add('vflip');
  if (t.cropLeft > 0 || t.cropRight > 0 || t.cropTop > 0 ||
      t.cropBottom > 0) {
    final wFrac = 1 - t.cropLeft - t.cropRight;
    final hFrac = 1 - t.cropTop - t.cropBottom;
    out.add(
      "crop=w='trunc(iw*${ffNum(wFrac)}/2)*2'"
      ":h='trunc(ih*${ffNum(hFrac)}/2)*2'"
      ":x='iw*${ffNum(t.cropLeft)}':y='ih*${ffNum(t.cropTop)}'",
    );
  }
  return out;
}

/// تهريب مسار لفلتر subtitles (داخل سلسلة الفلاتر).
String escapeFilterPath(String path) => path
    .replaceAll('\\', '\\\\')
    .replaceAll(':', '\\:')
    .replaceAll("'", "\\'")
    .replaceAll('[', '\\[')
    .replaceAll(']', '\\]')
    .replaceAll(',', '\\,')
    .replaceAll(';', '\\;');
