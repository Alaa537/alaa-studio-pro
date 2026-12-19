import 'dart:math' as math;

import 'package:alaa_studio_pro/core/player/player_models.dart';
import 'package:alaa_studio_pro/features/debug/ffmpeg_capabilities_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseFfmpegFilters', () {
    const output = '''
Filters:
  T.. = Timeline support
  .S. = Slice threading
  ..C = Command support
  A = Audio input/output
  V = Video input/output
  N = Dynamic number and/or type of input/output
  ------ 
 TSC drawtext            V->V       Draw text on top of video frames using libfreetype library.
 TS. subtitles           V->V       Render text subtitles onto input video using the libass library.
 T.C overlay             VV->V      Overlay a video source on top of the input.
 TSC eq                  V->V       Adjust brightness, contrast, gamma, and saturation.
 ... zoompan             V->V       Apply Zoom & Pan effect.
 ... xfade               VV->V      Cross fade one video with another video.
 ... atempo              A->A       Adjust audio tempo.
 ... areverse            A->A       Reverse an audio clip.
 ... reverse             V->V       Reverse a video.
 ... loudnorm            A->A       EBU R128 loudness normalization
 ... colorchannelmixer   V->V       Adjust colors by mixing color channels.
 ... hflip               V->V       Horizontally flip the input video.
 ... vflip               V->V       Flip the input video vertically.
 ... transpose           V->V       Transpose rows with columns in the input video.
 ... crop                V->V       Crop the input video.
 ... fade                V->V       Fade in/out input video.
 ... afade               A->A       Fade in/out input audio.
 ... amix                N->A       Audio mixing.
 ... concat              N->N       Concatenate audio and video streams.
 ... scale               V->V       Scale the input video size.
''';

    test('parses filter names and ignores legend/header', () {
      final filters = parseFfmpegFilters(output);
      expect(filters, containsAll(kRequiredFfmpegFilters));
      expect(filters, contains('scale'));
      expect(filters, isNot(contains('=')));
      expect(filters.length, 20);
    });

    test('empty/garbage output yields empty set', () {
      expect(parseFfmpegFilters(''), isEmpty);
      expect(
        parseFfmpegFilters('ffmpeg version 6.0\nno filters here'),
        isEmpty,
      );
    });
  });

  group('parseFfmpegEncoders', () {
    const output = '''
Encoders:
 V..... = Video
 A..... = Audio
 S..... = Subtitle
 .F.... = Frame-level multithreading
 ..S... = Slice-level multithreading
 ...X.. = Codec is experimental
 ....B. = Supports draw_horiz_band
 .....D = Supports direct rendering method 1
 ------
 V....D libx264              libx264 H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10 (codec h264)
 V....D libx264rgb           libx264 H.264 / AVC (codec h264)
 A..... aac                  AAC (Advanced Audio Coding)
 A..... libmp3lame           libmp3lame MP3 (codec mp3)
''';

    test('parses encoder names and ignores legend', () {
      final encoders = parseFfmpegEncoders(output);
      expect(encoders, containsAll(kRequiredFfmpegEncoders));
      expect(encoders, contains('libmp3lame'));
      expect(encoders, isNot(contains('=')));
      expect(encoders.length, 4);
    });
  });

  group('FfmpegCapabilitiesResult', () {
    test('reports missing required capabilities', () {
      final result = ffmpegCapabilitiesFromOutputs(
        filtersOutput: ' TSC eq V->V Adjust.\n ... crop V->V Crop.',
        encodersOutput: ' A..... aac AAC',
        probedAtMs: 123,
      );
      expect(result.hasFilter('eq'), isTrue);
      expect(result.hasFilter(' EQ '), isTrue);
      expect(result.hasFilter('drawtext'), isFalse);
      expect(result.hasEncoder('aac'), isTrue);
      expect(result.hasEncoder('libx264'), isFalse);
      expect(result.missingRequiredFilters, contains('drawtext'));
      expect(result.missingRequiredFilters, isNot(contains('eq')));
      expect(result.missingRequiredEncoders, ['libx264']);
      expect(result.allRequiredAvailable, isFalse);
    });

    test('json round-trip and tolerant decode', () {
      const result = FfmpegCapabilitiesResult(
        filters: {'eq', 'crop'},
        encoders: {'aac'},
        probedAtMs: 42,
      );
      final back = FfmpegCapabilitiesResult.tryDecode(result.encode());
      expect(back?.filters, {'eq', 'crop'});
      expect(back?.encoders, {'aac'});
      expect(back?.probedAtMs, 42);
      expect(FfmpegCapabilitiesResult.tryDecode(null), isNull);
      expect(FfmpegCapabilitiesResult.tryDecode('not json'), isNull);
      expect(FfmpegCapabilitiesResult.tryDecode('[]'), isNull);
    });
  });

  group('PlayerSettings', () {
    test('defaults: gestures on, 10s double-tap, speed 1', () {
      const s = PlayerSettings.defaults;
      expect(s.horizontalSeekGesture, isTrue);
      expect(s.pinchZoomGesture, isTrue);
      expect(s.doubleTapSeconds, 10);
      expect(s.speed, 1);
      expect(s.repeatMode, PlayerRepeatMode.off);
      expect(s.autoPip, isTrue);
    });

    test('encode/decode round-trip', () {
      final s = PlayerSettings.defaults.copyWith(
        pinchZoomGesture: false,
        doubleTapSeconds: 30,
        speed: 2.5,
        repeatMode: PlayerRepeatMode.all,
        fitMode: PlayerFitMode.ratio4x3,
        captionOffsetMs: -1500,
        captionAtTop: true,
      );
      final back = PlayerSettings.decode(s.encode());
      expect(back.pinchZoomGesture, isFalse);
      expect(back.doubleTapSeconds, 30);
      expect(back.speed, 2.5);
      expect(back.repeatMode, PlayerRepeatMode.all);
      expect(back.fitMode, PlayerFitMode.ratio4x3);
      expect(back.captionOffsetMs, -1500);
      expect(back.captionAtTop, isTrue);
    });

    test('decode clamps and falls back on garbage', () {
      expect(PlayerSettings.decode(null).speed, 1);
      expect(PlayerSettings.decode('junk').doubleTapSeconds, 10);
      final clamped = PlayerSettings.decode(
        '{"speed": 99, "dblSec": 7, "capColor": 50, "repeat": "bogus"}',
      );
      expect(clamped.speed, 3.0);
      expect(clamped.doubleTapSeconds, 10); // 7 is not an offered value
      expect(clamped.captionColorIndex, kCaptionColorOptions.length - 1);
      expect(clamped.repeatMode, PlayerRepeatMode.off);
    });
  });

  group('PlayerBookmark', () {
    test('encode/decode sorts by position', () {
      const list = [
        PlayerBookmark(positionMs: 5000, colorIndex: 1),
        PlayerBookmark(positionMs: 1000, colorIndex: 0),
      ];
      final back = PlayerBookmark.decodeList(PlayerBookmark.encodeList(list));
      expect(back.map((b) => b.positionMs), [1000, 5000]);
      expect(PlayerBookmark.decodeList(null), isEmpty);
      expect(PlayerBookmark.decodeList('junk'), isEmpty);
    });
  });

  group('playlist order', () {
    const order = [0, 1, 2];
    test('next/previous without repeat stop at the ends', () {
      expect(
        playlistNextIndex(
          current: 0,
          order: order,
          repeat: PlayerRepeatMode.off,
        ),
        1,
      );
      expect(
        playlistNextIndex(
          current: 2,
          order: order,
          repeat: PlayerRepeatMode.off,
        ),
        isNull,
      );
      expect(
        playlistPreviousIndex(
          current: 0,
          order: order,
          repeat: PlayerRepeatMode.off,
        ),
        isNull,
      );
    });

    test('repeat-all wraps both ways', () {
      expect(
        playlistNextIndex(
          current: 2,
          order: order,
          repeat: PlayerRepeatMode.all,
        ),
        0,
      );
      expect(
        playlistPreviousIndex(
          current: 0,
          order: order,
          repeat: PlayerRepeatMode.all,
        ),
        2,
      );
    });

    test('shuffled order keeps current first and is a permutation', () {
      final shuffled = shuffledOrder(6, 3, random: math.Random(7));
      expect(shuffled.first, 3);
      expect(shuffled.toSet(), {0, 1, 2, 3, 4, 5});
      expect(shuffledOrder(0, 0), isEmpty);
    });
  });

  group('gesture + frame math', () {
    test('seek drag: full width = half the file, clamped 30..300s', () {
      // 60s clip: full width = 30s (clamp floor), half width = 15s.
      expect(
        seekDeltaSecondsForDrag(dxPx: 200, widthPx: 400, durationSec: 60),
        15,
      );
      // 2h film: full width = 300s (clamp ceiling).
      expect(
        seekDeltaSecondsForDrag(dxPx: 400, widthPx: 400, durationSec: 7200),
        300,
      );
      // Backwards drag is negative; degenerate inputs are 0.
      expect(
        seekDeltaSecondsForDrag(dxPx: -400, widthPx: 400, durationSec: 600),
        -300,
      );
      expect(seekDeltaSecondsForDrag(dxPx: 10, widthPx: 0, durationSec: 60), 0);
    });

    test('frame step uses probed fps, else 1/30', () {
      expect(frameStepDuration(25).inMicroseconds, 40000);
      expect(frameStepDuration(null).inMicroseconds, 33333);
      expect(frameStepDuration(0).inMicroseconds, 33333);
      expect(frameStepDuration(1000).inMicroseconds, 33333);
    });

    test('parseFpsFraction', () {
      expect(parseFpsFraction('30000/1001'), closeTo(29.97, 0.01));
      expect(parseFpsFraction('30/1'), 30);
      expect(parseFpsFraction('0/0'), isNull);
      expect(parseFpsFraction('garbage'), isNull);
      expect(parseFpsFraction(null), isNull);
    });
  });

  group('captions', () {
    test('stripCaptionTags removes html/ass tags', () {
      expect(stripCaptionTags('<i>مرحبا</i> بالعالم'), 'مرحبا بالعالم');
      expect(stripCaptionTags(r'{\an8}نص'), 'نص');
      expect(stripCaptionTags('نص عادي'), 'نص عادي');
    });

    test('subtitleFormatOf', () {
      expect(subtitleFormatOf('/x/a.SRT'), 'srt');
      expect(subtitleFormatOf('/x/a.vtt'), 'vtt');
      expect(subtitleFormatOf('/x/a.ass'), 'ass');
      expect(subtitleFormatOf('/x/a.ssa'), 'ass');
      expect(subtitleFormatOf('/x/a.txt'), 'unknown');
    });
  });

  group('repeat/fit cycling', () {
    test('next cycles through all values', () {
      expect(PlayerRepeatMode.off.next, PlayerRepeatMode.one);
      expect(PlayerRepeatMode.one.next, PlayerRepeatMode.all);
      expect(PlayerRepeatMode.all.next, PlayerRepeatMode.off);
      expect(PlayerFitMode.fit.next, PlayerFitMode.fill);
      expect(PlayerFitMode.ratio4x3.next, PlayerFitMode.fit);
    });

    test('speeds span 0.25..3', () {
      expect(kPlayerSpeeds.first, 0.25);
      expect(kPlayerSpeeds.last, 3.0);
      expect(kPlayerSpeeds, contains(1.0));
    });
  });
}
