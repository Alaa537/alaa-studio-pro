/// مترجم مشروع التعديل إلى خطة أوامر FFmpeg — نقي وقابل للاختبار بالكامل.
///
/// مرحلة واحدة عادةً. عند التعقيد (مقاطع/عناصر كثيرة أو عكس طويل) مرحلتان:
/// 1) المقاطع + التحويل + الألوان إلى ملف مؤقت، 2) العناصر والموسيقى
/// والصوت النهائي. الملفات المؤقتة في [EditCompilePlan.tempFiles] ومسؤولية
/// المنفّذ حذفها دائمًا (نجاحًا أو فشلًا أو إلغاءً).
library;

import 'dart:math' as math;

import 'edit_filter_graph.dart';
import 'edit_project_doc.dart';

part 'edit_stage_args.dart';

/// حقائق المصدر من الفحص (FFprobe) — [width]/[height] أبعاد الترميز،
/// و[rotationDeg] دوران البيانات الوصفية (FFmpeg يدوّر تلقائيًا عند القراءة).
class EditSourceFacts {
  const EditSourceFacts({
    this.exists = true,
    this.hasAudio = true,
    this.width = 0,
    this.height = 0,
    this.durationSec = 0,
    this.sizeBytes = 0,
    this.rotationDeg = 0,
    this.isVfr = false,
    this.sampleRate = 44100,
    this.freeSpaceBytes,
    this.musicExists = true,
  });

  final bool exists;
  final bool hasAudio;
  final int width;
  final int height;
  final double durationSec;
  final int sizeBytes;
  final int rotationDeg;
  final bool isVfr;
  final int sampleRate;
  final int? freeSpaceBytes;
  final bool musicExists;
}

class EditExportOptions {
  const EditExportOptions({
    this.crf = 20,
    this.preset = 'veryfast',
    this.audioBitrateK = 160,
    this.fps = 30,
  });
  final int crf;
  final String preset;
  final int audioBitrateK;
  final int fps;
}

/// مرحلة FFmpeg واحدة في خطة التصدير.
class EditStage {
  const EditStage({
    required this.labelAr,
    required this.args,
    required this.outputPath,
    required this.expectedDurationSec,
    required this.isFinal,
  });
  final String labelAr;
  final List<String> args;
  final String outputPath;
  final double expectedDurationSec;
  final bool isFinal;
}

/// فحص ما قبل التصدير: أخطاء مانعة وتحذيرات وتقديرات.
class EditPreflight {
  const EditPreflight({
    required this.errors,
    required this.warnings,
    required this.estimatedSizeBytes,
    required this.estimatedTimeSec,
    required this.complexityScore,
    required this.outputDurationSec,
    required this.outputWidth,
    required this.outputHeight,
    required this.stageCount,
  });
  final List<String> errors;
  final List<String> warnings;
  final int estimatedSizeBytes;
  final double estimatedTimeSec;

  /// 0..100 — فوق 70 تُقسَّم الخطة مرحلتين ويُحذَّر من البطء.
  final int complexityScore;
  final double outputDurationSec;
  final int outputWidth;
  final int outputHeight;
  final int stageCount;
  bool get canExport => errors.isEmpty;
}

class EditCompilePlan {
  const EditCompilePlan({
    required this.stages,
    required this.preflight,
    required this.tempFiles,
    required this.overlayWidths,
  });
  final List<EditStage> stages;
  final EditPreflight preflight;

  /// ملفات مؤقتة ينشئها التنفيذ ويجب حذفها بعده دائمًا.
  final List<String> tempFiles;

  /// عرض كل عنصر بالبكسل (لرسم PNG قبل الترجمة) حسب معرّف العنصر.
  final Map<String, int> overlayWidths;
}

class EditCompiler {
  EditCompiler._();

  static int _even(num v) => math.max(2, (v / 2).round() * 2);

  /// أبعاد الإخراج بعد دوران البيانات الوصفية والتحويل والمقاس.
  static (int, int) outputSize(EditProject p, EditSourceFacts f) {
    var w = f.width > 0 ? f.width : (p.sourceWidth > 0 ? p.sourceWidth : 1280);
    var h =
        f.height > 0 ? f.height : (p.sourceHeight > 0 ? p.sourceHeight : 720);
    if (f.rotationDeg % 180 != 0) {
      final tmp = w;
      w = h;
      h = tmp;
    }
    final t = p.transform;
    if (t.rotationDeg % 180 != 0) {
      final tmp = w;
      w = h;
      h = tmp;
    }
    w = _even(w * (1 - t.cropLeft - t.cropRight));
    h = _even(h * (1 - t.cropTop - t.cropBottom));
    if (t.aspect != EditAspect.original) {
      // نفس مساحة المصدر تقريبًا (بلا تكبير مبالغ) وبسقف Full HD.
      final area = math.min(w * h, 1920 * 1080).toDouble();
      final k = math.sqrt(area / (t.aspect.ratioW * t.aspect.ratioH));
      w = _even(math.max(240, t.aspect.ratioW * k));
      h = _even(math.max(240, t.aspect.ratioH * k));
    }
    return (w, h);
  }

  static bool _needsTwoStages(EditProject p) {
    final reversedSec = p.clips
        .where((c) => c.reversed)
        .fold(0.0, (s, c) => s + c.sourceDurationSec);
    return p.clips.length > 6 ||
        p.elements.length > 8 ||
        reversedSec > 15 ||
        (p.transform.aspectMode == EditAspectMode.blurPad &&
            p.transform.aspect != EditAspect.original &&
            p.elements.length > 4);
  }

  static EditPreflight preflight(
    EditProject p,
    EditSourceFacts f, [
    EditExportOptions options = const EditExportOptions(),
  ]) {
    final errors = <String>[];
    final warnings = <String>[];
    final outDur = p.outputDurationSec;
    final (outW, outH) = outputSize(p, f);
    final twoStages = _needsTwoStages(p);

    if (!f.exists) errors.add('ملف الفيديو الأصلي مش موجود');
    if (p.clips.isEmpty) errors.add('المشروع بدون مقاطع');
    if (outDur <= 0) errors.add('مدة الإخراج صفر');
    if (p.music != null && !f.musicExists) {
      errors.add('ملف الموسيقى مش موجود');
    }
    for (final e in p.elements) {
      if (e.kind == EditElementKind.logo &&
          (e.imagePath == null || e.imagePath!.isEmpty)) {
        errors.add('عنصر لوجو بدون صورة');
      }
      if (e.startSec >= outDur && outDur > 0) {
        warnings.add('عنصر يبدأ بعد نهاية الفيديو ولن يظهر');
      }
    }
    if (p.burnCaptions &&
        (p.captionsPath == null || p.captionsPath!.isEmpty)) {
      errors.add('حرق الترجمة مفعّل بدون ملف ترجمة');
    }

    final pixels = outW * outH;
    final videoBps = (pixels * options.fps * 0.12).clamp(800000, 16000000);
    final estSize = (outDur * (videoBps + options.audioBitrateK * 1000) / 8)
        .round();
    if (f.freeSpaceBytes != null &&
        f.freeSpaceBytes! < estSize * (twoStages ? 2.5 : 1.5)) {
      errors.add('المساحة الحرة قد لا تكفي للتصدير');
    }

    if (!f.hasAudio && p.music == null) {
      warnings.add('الفيديو بدون صوت، الناتج سيكون صامتًا');
    }
    if (f.isVfr) {
      warnings.add('معدل إطارات متغير (VFR) — سيُوحَّد إلى ${options.fps}fps');
    }
    if (f.rotationDeg % 360 != 0) {
      warnings.add('الفيديو فيه دوران بيانات وصفية — سيُصحَّح تلقائيًا');
    }
    final reversedSec = p.clips
        .where((c) => c.reversed)
        .fold(0.0, (s, c) => s + c.sourceDurationSec);
    if (reversedSec > 10) {
      warnings.add('العكس الطويل يستهلك ذاكرة كبيرة وقد يبطئ أو يفشل');
    }
    if (p.audio.removeSilence && p.elements.isNotEmpty) {
      warnings.add('إزالة الصمت ستقدّم توقيت العناصر بعد مواضع الصمت');
    }
    if (p.transform.aspect != EditAspect.original &&
        pixels > (f.width * f.height) * 1.5 &&
        f.width > 0) {
      warnings.add('المقاس المختار أكبر من المصدر وسيُكبَّر');
    }
    if (outDur > 600) warnings.add('الناتج أطول من 10 دقائق');

    var complexity = 10;
    complexity += p.clips.length * 4;
    complexity += p.elements.length * 5;
    if (reversedSec > 0) complexity += 20;
    if (p.transform.aspectMode == EditAspectMode.blurPad &&
        p.transform.aspect != EditAspect.original) {
      complexity += 15;
    }
    if (p.music != null) complexity += 8;
    if (p.audio.normalize) complexity += 6;
    if (!p.color.isIdentity) complexity += 8;
    complexity = complexity.clamp(0, 100);

    var estTime = outDur * 0.6 * (pixels / (1920 * 1080)).clamp(0.25, 1.5);
    estTime += reversedSec * 0.5;
    estTime += p.elements.length * outDur * 0.03;
    if (twoStages) estTime *= 1.35;

    return EditPreflight(
      errors: errors,
      warnings: warnings,
      estimatedSizeBytes: estSize,
      estimatedTimeSec: estTime,
      complexityScore: complexity,
      outputDurationSec: outDur,
      outputWidth: outW,
      outputHeight: outH,
      stageCount: twoStages ? 2 : 1,
    );
  }

  /// يبني الخطة كاملة. [overlayPaths] مسارات PNG مرسومة مسبقًا لكل عنصر
  /// (اللوجو مساره الأصلي). عنصر بلا مسار يُتخطى مع تحذير في preflight
  /// عند التنفيذ — هنا يُفترض اكتمالها من المنفّذ.
  static EditCompilePlan compile({
    required EditProject project,
    required EditSourceFacts facts,
    required String outputPath,
    required String tempDir,
    Map<String, String> overlayPaths = const {},
    EditExportOptions options = const EditExportOptions(),
  }) {
    final pre = preflight(project, facts, options);
    final (outW, outH) = outputSize(project, facts);
    final overlayWidths = {
      for (final e in project.elements)
        e.id: _even(math.max(16, outW * e.scale)),
    };
    final twoStages = pre.stageCount == 2;
    final intermediate = '$tempDir/editor_stage1.mp4';
    final stages = <EditStage>[];

    if (!twoStages) {
      stages.add(
        EditStage(
          labelAr: 'جارٍ تصدير الفيديو',
          args: _stageArgs(
            project,
            facts,
            options,
            phase: _Phase.full,
            outputPath: outputPath,
            overlayPaths: overlayPaths,
            overlayWidths: overlayWidths,
            outW: outW,
            outH: outH,
          ),
          outputPath: outputPath,
          expectedDurationSec: pre.outputDurationSec,
          isFinal: true,
        ),
      );
    } else {
      stages.add(
        EditStage(
          labelAr: 'المرحلة 1: المقاطع والألوان',
          args: _stageArgs(
            project,
            facts,
            options,
            phase: _Phase.base,
            outputPath: intermediate,
            overlayPaths: const {},
            overlayWidths: overlayWidths,
            outW: outW,
            outH: outH,
          ),
          outputPath: intermediate,
          expectedDurationSec: pre.outputDurationSec,
          isFinal: false,
        ),
      );
      stages.add(
        EditStage(
          labelAr: 'المرحلة 2: العناصر والموسيقى',
          args: _stageArgs(
            // مدخل مرحلة الإنهاء هو الملف المؤقت من المرحلة الأولى.
            project.copyWith(sourcePath: intermediate),
            facts,
            options,
            phase: _Phase.finishing,
            outputPath: outputPath,
            overlayPaths: overlayPaths,
            overlayWidths: overlayWidths,
            outW: outW,
            outH: outH,
          ),
          outputPath: outputPath,
          expectedDurationSec: pre.outputDurationSec,
          isFinal: true,
        ),
      );
    }
    return EditCompilePlan(
      stages: stages,
      preflight: pre,
      tempFiles: twoStages ? [intermediate] : const [],
      overlayWidths: overlayWidths,
    );
  }
}

enum _Phase { full, base, finishing }
