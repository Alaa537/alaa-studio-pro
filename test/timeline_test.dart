import 'package:alaa_studio_pro/features/video/tools/timeline_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatPrecise', () {
    test('formats minutes, seconds and tenths', () {
      expect(formatPrecise(0), '0:00.0');
      expect(formatPrecise(5.26), '0:05.3');
      expect(formatPrecise(65.04), '1:05.0');
      expect(formatPrecise(600), '10:00.0');
    });

    test('formats hours and clamps negatives', () {
      expect(formatPrecise(3723.45), '1:02:03.5');
      expect(formatPrecise(-3), '0:00.0');
    });
  });

  group('snapSeconds', () {
    test('snaps to half-second marks within the threshold', () {
      expect(snapSeconds(2.44, 30), 2.5);
      expect(snapSeconds(2.56, 30), 2.5);
      expect(snapSeconds(2.0, 30), 2.0);
    });

    test('leaves values far from a mark untouched', () {
      expect(snapSeconds(2.25, 30), 2.25);
      expect(snapSeconds(2.31, 30), 2.31);
    });

    test('snaps to the file edges', () {
      expect(snapSeconds(0.08, 30), 0);
      expect(snapSeconds(29.93, 30), 30);
    });

    test('clamps outside values and handles zero duration', () {
      expect(snapSeconds(-1, 30), 0);
      expect(snapSeconds(99, 30), 30);
      expect(snapSeconds(5, 0), 0);
    });

    test('supports a custom step', () {
      expect(snapSeconds(2.9, 30, step: 1, thresholdSec: 0.2), 3);
      expect(snapSeconds(2.7, 30, step: 1, thresholdSec: 0.2), 2.7);
    });
  });

  group('clampSelection', () {
    test('keeps a valid selection as-is', () {
      expect(clampSelection(2, 8, 30), const TrimSelection(2, 8));
    });

    test('clamps into the media bounds', () {
      expect(clampSelection(-5, 99, 30), const TrimSelection(0, 30));
    });

    test('enforces the minimum length', () {
      final sel = clampSelection(10, 10.05, 30);
      expect(sel.durationSec, closeTo(kMinTrimSec, 0.0001));
      expect(sel.startSec, 10);
    });

    test('minimum length never exceeds a very short clip', () {
      final sel = clampSelection(0, 0, 0.1);
      expect(sel, const TrimSelection(0, 0.1));
    });

    test('zero duration gives an empty selection', () {
      expect(clampSelection(1, 2, 0), const TrimSelection(0, 0));
    });
  });

  group('moveStart / moveEnd', () {
    const sel = TrimSelection(5, 15);

    test('moves handles with snapping by default', () {
      expect(moveStart(sel, 3.46, 30).startSec, 3.5);
      expect(moveEnd(sel, 20.56, 30).endSec, 20.5);
    });

    test('can move without snapping', () {
      expect(moveStart(sel, 3.46, 30, snap: false).startSec, 3.46);
    });

    test('start cannot cross the end minus minimum length', () {
      final moved = moveStart(sel, 29, 30);
      expect(moved.endSec, 15);
      expect(moved.startSec, closeTo(15 - kMinTrimSec, 0.0001));
    });

    test('end cannot cross the start plus minimum length', () {
      final moved = moveEnd(sel, 0, 30);
      expect(moved.startSec, 5);
      expect(moved.endSec, closeTo(5 + kMinTrimSec, 0.0001));
    });

    test('handles clamp to the file edges', () {
      expect(moveStart(sel, -4, 30).startSec, 0);
      expect(moveEnd(sel, 99, 30).endSec, 30);
    });
  });

  group('filmstrip planning', () {
    test('frame count is bounded between 8 and 20', () {
      expect(frameCountFor(0), 0);
      expect(frameCountFor(3), 8);
      expect(frameCountFor(20), 10);
      expect(frameCountFor(3600), 20);
    });

    test('frame times are the centres of equal slices', () {
      expect(frameTimes(10, 5), [1, 3, 5, 7, 9]);
      expect(frameTimes(0, 5), isEmpty);
      expect(frameTimes(10, 0), isEmpty);
    });

    test('frame file names are zero-padded and ordered', () {
      expect(frameFileName(0), 'frame_001.jpg');
      expect(frameFileName(9), 'frame_010.jpg');
      expect(frameFileName(19), 'frame_020.jpg');
    });

    test('filmstrip args sample evenly and cap the frame count', () {
      final args = filmstripArgs(
        input: '/v/clip.mp4',
        outputPattern: '/cache/frame_%03d.jpg',
        durationSec: 20,
        count: 10,
      );
      expect(args.first, '-y');
      expect(args, contains('/v/clip.mp4'));
      expect(args.last, '/cache/frame_%03d.jpg');
      final vf = args[args.indexOf('-vf') + 1];
      expect(vf, 'fps=0.5,scale=96:-2');
      expect(args[args.indexOf('-frames:v') + 1], '10');
    });
  });

  group('waveform + preview args', () {
    test('waveform strip renders one wide image', () {
      final args = waveformStripArgs(input: '/a/song.mp3', output: '/c/w.png');
      expect(args.last, '/c/w.png');
      final fc = args[args.indexOf('-filter_complex') + 1];
      expect(fc, contains('showwavespic=s=1200x160'));
      expect(args[args.indexOf('-frames:v') + 1], '1');
    });

    test('vfFromArgs extracts the filter chain', () {
      expect(vfFromArgs(['-y', '-i', 'a', '-vf', 'hue=s=0', 'out']), 'hue=s=0');
      expect(vfFromArgs(['-y', '-i', 'a', 'out']), isNull);
      expect(vfFromArgs(['-vf']), isNull);
    });

    test('preview frame applies the filter then scales', () {
      final args = previewFrameArgs(
        input: '/v/clip.mp4',
        output: '/c/p.jpg',
        atSec: 12.5,
        vf: 'hue=s=0,eq=contrast=1.08',
      );
      expect(args[args.indexOf('-ss') + 1], '12.5');
      expect(
        args[args.indexOf('-vf') + 1],
        'hue=s=0,eq=contrast=1.08,scale=640:-2',
      );
      expect(args.last, '/c/p.jpg');
    });

    test('preview frame without a filter only scales', () {
      final args = previewFrameArgs(
        input: '/v/clip.mp4',
        output: '/c/p.jpg',
        atSec: -2,
        vf: null,
      );
      expect(args[args.indexOf('-ss') + 1], '0');
      expect(args[args.indexOf('-vf') + 1], 'scale=640:-2');
    });
  });

  group('cache naming', () {
    test('same file version gives the same key', () {
      expect(
        cacheKeyFor('/v/clip.mp4', 1234, 5678),
        cacheKeyFor('/v/clip.mp4', 1234, 5678),
      );
    });

    test('changed size or mtime gives a different key', () {
      final base = cacheKeyFor('/v/clip.mp4', 1234, 5678);
      expect(cacheKeyFor('/v/clip.mp4', 9999, 5678), isNot(base));
      expect(cacheKeyFor('/v/clip.mp4', 1234, 9999), isNot(base));
      expect(cacheKeyFor('/v/other.mp4', 1234, 5678), isNot(base));
    });

    test('key is a safe folder name', () {
      final key = cacheKeyFor('/مسار/فيديو عربي.mp4', 1, 2);
      expect(key, matches(RegExp(r'^m[0-9a-f]{8}$')));
    });

    test('preview file name depends on filter and moment', () {
      final a = previewFileName('hue=s=0', 5.0);
      expect(a, previewFileName('hue=s=0', 5.04));
      expect(a, isNot(previewFileName('negate', 5.0)));
      expect(a, isNot(previewFileName('hue=s=0', 6.0)));
      expect(a, endsWith('.jpg'));
    });
  });
}
