import 'dart:typed_data';

import 'package:alaa_studio_pro/core/catalog.dart';
import 'package:alaa_studio_pro/features/assistant/assistant_brain.dart';
import 'package:alaa_studio_pro/features/image/image_ops.dart';
import 'package:alaa_studio_pro/features/pdf/pdf_logic.dart';
import 'package:alaa_studio_pro/features/video/ffmpeg_args.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List gradientPng(int w, int h) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      image.setPixelRgba(x, y, (x * 255 ~/ w), (y * 255 ~/ h), 128, 255);
    }
  }
  return img.encodePng(image);
}

Uint8List solidPng(int w, int h, int r, int g, int b) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return img.encodePng(image);
}

void main() {
  group('catalog v3', () {
    test('22 new tools flagged, all have steps and keywords', () {
      expect(kNewToolIds.length, 28);
      for (final id in kNewToolIds) {
        final tool = toolById(id);
        expect(tool, isNotNull, reason: id);
        expect(tool!.isNew, isTrue, reason: id);
        expect(tool.steps.length, greaterThanOrEqualTo(2), reason: id);
        expect(tool.keywords, isNotEmpty, reason: id);
        expect(tool.help, isNotEmpty, reason: id);
      }
    });

    test('search finds v3 tools by Arabic phrases', () {
      expect(searchTools('بوميرانج').first.id, 'vid_boomerang');
      expect(searchTools('ميم').first.id, 'img_meme');
      expect(searchTools('مقارنة ملفين').first.id, 'pdf_compare');
      expect(searchTools('شبكة انستجرام').first.id, 'img_grid_split');
    });
  });

  group('pdf_logic v3', () {
    test('chunkPageOrder splits evenly with a remainder chunk', () {
      expect(chunkPageOrder(7, 3), [
        [0, 1, 2],
        [3, 4, 5],
        [6],
      ]);
      expect(chunkPageOrder(4, 1).length, 4);
      expect(chunkPageOrder(0, 5), isEmpty);
      expect(() => chunkPageOrder(5, 0), throwsArgumentError);
    });

    test('oddEvenPageOrder picks 1-based odd/even pages', () {
      expect(oddEvenPageOrder(6, odd: true), [0, 2, 4]);
      expect(oddEvenPageOrder(6, odd: false), [1, 3, 5]);
      expect(oddEvenPageOrder(1, odd: false), isEmpty);
    });

    test('insertPageOrder places insert doc after the chosen page', () {
      expect(insertPageOrder(baseCount: 3, insertCount: 2, afterPage: 1), [
        (false, 0),
        (true, 0),
        (true, 1),
        (false, 1),
        (false, 2),
      ]);
      expect(
        insertPageOrder(baseCount: 2, insertCount: 1, afterPage: 0).first,
        (true, 0),
      );
      // Out-of-range clamps to the end.
      expect(
        insertPageOrder(baseCount: 2, insertCount: 1, afterPage: 99).last,
        (true, 0),
      );
    });

    test('pdfCompareReport describes differences and identity', () {
      const a = (
        name: 'a.pdf',
        pages: 10,
        sizeBytes: 1024 * 1024,
        title: 'تقرير',
        author: 'علاء',
        textChars: 5000,
      );
      const b = (
        name: 'b.pdf',
        pages: 8,
        sizeBytes: 512 * 1024,
        title: '',
        author: '',
        textChars: 4000,
      );
      final report = pdfCompareReport(a, b);
      expect(report, contains('عدد الصفحات'));
      expect(report, contains('مختلفان'));
      expect(pdfCompareReport(a, a), contains('متطابقان'));
    });
  });

  group('ffmpeg_args v3', () {
    const input = '/tmp/in put.mp4';
    const output = kOutputPlaceholder;

    test('boomerang concatenates forward + reverse', () {
      final args = FfmpegArgs.boomerang(input: input, output: output);
      final joined = args.join(' ');
      expect(joined, contains('reverse'));
      expect(joined, contains('areverse'));
      expect(joined, contains('concat=n=2'));
      expect(args.last, output);
      final silent = FfmpegArgs.boomerang(
        input: input,
        output: output,
        hasAudio: false,
      );
      expect(silent, contains('-an'));
      expect(silent.join(' '), isNot(contains('areverse')));
    });

    test('loudnorm uses EBU R128 target and copies video', () {
      final args = FfmpegArgs.loudnorm(input: input, output: output);
      expect(args.join(' '), contains('loudnorm=I=-16'));
      expect(args, containsAllInOrder(['-c:v', 'copy']));
    });

    test('contactSheet tiles cols x rows frames', () {
      final args = FfmpegArgs.contactSheet(
        input: input,
        output: output,
        durationSec: 30,
        cols: 4,
        rows: 3,
      );
      expect(args.join(' '), contains('tile=4x3'));
      expect(
        () => FfmpegArgs.contactSheet(
          input: input,
          output: output,
          durationSec: 0,
        ),
        throwsArgumentError,
      );
    });

    test('waveformImage renders showwavespic', () {
      final args = FfmpegArgs.waveformImage(input: input, output: output);
      expect(args.join(' '), contains('showwavespic=s=1600x600'));
    });

    test('cinemaFilter maps each look to its filter', () {
      String vf(CinemaFilter f) => FfmpegArgs.cinemaFilter(
        input: input,
        output: output,
        filter: f,
      ).join(' ');
      expect(vf(CinemaFilter.bw), contains('hue=s=0'));
      expect(vf(CinemaFilter.sepia), contains('colorchannelmixer'));
      expect(vf(CinemaFilter.invert), contains('negate'));
      expect(vf(CinemaFilter.vivid), contains('saturation=1.55'));
      expect(vf(CinemaFilter.warm), contains('colorbalance'));
    });

    test('convertVideo: faststart for mp4/mov, not for mkv', () {
      final mp4 = FfmpegArgs.convertVideo(
        input: input,
        output: output,
        format: VideoContainer.mp4,
      );
      final mkv = FfmpegArgs.convertVideo(
        input: input,
        output: output,
        format: VideoContainer.mkv,
      );
      expect(mp4.join(' '), contains('+faststart'));
      expect(mkv.join(' '), isNot(contains('+faststart')));
      expect(VideoContainer.mkv.ext, 'mkv');
    });

    test('audioDenoise chains highpass + afftdn + loudnorm', () {
      final args = FfmpegArgs.audioDenoise(
        input: '/tmp/voice.mp3',
        output: output,
        strengthDb: 14,
      );
      final joined = args.join(' ');
      expect(joined, contains('highpass=f=80'));
      expect(joined, contains('afftdn=nr=14'));
      expect(
        () => FfmpegArgs.audioDenoise(
          input: '/tmp/v.mp3',
          output: output,
          strengthDb: 40,
        ),
        throwsArgumentError,
      );
    });

    test('audioRemoveSilence uses silenceremove both ends', () {
      final args = FfmpegArgs.audioRemoveSilence(
        input: '/tmp/voice.mp3',
        output: output,
      );
      final joined = args.join(' ');
      expect(joined, contains('silenceremove=start_periods=1'));
      expect(joined, contains('stop_periods=-1'));
      expect(joined, contains('-42dB'));
    });
  });

  group('image_ops v3', () {
    test('censorRegion pixelates only the chosen region', () {
      final out = censorRegion(
        gradientPng(100, 100),
        xFrac: 0,
        yFrac: 0,
        wFrac: 0.5,
        hFrac: 0.5,
        strength: 25,
        format: 'png',
      );
      expect(imageSize(out).width, 100);
      // Inside the censored corner, neighbouring pixels collapse to blocks.
      final a = pixelColor(out, 0.05, 0.05);
      final b = pixelColor(out, 0.15, 0.05);
      expect(a.hex, b.hex);
    });

    test('artEffect vignette darkens corners more than center', () {
      final out = artEffect(
        solidPng(80, 80, 200, 200, 200),
        effect: ArtEffect.vignette,
        strength: 1,
        format: 'png',
      );
      final center = pixelColor(out, 0.5, 0.5);
      final corner = pixelColor(out, 0.02, 0.02);
      expect(corner.r, lessThan(center.r));
    });

    test('artEffect duotone/grain/glitch/sharpen produce valid images', () {
      for (final effect in ArtEffect.values) {
        final out = artEffect(
          gradientPng(60, 40),
          effect: effect,
          format: 'png',
        );
        expect(imageSize(out).width, 60, reason: effect.name);
      }
    });

    test('gridSplit returns cols*rows tiles in order', () {
      final tiles = gridSplit(gradientPng(90, 90), cols: 3, rows: 3);
      expect(tiles.length, 9);
      expect(imageSize(tiles.first).width, 30);
      expect(
        () => gridSplit(gradientPng(90, 90), cols: 1, rows: 1),
        throwsFormatException,
      );
    });

    test('watermarkImage composites the logo in the corner', () {
      final out = watermarkImage(
        solidPng(100, 100, 20, 20, 60),
        logoBytes: solidPng(20, 20, 255, 0, 0),
        sizePct: 20,
        opacity: 1,
        format: 'png',
      );
      final corner = pixelColor(out, 0.9, 0.9);
      expect(corner.r, greaterThan(200));
      final center = pixelColor(out, 0.5, 0.5);
      expect(center.r, lessThan(60));
    });

    test('autoEnhance stretches a washed-out image', () {
      // All pixels in a narrow bright band (180..210).
      final image = img.Image(width: 60, height: 60, numChannels: 4);
      for (var y = 0; y < 60; y++) {
        for (var x = 0; x < 60; x++) {
          final v = 180 + (x * 30 ~/ 60);
          image.setPixelRgba(x, y, v, v, v, 255);
        }
      }
      final out = autoEnhance(img.encodePng(image), strength: 1, format: 'png');
      final dark = pixelColor(out, 0.02, 0.5);
      expect(dark.r, lessThan(120));
    });

    test('mirrorEffect reflects left half onto right half', () {
      final image = img.Image(width: 40, height: 20, numChannels: 4);
      for (var y = 0; y < 20; y++) {
        for (var x = 0; x < 40; x++) {
          if (x < 20) {
            image.setPixelRgba(x, y, 220, 30, 30, 255);
          } else {
            image.setPixelRgba(x, y, 30, 30, 220, 255);
          }
        }
      }
      final out = mirrorEffect(img.encodePng(image), format: 'png');
      final right = pixelColor(out, 0.9, 0.5);
      expect(right.r, greaterThan(180)); // now red like the left
    });

    test('pagePrintMode bw is truly 1-bit, gray is neutral', () {
      final bw = pagePrintMode(gradientPng(50, 50), mode: 'bw');
      final c = pixelColor(bw, 0.1, 0.1);
      expect(c.r == 0 || c.r == 255, isTrue);
      final gray = pagePrintMode(gradientPng(50, 50), mode: 'gray');
      final g = pixelColor(gray, 0.3, 0.3);
      expect(g.r, g.g);
      expect(g.g, g.b);
      expect(
        () => pagePrintMode(gradientPng(10, 10), mode: 'x'),
        throwsFormatException,
      );
    });
  });

  group('assistant v3 intents', () {
    const brain = AssistantBrain();
    final cases = <String, String>{
      'عاوز أعمل بوميرانج': 'vid_boomerang',
      'اشيل الصمت من التسجيل': 'aud_silence',
      'نضف التسجيل من الوش': 'aud_denoise',
      'اعمل لوحة لقطات من الفيديو': 'vid_contact_sheet',
      'حول الفيديو mkv': 'vid_convert',
      'امسح التعليقات من الملف': 'pdf_clean',
      'اقسم الملف اجزاء كل صفحة ملف': 'pdf_split_chunks',
      'عاوز الصفحات الفردية بس': 'pdf_odd_even',
      'اقارن ملفين pdf': 'pdf_compare',
      'اغطي جزء حساس في الصفحة': 'pdf_redact',
      'وضع الطباعة عشان اوفر حبر': 'pdf_print_mode',
      'اخفي وش في صورة': 'img_censor',
      'اعمل ميم': 'img_meme',
      'شبكة انستجرام لصوري': 'img_grid_split',
      'تحسين تلقائي للصورة الباهتة': 'img_auto',
    };
    for (final entry in cases.entries) {
      test('"${entry.key}" -> ${entry.value}', () {
        expect(brain.respond(entry.key).toolId, entry.value);
      });
    }
  });
}
