import 'package:alaa_studio_pro/features/editor/edit_history.dart';
import 'package:alaa_studio_pro/features/editor/edit_ops.dart';
import 'package:alaa_studio_pro/features/editor/edit_project_doc.dart';
import 'package:flutter_test/flutter_test.dart';

EditProject sample() {
  return const EditProject(
    id: 'p1',
    sourcePath: '/tmp/source.mp4',
    sourceDurationSec: 60,
    sourceWidth: 1920,
    sourceHeight: 1080,
    clips: [
      EditClip(
        id: 'c1',
        sourceStartSec: 0,
        sourceEndSec: 20,
        speed: 2,
        volume: 0.8,
        fadeInSec: 0.5,
      ),
      EditClip(
        id: 'c2',
        sourceStartSec: 30,
        sourceEndSec: 45,
        reversed: true,
        freezeSec: 1.5,
        muted: true,
        keepPitch: false,
      ),
    ],
    color: EditColor(
      brightness: 0.1,
      preset: EditFilterPreset.drama,
      presetStrength: 0.7,
      autoEnhance: true,
    ),
    transform: EditTransform(
      rotationDeg: 90,
      aspect: EditAspect.portrait4x5,
      aspectMode: EditAspectMode.blurPad,
      cropLeft: 0.1,
      cropRight: 0.1,
    ),
    elements: [
      EditElement(
        id: 't1',
        kind: EditElementKind.text,
        text: 'نص عربي',
        startSec: 1,
        endSec: 5,
        x: 0.5,
        y: 0.75,
        scale: 0.6,
        rotationDeg: -5,
        backgroundArgb: 0xAA000000,
        animIn: EditElementAnim.slideUp,
      ),
      EditElement(
        id: 'l1',
        kind: EditElementKind.logo,
        imagePath: '/tmp/logo.png',
        startSec: 0,
        endSec: 25,
        scale: 0.2,
      ),
    ],
    music: EditMusic(
      path: '/tmp/music.mp3',
      volume: 0.4,
      startOffsetSec: 12,
      timelineStartSec: 2,
      loop: true,
      fadeInSec: 1,
      fadeOutSec: 2,
    ),
    audio: EditAudioSettings(
      normalize: true,
      removeSilence: true,
      silenceThresholdDb: -35,
    ),
    markers: [EditMarker(id: 'm1', atSec: 7, label: 'بداية')],
    captionsPath: '/tmp/subs.srt',
    burnCaptions: true,
    createdAtMs: 100,
    updatedAtMs: 200,
  );
}

void main() {
  group('مشروع JSON', () {
    test('ذهاب وعودة كامل بلا فقد', () {
      final project = sample();
      final restored = EditProject.decode(project.encode());
      expect(restored.id, 'p1');
      expect(restored.clips, hasLength(2));
      expect(restored.clips[0].speed, 2);
      expect(restored.clips[1].reversed, isTrue);
      expect(restored.clips[1].freezeSec, 1.5);
      expect(restored.color.preset, EditFilterPreset.drama);
      expect(restored.color.autoEnhance, isTrue);
      expect(restored.transform.aspect, EditAspect.portrait4x5);
      expect(restored.transform.aspectMode, EditAspectMode.blurPad);
      expect(restored.elements[0].text, 'نص عربي');
      expect(restored.elements[0].animIn, EditElementAnim.slideUp);
      expect(restored.elements[1].imagePath, '/tmp/logo.png');
      expect(restored.music?.loop, isTrue);
      expect(restored.music?.startOffsetSec, 12);
      expect(restored.audio.normalize, isTrue);
      expect(restored.audio.silenceThresholdDb, -35);
      expect(restored.markers.single.label, 'بداية');
      expect(restored.burnCaptions, isTrue);
      expect(
        restored.outputDurationSec,
        closeTo(project.outputDurationSec, 0.001),
      );
    });

    test('schemaVersion موجود في JSON', () {
      expect(sample().toJson()['schemaVersion'], kEditSchemaVersion);
    });

    test('هجرة النسخة 1', () {
      final migrated = EditProject.fromJson({
        'version': 1,
        'source': '/tmp/old.mp4',
        'duration': 90,
        'trimStart': 10,
        'trimEnd': 70,
        'speed': 1.5,
        'filter': 'bw',
        'texts': [
          {'text': 'قديم', 'start': 2, 'end': 5, 'x': 0.5, 'y': 0.9},
        ],
      });
      expect(migrated.sourcePath, '/tmp/old.mp4');
      expect(migrated.clips.single.sourceStartSec, 10);
      expect(migrated.clips.single.sourceEndSec, 70);
      expect(migrated.clips.single.speed, 1.5);
      expect(migrated.color.preset, EditFilterPreset.bw);
      expect(migrated.elements.single.text, 'قديم');
      // وبعد الهجرة يُحفظ بالنسخة الحالية.
      expect(migrated.toJson()['schemaVersion'], kEditSchemaVersion);
    });

    test('نسخة أحدث من المدعومة تُرفض بوضوح', () {
      expect(
        () => EditProject.fromJson({
          'schemaVersion': kEditSchemaVersion + 1,
          'sourcePath': '/tmp/x.mp4',
        }),
        throwsFormatException,
      );
    });

    test('خريطة خط الإخراج مع سرعة وعكس وتجميد', () {
      final project = sample();
      // المقطع الأول 20 ثانية مصدر بسرعة 2 = 10 إخراج.
      var map = project.mapOutput(5);
      expect(map.clipIndex, 0);
      expect(map.sourceSec, closeTo(10, 0.001));
      // الثاني معكوس 30..45: بدايته إخراجيًا عند 10 من نهاية المصدر.
      map = project.mapOutput(10);
      expect(map.clipIndex, 1);
      expect(map.sourceSec, closeTo(45, 0.001));
      map = project.mapOutput(20);
      expect(map.sourceSec, closeTo(35, 0.001));
      // آخر 1.5 ثانية تجميد.
      map = project.mapOutput(project.outputDurationSec - 0.5);
      expect(map.inFreeze, isTrue);
      expect(map.sourceSec, closeTo(30, 0.001));
    });
  });

  group('عمليات المونتاج', () {
    test('تقسيم ثم حذف ripple يزيح العناصر والعلامات', () {
      var project = EditProject.fresh(
        sourcePath: '/tmp/a.mp4',
        sourceDurationSec: 60,
      ).copyWith(
        elements: const [
          EditElement(
            id: 'e1',
            kind: EditElementKind.text,
            text: 'بعد',
            startSec: 45,
            endSec: 50,
          ),
        ],
        markers: const [EditMarker(id: 'm1', atSec: 50)],
        music: const EditMusic(path: '/tmp/m.mp3', timelineStartSec: 42),
      );
      project = project.splitAt(20).splitAt(40);
      project = project.deleteClipRipple(project.clips[1].id);
      expect(project.clips, hasLength(2));
      expect(project.outputDurationSec, 40);
      expect(project.elements.single.startSec, 25);
      expect(project.markers.single.atSec, 30);
      expect(project.music?.timelineStartSec, 22);
    });

    test('تكرار وإعادة ترتيب وقص', () {
      var project = EditProject.fresh(
        sourcePath: '/tmp/a.mp4',
        sourceDurationSec: 30,
      );
      project = project.splitAt(10);
      project = project.duplicateClip(project.clips.first.id);
      expect(project.clips, hasLength(3));
      final firstId = project.clips.first.id;
      project = project.moveClip(0, 2);
      expect(project.clips.last.id, firstId);
      project = project.trimClip(firstId, 2, 8);
      final trimmed =
          project.clips.firstWhere((c) => c.id == firstId);
      expect(trimmed.sourceStartSec, 2);
      expect(trimmed.sourceEndSec, 8);
    });

    test('إزالة نطاقات صامتة تقسم المقاطع حولها', () {
      final project = EditProject.fresh(
        sourcePath: '/tmp/a.mp4',
        sourceDurationSec: 30,
      ).removeSourceRanges([(5, 8), (20, 25)]);
      expect(project.clips, hasLength(3));
      expect(project.outputDurationSec, closeTo(22, 0.001));
    });

    test('تحليل سجل silencedetect', () {
      const log = '''
[silencedetect @ 0x1] silence_start: 5.2
[silencedetect @ 0x1] silence_end: 8.1 | silence_duration: 2.9
[silencedetect @ 0x1] silence_start: 27
''';
      final ranges = parseSilencedetectLog(log, 30);
      expect(ranges, hasLength(2));
      expect(ranges.first.$1, closeTo(5.2, 0.001));
      expect(ranges.last.$2, 30);
    });
  });

  group('تراجع وإعادة', () {
    test('غير محدود مع دمج السحب في خطوة واحدة', () {
      final start = EditProject.fresh(
        sourcePath: '/tmp/a.mp4',
        sourceDurationSec: 30,
      );
      final history = EditHistory(start);
      for (var i = 1; i <= 50; i++) {
        history.push(
          start.copyWith(
            color: EditColor(brightness: i / 100),
          ),
        );
      }
      expect(history.undoDepth, 50);
      // سحب منزلق: 10 دفعات بنفس المفتاح = خطوة واحدة.
      for (var i = 1; i <= 10; i++) {
        history.push(
          start.copyWith(color: EditColor(contrast: 1 + i / 100)),
          coalesceKey: 'contrast',
        );
      }
      expect(history.undoDepth, 51);
      history.breakCoalescing();
      history.push(start.copyWith(color: const EditColor(warmth: 0.5)),
          coalesceKey: 'contrast');
      expect(history.undoDepth, 52);

      final undone = history.undo();
      expect(undone?.color.warmth, 0);
      expect(history.canRedo, isTrue);
      final redone = history.redo();
      expect(redone?.color.warmth, 0.5);
      // تعديل جديد يمسح الإعادة.
      history.undo();
      history.push(start.copyWith(color: const EditColor(sharpness: 1)));
      expect(history.canRedo, isFalse);
    });
  });
}
