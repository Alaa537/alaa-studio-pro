import 'dart:typed_data';

import 'package:alaa_studio_pro/core/catalog.dart';
import 'package:alaa_studio_pro/features/assistant/assistant_brain.dart';
import 'package:alaa_studio_pro/features/image/image_ops.dart';
import 'package:alaa_studio_pro/features/pdf/pdf_logic.dart';
import 'package:alaa_studio_pro/features/video/ffmpeg_args.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List solidPng(int w, int h, int r, int g, int b) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return img.encodePng(image);
}

/// Left half red, right half blue.
Uint8List halfRedHalfBlue(int w, int h) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (x < w ~/ 2) {
        image.setPixelRgba(x, y, 220, 30, 30, 255);
      } else {
        image.setPixelRgba(x, y, 30, 30, 220, 255);
      }
    }
  }
  return img.encodePng(image);
}

void main() {
  group('catalog integrity (v2)', () {
    test('87 tools, unique ids, 35 PDF / 30 video / 22 image', () {
      expect(kTools.length, 87);
      expect(kTools.map((t) => t.id).toSet().length, 87);
      expect(toolsOf(StudioTab.pdf).length, 35);
      expect(toolsOf(StudioTab.video).length, 30);
      expect(toolsOf(StudioTab.image).length, 22);
    });

    test('every tool has help, keywords and steps', () {
      for (final tool in kTools) {
        expect(tool.help.trim(), isNotEmpty, reason: tool.id);
        expect(tool.keywords, isNotEmpty, reason: tool.id);
        expect(tool.steps.length, greaterThanOrEqualTo(2), reason: tool.id);
        expect(kToolSteps.containsKey(tool.id), isTrue, reason: tool.id);
      }
    });

    test('new tools flagged, all exist in catalog', () {
      expect(kNewToolIds.length, 28);
      for (final id in kNewToolIds) {
        expect(toolById(id), isNotNull, reason: id);
        expect(toolById(id)!.isNew, isTrue, reason: id);
      }
    });

    test('search finds new tools', () {
      expect(searchTools('لوحة الوان').first.id, 'img_palette');
      expect(searchTools('تكرار فيديو').first.id, 'vid_loop');
      expect(searchTools('بيانات الملف').first.id, 'pdf_metadata');
    });
  });

  group('pdf_logic', () {
    test('reverse order', () {
      expect(reversePageOrder(4), [3, 2, 1, 0]);
      expect(reversePageOrder(1), [0]);
      expect(reversePageOrder(0), isEmpty);
      expect(() => reversePageOrder(-1), throwsArgumentError);
    });

    test('duplicate each page vs whole document', () {
      expect(duplicatePageOrder(3, 2, DuplicateMode.eachPage), [
        0,
        0,
        1,
        1,
        2,
        2,
      ]);
      expect(duplicatePageOrder(3, 2, DuplicateMode.wholeDocument), [
        0,
        1,
        2,
        0,
        1,
        2,
      ]);
      expect(duplicatePageOrder(3, 1, DuplicateMode.eachPage), [0, 1, 2]);
      expect(
        () => duplicatePageOrder(3, 0, DuplicateMode.eachPage),
        throwsArgumentError,
      );
      expect(
        () => duplicatePageOrder(3, 21, DuplicateMode.eachPage),
        throwsArgumentError,
      );
    });

    test('bates label with prefix, digits and date', () {
      expect(batesLabel(prefix: 'DOC', startNumber: 1, index: 6), 'DOC-0007');
      expect(
        batesLabel(prefix: '', startNumber: 10, index: 0, digits: 3),
        '010',
      );
      expect(
        batesLabel(
          prefix: 'A',
          startNumber: 1,
          index: 0,
          date: DateTime(2026, 12, 19),
        ),
        'A-0001 • 2026-12-19',
      );
      expect(
        () => batesLabel(prefix: 'X', startNumber: -1, index: 0),
        throwsArgumentError,
      );
    });

    test('header/footer placeholders expand', () {
      expect(
        expandPagePlaceholders('صفحة {page} من {total}', page: 3, total: 10),
        'صفحة 3 من 10',
      );
      expect(
        expandPagePlaceholders('بدون رموز', page: 1, total: 2),
        'بدون رموز',
      );
    });

    test('fitPageRect centers and respects margin', () {
      final fit = fitPageRect(
        srcW: 100,
        srcH: 100,
        dstW: 200,
        dstH: 400,
        margin: 20,
      );
      expect(fit.width, 160);
      expect(fit.height, 160);
      expect(fit.dx, 20);
      expect(fit.dy, 120);
      expect(
        () => fitPageRect(srcW: 0, srcH: 10, dstW: 10, dstH: 10),
        throwsArgumentError,
      );
    });
  });

  group('ffmpeg v2 builders', () {
    test('crop percentages become a crop filter with even size', () {
      final args = FfmpegArgs.crop(
        input: 'in.mp4',
        output: 'out.mp4',
        leftPct: 10,
        rightPct: 10,
        topPct: 12,
        bottomPct: 12,
      );
      final vf = args[args.indexOf('-vf') + 1];
      expect(vf, contains('crop='));
      expect(vf, contains('iw*0.8'));
      expect(vf, contains('ih*0.76'));
      expect(args.last, 'out.mp4');
      expect(
        () => FfmpegArgs.crop(input: 'a', output: 'b', leftPct: 50),
        throwsArgumentError,
      );
    });

    test('crop without audio adds -an', () {
      final args = FfmpegArgs.crop(input: 'a', output: 'b', hasAudio: false);
      expect(args, contains('-an'));
    });

    test('frameRate validates range', () {
      final args = FfmpegArgs.frameRate(input: 'a', output: 'b', fps: 24);
      expect(args[args.indexOf('-vf') + 1], 'fps=24');
      expect(
        () => FfmpegArgs.frameRate(input: 'a', output: 'b', fps: 0),
        throwsArgumentError,
      );
      expect(
        () => FfmpegArgs.frameRate(input: 'a', output: 'b', fps: 240),
        throwsArgumentError,
      );
    });

    test('enhance builds eq chain with optional filters', () {
      final args = FfmpegArgs.enhance(
        input: 'a',
        output: 'b',
        brightness: 0.1,
        saturation: 1.4,
        sharpen: true,
        denoise: true,
      );
      final vf = args[args.indexOf('-vf') + 1];
      expect(vf, contains('hqdn3d'));
      expect(vf, contains('eq=brightness=0.1'));
      expect(vf, contains('saturation=1.4'));
      expect(vf, contains('unsharp'));
      expect(
        () => FfmpegArgs.enhance(input: 'a', output: 'b', brightness: 2),
        throwsArgumentError,
      );
    });

    test('loop repeats input and concats', () {
      final args = FfmpegArgs.loop(input: 'a.mp4', output: 'b.mp4', times: 3);
      expect(args.where((a) => a == 'a.mp4').length, 3);
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('concat=n=3:v=1:a=1'));
      final silent = FfmpegArgs.loop(
        input: 'a.mp4',
        output: 'b.mp4',
        times: 2,
        hasAudio: false,
      );
      expect(
        silent[silent.indexOf('-filter_complex') + 1],
        contains('concat=n=2:v=1:a=0'),
      );
      expect(
        () => FfmpegArgs.loop(input: 'a', output: 'b', times: 1),
        throwsArgumentError,
      );
    });

    test('audioTrim seeks and limits length', () {
      final args = FfmpegArgs.audioTrim(
        input: 'song.mp3',
        output: 'part.mp3',
        startSec: 30,
        endSec: 45.5,
      );
      expect(args.indexOf('-ss'), lessThan(args.indexOf('-i')));
      expect(args[args.indexOf('-to') + 1], '15.5');
      expect(args, contains('libmp3lame'));
      expect(
        () => FfmpegArgs.audioTrim(
          input: 'a',
          output: 'b',
          startSec: 10,
          endSec: 10,
        ),
        throwsArgumentError,
      );
    });

    test('audioMerge concats audio only', () {
      final args = FfmpegArgs.audioMerge(
        inputs: ['a.mp3', 'b.m4a', 'c.wav'],
        output: 'all.mp3',
      );
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('concat=n=3:v=0:a=1'));
      expect(
        () => FfmpegArgs.audioMerge(inputs: ['a.mp3'], output: 'b.mp3'),
        throwsArgumentError,
      );
    });

    test('audioConvert picks codec per format, wav has no bitrate', () {
      final mp3 = FfmpegArgs.audioConvert(
        input: 'a.wav',
        output: 'b.mp3',
        format: AudioFormat.mp3,
      );
      expect(mp3, contains('libmp3lame'));
      expect(mp3, contains('192k'));
      final wav = FfmpegArgs.audioConvert(
        input: 'a.mp3',
        output: 'b.wav',
        format: AudioFormat.wav,
      );
      expect(wav, contains('pcm_s16le'));
      expect(wav, isNot(contains('-b:a')));
      final ogg = FfmpegArgs.audioConvert(
        input: 'a.mp3',
        output: 'b.ogg',
        format: AudioFormat.ogg,
      );
      expect(ogg, contains('libvorbis'));
    });
  });

  group('image_ops v2', () {
    test('palette finds red and blue halves', () {
      final colors = extractPalette(halfRedHalfBlue(40, 40), count: 4);
      expect(colors.length, greaterThanOrEqualTo(2));
      final hexes = colors.map((c) => c.hex).toList();
      expect(hexes.any((h) => h.startsWith('#DC')), isTrue); // red-ish
      expect(colors.first.share, closeTo(0.5, 0.05));
    });

    test('palette of solid color is one dominant color', () {
      final colors = extractPalette(solidPng(20, 20, 10, 200, 60));
      expect(colors.first.hex, '#0AC83C');
      expect(colors.first.share, closeTo(1, 0.01));
    });

    test('rounded corners makes corner transparent, center opaque', () {
      final out = roundedCorners(
        solidPng(60, 60, 200, 40, 90),
        radiusPct: 25,
        shadow: false,
      );
      final image = img.decodePng(out)!;
      expect(image.getPixel(0, 0).a, 0);
      expect(image.getPixel(30, 30).a, 255);
    });

    test('rounded with shadow grows canvas and keeps transparency', () {
      final out = roundedCorners(solidPng(60, 60, 200, 40, 90));
      final image = img.decodePng(out)!;
      expect(image.width, greaterThan(60));
      expect(image.getPixel(0, 0).a, 0);
    });

    test('convertFormat produces webp/bmp/jpg magic bytes', () {
      final src = solidPng(16, 16, 90, 120, 200);
      final webp = convertFormat(src, format: 'webp');
      expect(String.fromCharCodes(webp.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(webp.sublist(8, 12)), 'WEBP');
      final bmp = convertFormat(src, format: 'bmp');
      expect(String.fromCharCodes(bmp.sublist(0, 2)), 'BM');
      final jpg = convertFormat(src, format: 'jpg');
      expect(jpg[0], 0xFF);
      expect(jpg[1], 0xD8);
      expect(
        () => convertFormat(src, format: 'tiff-xyz'),
        throwsFormatException,
      );
    });

    test('compressToTarget reaches a small target', () {
      // Noisy image so JPEG cannot trivially shrink it.
      final image = img.Image(width: 400, height: 400, numChannels: 4);
      var seed = 42;
      for (final p in image) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        p
          ..r = seed % 256
          ..g = (seed >> 8) % 256
          ..b = (seed >> 16) % 256;
      }
      final src = img.encodePng(image);
      final out = compressToTarget(src, targetKb: 30);
      expect(out.length, lessThanOrEqualTo(30 * 1024));
      expect(() => compressToTarget(src, targetKb: 1), throwsFormatException);
    });

    test('selective color keeps red, grays blue', () {
      final out = selectiveColor(
        halfRedHalfBlue(40, 40),
        hueDegrees: 0,
        format: 'png',
      );
      final red = pixelColor(out, 0.25, 0.5);
      expect(red.r, greaterThan(180));
      expect(red.g, lessThan(80));
      final blue = pixelColor(out, 0.75, 0.5);
      expect(blue.r, blue.g);
      expect(blue.g, blue.b);
    });
  });

  group('assistant v2 intents', () {
    const brain = AssistantBrain();
    final cases = <String, String>{
      'عاوز اقص صوت من اغنيه': 'aud_trim',
      'ادمج ملفات صوت': 'aud_merge',
      'حول الصوت ل wav': 'aud_convert',
      'اضغط ملف pdf': 'pdf_compress',
      'اعكس الصفحات': 'pdf_reverse',
      'كرر الصفحات مرتين': 'pdf_duplicate',
      'غير اسم المؤلف في بيانات الملف': 'pdf_metadata',
      'ترقيم رسمي للصفحات': 'pdf_bates',
      'حول الصفحات لمقاس a4': 'pdf_resize_pages',
      'ضيف ترويسة وتذييل': 'pdf_header_footer',
      'اقتصاص فيديو من الاطراف': 'vid_crop',
      'غير fps الفيديو': 'vid_fps',
      'تحسين الفيديو واضاءته': 'vid_enhance',
      'كرر الفيديو 3 مرات': 'vid_loop',
      'استخرج الوان الصورة': 'img_palette',
      'زوايا دائرية وظل للصورة': 'img_rounded',
      'حول الصورة webp وامسح البيانات': 'img_convert',
      'اضغط الصورة اقل من 100 كيلوبايت': 'img_target_size',
      'خلي الاحمر بس ملون لون واحد': 'img_selective',
    };
    cases.forEach((input, toolId) {
      test('"$input" -> $toolId', () {
        expect(brain.respond(input).toolId, toolId);
      });
    });

    test('old intents still win where they should', () {
      expect(brain.respond('دمج صوت على الفيديو').toolId, 'vid_audio');
      expect(brain.respond('عاوز أقص فيديو').toolId, 'vid_trim');
      expect(brain.respond('اضغط فيديو كبير').toolId, 'vid_compress');
    });
  });
}
