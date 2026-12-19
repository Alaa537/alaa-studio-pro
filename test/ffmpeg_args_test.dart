import 'package:alaa_studio_pro/features/video/ffmpeg_args.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('trim', () {
    test('seeks before input and -to is the clip length', () {
      final args = FfmpegArgs.trim(
        input: 'in.mp4',
        output: 'out.mp4',
        startSec: 5,
        endSec: 12.5,
      );
      expect(args.first, '-y');
      expect(args.last, 'out.mp4');
      // -ss must come before -i for fast seeking; because input seeking
      // resets timestamps, -to after the input equals end - start.
      expect(args.indexOf('-ss'), lessThan(args.indexOf('-i')));
      expect(args[args.indexOf('-ss') + 1], '5');
      expect(args.indexOf('-to'), greaterThan(args.indexOf('-i')));
      expect(args[args.indexOf('-to') + 1], '7.5');
    });

    test('rejects end before start', () {
      expect(
        () => FfmpegArgs.trim(input: 'a', output: 'b', startSec: 10, endSec: 4),
        throwsArgumentError,
      );
    });
  });

  group('merge', () {
    test('normalizes every input and concats video+audio', () {
      final args = FfmpegArgs.merge(
        inputs: ['a.mp4', 'b.mp4', 'c.mp4'],
        output: 'out.mp4',
      );
      expect(args.where((a) => a == '-i').length, 3);
      final filter = args[args.indexOf('-filter_complex') + 1];
      for (var i = 0; i < 3; i++) {
        expect(filter, contains('[$i:v]scale=1280:720'));
        expect(filter, contains('pad=1280:720:(ow-iw)/2:(oh-ih)/2'));
        expect(filter, contains('fps=30,setsar=1[v$i]'));
        expect(filter, contains('[$i:a]aresample=44100[a$i]'));
      }
      expect(filter, contains('[v0][a0][v1][a1][v2][a2]concat=n=3:v=1:a=1'));
      expect(args, containsAllInOrder(['-map', '[vout]', '-map', '[aout]']));
    });

    test('silent input gets a generated silent track', () {
      final args = FfmpegArgs.merge(
        inputs: ['a.mp4', 'silent.mp4'],
        output: 'out.mp4',
        hasAudio: [true, false],
        durationsSec: [10, 4.5],
      );
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('anullsrc=channel_layout=stereo'));
      expect(filter, contains('atrim=0:4.5'));
      expect(filter, isNot(contains('[1:a]aresample')));
    });

    test('silent input without duration throws', () {
      expect(
        () => FfmpegArgs.merge(
          inputs: ['a.mp4', 'b.mp4'],
          output: 'o.mp4',
          hasAudio: [true, false],
        ),
        throwsArgumentError,
      );
    });

    test('needs at least two inputs', () {
      expect(
        () => FfmpegArgs.merge(inputs: ['only.mp4'], output: 'o.mp4'),
        throwsArgumentError,
      );
    });
  });

  group('audioMix', () {
    test('replace maps new audio with its volume and -shortest', () {
      final args = FfmpegArgs.audioMix(
        videoInput: 'v.mp4',
        audioInput: 'song.mp3',
        output: 'out.mp4',
        mode: AudioMixMode.replace,
        newVolume: 0.8,
      );
      expect(args, containsAllInOrder(['-map', '0:v', '-map', '1:a']));
      expect(args, contains('volume=0.8'));
      expect(args, contains('-shortest'));
      expect(args, isNot(contains('-filter_complex')));
    });

    test('mix blends both volumes through amix', () {
      final args = FfmpegArgs.audioMix(
        videoInput: 'v.mp4',
        audioInput: 'song.mp3',
        output: 'out.mp4',
        mode: AudioMixMode.mix,
        originalVolume: 0.4,
        newVolume: 1.2,
        shortest: false,
      );
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('[0:a]volume=0.4[va]'));
      expect(filter, contains('[1:a]volume=1.2[aa]'));
      expect(filter, contains('amix=inputs=2'));
      expect(args, isNot(contains('-shortest')));
    });
  });

  group('speed', () {
    test('setpts and atempo use the same factor', () {
      final args = FfmpegArgs.speed(
        input: 'in.mp4',
        output: 'out.mp4',
        factor: 1.5,
      );
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('[0:v]setpts=PTS/1.5[vout]'));
      expect(filter, contains('[0:a]atempo=1.5[aout]'));
    });

    test('slow motion 0.5 and silent videos', () {
      final args = FfmpegArgs.speed(
        input: 'in.mp4',
        output: 'out.mp4',
        factor: 0.5,
        hasAudio: false,
      );
      expect(args, contains('setpts=PTS/0.5'));
      expect(args, contains('-an'));
      expect(args.join(' '), isNot(contains('atempo')));
    });

    test('atempo chain covers factors outside 0.5-2', () {
      expect(FfmpegArgs.atempoChain(4), 'atempo=2,atempo=2');
      expect(FfmpegArgs.atempoChain(0.25), 'atempo=0.5,atempo=0.5');
      expect(FfmpegArgs.atempoChain(1), 'atempo=1');
    });

    test('rejects out-of-range factor', () {
      expect(
        () => FfmpegArgs.speed(input: 'a', output: 'b', factor: 3),
        throwsArgumentError,
      );
    });
  });

  group('aspectPreset', () {
    test('9:16 pad-blur uses 720x1280 with blurred background', () {
      final args = FfmpegArgs.aspectPreset(
        input: 'in.mp4',
        output: 'out.mp4',
        preset: AspectPreset.vertical9x16,
        mode: AspectMode.padBlur,
      );
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('scale=720:1280'));
      expect(filter, contains('boxblur'));
      expect(filter, contains('overlay=(W-w)/2:(H-h)/2'));
      expect(args, contains('0:a?'));
    });

    test('1:1 crop is 1080x1080 and 16:9 is 1280x720', () {
      final square = FfmpegArgs.aspectPreset(
        input: 'in.mp4',
        output: 'out.mp4',
        preset: AspectPreset.square1x1,
        mode: AspectMode.crop,
      );
      expect(square.join(' '), contains('crop=1080:1080'));
      final wide = FfmpegArgs.aspectPreset(
        input: 'in.mp4',
        output: 'out.mp4',
        preset: AspectPreset.wide16x9,
        mode: AspectMode.crop,
      );
      expect(wide.join(' '), contains('scale=1280:720'));
      expect(wide.join(' '), contains('crop=1280:720'));
    });
  });

  group('watermarkOverlay', () {
    test('scales logo by video width, applies opacity and corner', () {
      final args = FfmpegArgs.watermarkOverlay(
        input: 'v.mp4',
        imageInput: 'logo.png',
        output: 'out.mp4',
        corner: WatermarkCorner.bottomRight,
        opacity: 0.6,
        sizePercent: 25,
        margin: 20,
      );
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('scale2ref=w=main_w*0.25'));
      expect(filter, contains('format=yuva420p,colorchannelmixer=aa=0.6'));
      expect(filter, contains('overlay=W-w-20:H-h-20'));
      // Both inputs present, logo second.
      expect(args.indexOf('v.mp4'), lessThan(args.indexOf('logo.png')));
    });

    test('top-left corner uses plain margin', () {
      final args = FfmpegArgs.watermarkOverlay(
        input: 'v.mp4',
        imageInput: 'logo.png',
        output: 'out.mp4',
        corner: WatermarkCorner.topLeft,
      );
      expect(args.join(' '), contains('overlay=24:24'));
    });
  });

  group('gif', () {
    test('single-pass palettegen/paletteuse with fps and scale', () {
      final args = FfmpegArgs.gif(
        input: 'in.mp4',
        output: 'out.gif',
        startSec: 2,
        durationSec: 3,
        fps: 12,
        width: 480,
      );
      expect(args.indexOf('-ss'), lessThan(args.indexOf('-i')));
      expect(args[args.indexOf('-t') + 1], '3');
      final filter = args[args.indexOf('-filter_complex') + 1];
      expect(filter, contains('fps=12,scale=480:-1:flags=lanczos,split'));
      expect(filter, contains('palettegen'));
      expect(filter, contains('paletteuse'));
      expect(args, containsAllInOrder(['-loop', '0', 'out.gif']));
    });
  });

  group('misc builders', () {
    test('extractAudioMp3 drops video and encodes mp3', () {
      final args = FfmpegArgs.extractAudioMp3(input: 'v.mp4', output: 'a.mp3');
      expect(args, containsAll(['-vn', 'libmp3lame', '192k']));
    });

    test('mute copies video without audio', () {
      final args = FfmpegArgs.mute(input: 'v.mp4', output: 'o.mp4');
      expect(args, containsAllInOrder(['-c:v', 'copy', '-an']));
    });

    test('compress never upscales and uses crf', () {
      final args = FfmpegArgs.compress(
        input: 'v.mp4',
        output: 'o.mp4',
        targetHeight: 480,
        crf: 28,
      );
      expect(args.join(' '), contains(r'scale=-2:min(480\,ih)'));
      expect(args, containsAllInOrder(['-crf', '28']));
      expect(
        () => FfmpegArgs.compress(input: 'v', output: 'o', targetHeight: 1080),
        throwsArgumentError,
      );
    });

    test('rotate modes map to transpose/flip filters', () {
      String filterOf(RotateMode m) {
        final a = FfmpegArgs.rotateFlip(input: 'v', output: 'o', mode: m);
        return a[a.indexOf('-vf') + 1];
      }

      expect(filterOf(RotateMode.cw90), 'transpose=1');
      expect(filterOf(RotateMode.ccw90), 'transpose=2');
      expect(filterOf(RotateMode.rotate180), 'hflip,vflip');
      expect(filterOf(RotateMode.flipHorizontal), 'hflip');
      expect(filterOf(RotateMode.flipVertical), 'vflip');
    });

    test('fade clamps to half the duration', () {
      final args = FfmpegArgs.fade(
        input: 'v.mp4',
        output: 'o.mp4',
        durationSec: 4,
        fadeSec: 3,
      );
      final vf = args[args.indexOf('-vf') + 1];
      expect(vf, contains('fade=t=in:st=0:d=1.95'));
      expect(vf, contains('fade=t=out:st=2.05:d=1.95'));
      expect(args.join(' '), contains('afade=t=in'));
    });

    test('volumeBoost gains with limiter, reverse flips both streams', () {
      final vol = FfmpegArgs.volumeBoost(
        input: 'v.mp4',
        output: 'o.mp4',
        factor: 2,
      );
      expect(vol.join(' '), contains('volume=2,alimiter=limit=0.95'));
      final rev = FfmpegArgs.reverse(input: 'v.mp4', output: 'o.mp4');
      expect(rev, containsAll(['reverse', 'areverse']));
    });

    test('extractFrame seeks and grabs one frame', () {
      final args = FfmpegArgs.extractFrame(
        input: 'v.mp4',
        output: 'f.jpg',
        atSec: 7.25,
      );
      expect(args.indexOf('-ss'), lessThan(args.indexOf('-i')));
      expect(args[args.indexOf('-ss') + 1], '7.25');
      expect(args, containsAllInOrder(['-frames:v', '1']));
    });

    test('empty paths are rejected', () {
      expect(
        () => FfmpegArgs.mute(input: '', output: 'o'),
        throwsArgumentError,
      );
      expect(
        () => FfmpegArgs.mute(input: 'v', output: ' '),
        throwsArgumentError,
      );
    });
  });
}
