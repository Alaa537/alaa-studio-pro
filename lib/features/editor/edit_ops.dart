/// عمليات مونتاج نقية على المشروع: تقسيم/حذف ripple/تكرار/إعادة ترتيب/
/// قصّ، وإزالة نطاقات صامتة مكتشفة. كل عملية ترجع مشروعًا جديدًا ولا
/// تعدّل الأصلي، حتى يعمل التراجع/الإعادة بلقطات بسيطة.
library;

import 'dart:math' as math;

import 'edit_project_doc.dart';

/// أقل طول مقطع مصدر مسموح (ثانية) حتى لا تنهار العمليات.
const double kMinClipSec = 0.2;

int _seq = 0;
String newEditId(String prefix) =>
    '${prefix}_${DateTime.now().millisecondsSinceEpoch}_${_seq++}';

extension EditProjectOps on EditProject {
  EditProject replaceClip(EditClip clip) => copyWith(
    clips: [for (final c in clips) c.id == clip.id ? clip : c],
  );

  /// قصّ مقطع من طرفيه (مغناطيسية المقابض في الواجهة، والتثبيت هنا).
  EditProject trimClip(String clipId, double startSec, double endSec) {
    final i = clipIndexById(clipId);
    if (i < 0) return this;
    final start = startSec.clamp(0, math.max(0, sourceDurationSec));
    final end = endSec.clamp(
      start + kMinClipSec,
      math.max(start + kMinClipSec, sourceDurationSec),
    );
    return replaceClip(
      clips[i].copyWith(
        sourceStartSec: start.toDouble(),
        sourceEndSec: end.toDouble(),
      ),
    );
  }

  /// «قسّم هنا»: يقسم المقطع الواقع عند زمن الإخراج [outputSec] إلى
  /// مقطعين بنفس الإعدادات. داخل التجميد أو عند الحواف: بلا تغيير.
  EditProject splitAt(double outputSec) {
    if (clips.isEmpty) return this;
    final map = mapOutput(outputSec);
    if (map.inFreeze) return this;
    final clip = map.clip;
    final at = map.sourceSec;
    if (at - clip.sourceStartSec < kMinClipSec ||
        clip.sourceEndSec - at < kMinClipSec) {
      return this;
    }
    // عند العكس يبقى ترتيب الإخراج: النصف الأول إخراجيًا هو الأعلى مصدرًا.
    final first = clip.reversed
        ? clip.copyWith(sourceStartSec: at)
        : clip.copyWith(sourceEndSec: at, freezeSec: 0);
    final secondBase = clip.reversed
        ? clip.copyWith(sourceEndSec: at)
        : clip.copyWith(sourceStartSec: at);
    final second = EditClip(
      id: newEditId('clip'),
      sourceStartSec: secondBase.sourceStartSec,
      sourceEndSec: secondBase.sourceEndSec,
      speed: clip.speed,
      reversed: clip.reversed,
      freezeSec: clip.freezeSec,
      volume: clip.volume,
      muted: clip.muted,
      fadeInSec: 0,
      fadeOutSec: clip.fadeOutSec,
      keepPitch: clip.keepPitch,
    );
    final next = [...clips];
    next.splice(map.clipIndex, 1, [first, second]);
    return copyWith(clips: next);
  }

  /// حذف ripple: يزيل المقطع ويزيح العناصر/العلامات/الموسيقى الواقعة
  /// بعده لليسار بمقدار مدته، حتى تبقى متزامنة مع الصورة.
  EditProject deleteClipRipple(String clipId) {
    final i = clipIndexById(clipId);
    if (i < 0 || clips.length == 1) return this;
    final offsets = clipOffsets;
    final cutStart = offsets[i];
    final cutDur = clips[i].outputDurationSec;
    final cutEnd = cutStart + cutDur;
    double shift(double t) => t >= cutEnd ? t - cutDur : t;
    EditElement? shiftedElement(EditElement e) {
      if (e.endSec <= cutStart || e.startSec >= cutEnd) {
        return e.copyWith(
          startSec: shift(e.startSec),
          endSec: shift(e.endSec),
        );
      }
      // عنصر يتقاطع مع المحذوف: يُقصّ إلى الجزء الباقي إن وُجد.
      if (e.startSec < cutStart - 0.05) {
        return e.copyWith(endSec: cutStart);
      }
      if (e.endSec > cutEnd + 0.05) {
        return e.copyWith(startSec: cutStart, endSec: e.endSec - cutDur);
      }
      return null;
    }

    return copyWith(
      clips: [for (var k = 0; k < clips.length; k++) if (k != i) clips[k]],
      elements: [
        for (final e in elements)
          ?shiftedElement(e),
      ],
      markers: [
        for (final m in markers)
          if (m.atSec < cutStart || m.atSec >= cutEnd)
            EditMarker(id: m.id, atSec: shift(m.atSec), label: m.label),
      ],
      music: music?.copyWith(
        timelineStartSec: shift(music!.timelineStartSec),
      ),
    );
  }

  EditProject duplicateClip(String clipId) {
    final i = clipIndexById(clipId);
    if (i < 0) return this;
    final c = clips[i];
    final copy = EditClip(
      id: newEditId('clip'),
      sourceStartSec: c.sourceStartSec,
      sourceEndSec: c.sourceEndSec,
      speed: c.speed,
      reversed: c.reversed,
      freezeSec: c.freezeSec,
      volume: c.volume,
      muted: c.muted,
      fadeInSec: c.fadeInSec,
      fadeOutSec: c.fadeOutSec,
      keepPitch: c.keepPitch,
    );
    final next = [...clips]..insert(i + 1, copy);
    return copyWith(clips: next);
  }

  /// إعادة ترتيب بالسحب: ينقل مقطعًا من [from] إلى [to] (فهرس نهائي).
  EditProject moveClip(int from, int to) {
    if (from < 0 || from >= clips.length) return this;
    final target = to.clamp(0, clips.length - 1);
    if (from == target) return this;
    final next = [...clips];
    final item = next.removeAt(from);
    next.insert(target, item);
    return copyWith(clips: next);
  }

  EditProject upsertElement(EditElement element) {
    final exists = elements.any((e) => e.id == element.id);
    return copyWith(
      elements: exists
          ? [for (final e in elements) e.id == element.id ? element : e]
          : [...elements, element],
    );
  }

  EditProject removeElement(String id) =>
      copyWith(elements: [for (final e in elements) if (e.id != id) e]);

  /// يزيل نطاقات صامتة (بزمن المصدر) من كل المقاطع: كل مقطع يتقاطع مع
  /// صمت يُقسَّم حوله. تُستخدم بعد مسح silencedetect قبل التصدير،
  /// والنتيجة مشروع مؤقت للتصدير فقط (الأصلي لا يتغير).
  EditProject removeSourceRanges(List<(double, double)> ranges) {
    if (ranges.isEmpty) return this;
    final sorted = [...ranges]..sort((a, b) => a.$1.compareTo(b.$1));
    final next = <EditClip>[];
    for (final clip in clips) {
      var pieces = <(double, double)>[
        (clip.sourceStartSec, clip.sourceEndSec),
      ];
      for (final (rs, re) in sorted) {
        final kept = <(double, double)>[];
        for (final (ps, pe) in pieces) {
          if (re <= ps || rs >= pe) {
            kept.add((ps, pe));
            continue;
          }
          if (rs - ps >= kMinClipSec) kept.add((ps, rs));
          if (pe - re >= kMinClipSec) kept.add((re, pe));
        }
        pieces = kept;
      }
      for (var k = 0; k < pieces.length; k++) {
        final (ps, pe) = pieces[k];
        next.add(
          EditClip(
            id: k == 0 ? clip.id : newEditId('clip'),
            sourceStartSec: ps,
            sourceEndSec: pe,
            speed: clip.speed,
            reversed: clip.reversed,
            freezeSec: k == pieces.length - 1 ? clip.freezeSec : 0,
            volume: clip.volume,
            muted: clip.muted,
            keepPitch: clip.keepPitch,
          ),
        );
      }
    }
    if (next.isEmpty) return this;
    return copyWith(clips: next);
  }
}

/// يحلّل مخرجات فلتر silencedetect إلى نطاقات صامتة (بداية، نهاية)
/// بزمن المصدر. صمت مفتوح في آخر الملف يُغلق عند [durationSec].
List<(double, double)> parseSilencedetectLog(
  String log,
  double durationSec,
) {
  final ranges = <(double, double)>[];
  double? open;
  final startRe = RegExp(r'silence_start:\s*([0-9.]+)');
  final endRe = RegExp(r'silence_end:\s*([0-9.]+)');
  for (final line in log.split('\n')) {
    final s = startRe.firstMatch(line);
    if (s != null) open = double.tryParse(s.group(1)!);
    final e = endRe.firstMatch(line);
    if (e != null && open != null) {
      final end = double.tryParse(e.group(1)!);
      if (end != null && end > open) ranges.add((open, end));
      open = null;
    }
  }
  if (open != null && durationSec > open) ranges.add((open, durationSec));
  return ranges;
}

extension<T> on List<T> {
  void splice(int start, int deleteCount, List<T> insert) {
    removeRange(start, start + deleteCount);
    insertAll(start, insert);
  }
}
