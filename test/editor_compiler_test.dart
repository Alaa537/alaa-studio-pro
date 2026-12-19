import 'package:alaa_studio_pro/features/editor/edit_compiler.dart';
import 'package:alaa_studio_pro/features/editor/edit_ops.dart';
import 'package:alaa_studio_pro/features/editor/edit_project_doc.dart';
import 'package:flutter_test/flutter_test.dart';

EditProject baseProject({
  List<EditClip>? clips,
  List<EditElement> elements = const [],
  EditMusic? music,
  EditColor color = const EditColor(),
  EditTransform transform = const EditTransform(),
  EditAudioSettings audio = const EditAudioSettings(),
  bool hasAudio = true,
}) {
  return EditProject(
    id: 'p1',
    sourcePath: '/tmp/source.mp4',
    sourceDurationSec: 60,
    sourceWidth: 1920,
    sourceHeight: 1080,
    hasAudio: hasAudio,
    clips: clips ??
        const [
          EditClip(id: 'c1', sourceStartSec: 0, sourceEndSec: 60),
        ],
    elements: elements,
    music: music,
    color: color,
    transform: transform,
    audio: audio,
  );
}

const facts = EditSourceFacts(
  hasAudio: true,
  width: 1920,
  height: 1080,
  durationSec: 60,
  sizeBytes: 10000000,
);

EditCompilePlan compile(
  EditProject project, {
  EditSourceFacts sourceFacts = facts,
  Map<String, String> overlayPaths = const {},
}) {
  return EditCompiler.compile(
    project: project,
    facts: sourceFacts,
    outputPath: '/tmp/out.mp4',
    tempDir: '/tmp/work',
    overlayPaths: overlayPaths,
  );
}

String graphOf(EditCompilePlan plan, [int stage = 0]) {
  final args = plan.stages[stage].args;
  return args[args.indexOf('-filter_complex') + 1];
}

void main() {
  group('edit_compiler', () {
    test('قص فقط: trim/atrim وconcat ومرحلة واحدة', () {
      final plan = compile(
        baseProject(
          clips: const [
            EditClip(id: 'c1', sourceStartSec: 5, sourceEndSec: 20),
          ],
        ),
      );
      expect(plan.stages, hasLength(1));
      final graph = graphOf(plan);
      expect(graph, contains('trim=start=5:end=20'));
      expect(graph, contains('atrim=start=5:end=20'));
      expect(graph, contains('concat=n=1:v=1:a=1'));
      expect(plan.stages.single.args.last, '/tmp/out.mp4');
      expect(plan.preflight.outputDurationSec, 15);
      expect(plan.preflight.canExport, isTrue);
    });

    test('تقسيم وحذف: مقطعان بعد حذف الوسط', () {
      var project = baseProject();
      project = project.splitAt(20);
      project = project.splitAt(40);
      expect(project.clips, hasLength(3));
      project = project.deleteClipRipple(project.clips[1].id);
      expect(project.clips, hasLength(2));
      final graph = graphOf(compile(project));
      expect(graph, contains('trim=start=0:end=20'));
      expect(graph, contains('trim=start=40:end=60'));
      expect(graph, contains('concat=n=2:v=1:a=1'));
    });

    test('سرعة مختلطة: setpts وatempo متسلسل فوق 2x', () {
      final plan = compile(
        baseProject(
          clips: const [
            EditClip(
              id: 'c1',
              sourceStartSec: 0,
              sourceEndSec: 10,
              speed: 4,
            ),
            EditClip(
              id: 'c2',
              sourceStartSec: 10,
              sourceEndSec: 20,
              speed: 0.25,
              keepPitch: false,
            ),
          ],
        ),
      );
      final graph = graphOf(plan);
      expect(graph, contains('setpts=PTS/4'));
      expect(graph, contains('atempo=2,atempo=2'));
      expect(graph, contains('asetrate=11025'));
      expect(plan.preflight.outputDurationSec, closeTo(42.5, 0.001));
    });

    test('نص وملصق: overlay بـ enable وبدون drawtext', () {
      final plan = compile(
        baseProject(
          elements: const [
            EditElement(
              id: 't1',
              kind: EditElementKind.text,
              text: 'مرحبا بالعالم',
              startSec: 2,
              endSec: 6,
            ),
            EditElement(
              id: 's1',
              kind: EditElementKind.sticker,
              stickerId: 'emoji_fire',
              text: 'x',
              startSec: 6,
              endSec: 9,
              x: 0.8,
              y: 0.2,
              scale: 0.25,
            ),
          ],
        ),
        overlayPaths: const {
          't1': '/tmp/work/overlay_t1.png',
          's1': '/tmp/work/overlay_s1.png',
        },
      );
      final args = plan.stages.single.args;
      final graph = graphOf(plan);
      expect(graph, isNot(contains('drawtext')));
      expect(graph, contains("enable='between(t,2,6)'"));
      expect(graph, contains("enable='between(t,6,9)'"));
      expect(args, contains('/tmp/work/overlay_t1.png'));
      expect(plan.overlayWidths['t1'], isNotNull);
    });

    test('موسيقى: amix مع تأخير وتلاشي وتكرار', () {
      final plan = compile(
        baseProject(
          music: const EditMusic(
            path: '/tmp/music.mp3',
            volume: 0.5,
            timelineStartSec: 3,
            startOffsetSec: 10,
            loop: true,
            fadeInSec: 1,
            fadeOutSec: 2,
          ),
        ),
      );
      final args = plan.stages.single.args;
      final graph = graphOf(plan);
      expect(args, contains('-stream_loop'));
      expect(graph, contains('atrim=start=10'));
      expect(graph, contains('adelay=3000|3000'));
      expect(graph, contains('amix=inputs=2'));
      expect(graph, contains('afade=t=in:st=0:d=1'));
    });

    test('بدون صوت: لا مسار صوت وتحذير واضح', () {
      final plan = compile(
        baseProject(hasAudio: false),
        sourceFacts: const EditSourceFacts(
          hasAudio: false,
          width: 1280,
          height: 720,
          durationSec: 60,
        ),
      );
      final args = plan.stages.single.args;
      expect(args, contains('-an'));
      expect(graphOf(plan), contains('concat=n=1:v=1:a=0'));
      expect(
        plan.preflight.warnings.join(),
        contains('بدون صوت'),
      );
    });

    test('بدون صوت مع موسيقى: صمت مولد يخلط معها', () {
      final plan = compile(
        baseProject(
          hasAudio: false,
          music: const EditMusic(path: '/tmp/music.mp3'),
        ),
        sourceFacts: const EditSourceFacts(
          hasAudio: false,
          width: 1280,
          height: 720,
          durationSec: 60,
        ),
      );
      final graph = graphOf(plan);
      expect(graph, contains('anullsrc'));
      expect(graph, contains('amix=inputs=2'));
      expect(plan.stages.single.args, isNot(contains('-an')));
    });

    test('عكس وتجميد وتلاشي مقطع', () {
      final plan = compile(
        baseProject(
          clips: const [
            EditClip(
              id: 'c1',
              sourceStartSec: 0,
              sourceEndSec: 8,
              reversed: true,
              freezeSec: 2,
              fadeInSec: 0.5,
              fadeOutSec: 1,
            ),
          ],
        ),
      );
      final graph = graphOf(plan);
      expect(graph, contains('reverse'));
      expect(graph, contains('areverse'));
      expect(graph, contains('tpad=stop_mode=clone:stop_duration=2'));
      expect(graph, contains('fade=t=in:st=0:d=0.5'));
      expect(plan.preflight.outputDurationSec, 10);
    });

    test('ألوان وتحويل ومقاس ضبابي', () {
      final plan = compile(
        baseProject(
          color: const EditColor(
            brightness: 0.1,
            preset: EditFilterPreset.sepia,
            presetStrength: 0.5,
            warmth: 0.5,
            sharpness: 0.5,
          ),
          transform: const EditTransform(
            rotationDeg: 90,
            flipH: true,
            aspect: EditAspect.vertical9x16,
            aspectMode: EditAspectMode.blurPad,
          ),
        ),
      );
      final graph = graphOf(plan);
      expect(graph, contains('transpose=1'));
      expect(graph, contains('hflip'));
      expect(graph, contains('boxblur'));
      expect(graph, contains('colorchannelmixer='));
      expect(graph, contains('unsharp'));
      expect(plan.preflight.outputWidth, lessThan(plan.preflight.outputHeight));
    });

    test('تعقيد عال: مرحلتان وملف مؤقت للتنظيف', () {
      final plan = compile(
        baseProject(
          clips: [
            for (var i = 0; i < 8; i++)
              EditClip(
                id: 'c$i',
                sourceStartSec: i * 5.0,
                sourceEndSec: i * 5.0 + 5,
              ),
          ],
        ),
      );
      expect(plan.stages, hasLength(2));
      expect(plan.tempFiles, hasLength(1));
      expect(plan.stages.first.isFinal, isFalse);
      expect(plan.stages.last.isFinal, isTrue);
      expect(
        plan.stages.last.args,
        contains('/tmp/work/editor_stage1.mp4'),
      );
    });

    test('preflight: ملف مفقود خطأ مانع وتقديرات موجودة', () {
      final pre = EditCompiler.preflight(
        baseProject(),
        const EditSourceFacts(exists: false, width: 1920, height: 1080),
      );
      expect(pre.canExport, isFalse);
      expect(pre.estimatedSizeBytes, greaterThan(0));
      expect(pre.estimatedTimeSec, greaterThan(0));
      expect(pre.complexityScore, inInclusiveRange(0, 100));
    });
  });
}
