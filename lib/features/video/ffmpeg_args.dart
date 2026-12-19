/// Pure FFmpeg argument-list builders for the Video Studio.
///
/// Every builder returns a `List<String>` ready for
/// `FFmpegKit.executeWithArgumentsAsync` — never a shell string — so paths
/// containing spaces or Arabic characters need no escaping at all.
///
/// Conventions:
/// * Every list starts with `-y` (overwrite the fresh output file).
/// * The caller passes the real output path as the last argument. The video
///   service passes [kOutputPlaceholder] instead and substitutes the actual
///   timestamped file it creates, so builders stay pure and testable.
/// * Video is re-encoded to H.264 (`libx264`, `yuv420p`) and audio to AAC
///   unless the operation is a pure stream copy (mute / audio replace /
///   volume), which keeps phone recordings fast and lossless.
library;

/// Token the video service replaces with the real output file path.
const String kOutputPlaceholder = '{output}';

enum AudioMixMode { replace, mix }

enum RotateMode { cw90, ccw90, rotate180, flipHorizontal, flipVertical }

enum AspectPreset {
  vertical9x16(720, 1280, '9:16 ريلز / تيك توك'),
  square1x1(1080, 1080, '1:1 بوست'),
  wide16x9(1280, 720, '16:9 يوتيوب');

  const AspectPreset(this.width, this.height, this.label);
  final int width;
  final int height;
  final String label;
}

enum AspectMode { crop, padBlur }

enum WatermarkCorner { topRight, topLeft, bottomRight, bottomLeft }

/// Output formats for the audio-convert tool.
enum AudioFormat {
  mp3('mp3', 'libmp3lame', true, 'MP3 — الأشهر'),
  m4a('m4a', 'aac', true, 'M4A — آيفون وأندرويد'),
  wav('wav', 'pcm_s16le', false, 'WAV — جودة كاملة، حجم كبير'),
  ogg('ogg', 'libvorbis', true, 'OGG — حجم صغير');

  const AudioFormat(this.ext, this.codec, this.lossy, this.label);
  final String ext;
  final String codec;
  final bool lossy;
  final String label;
}

/// Cinematic looks for the video filter tool.
enum CinemaFilter {
  bw('أبيض وأسود'),
  sepia('كلاسيك سيبيا'),
  invert('نيجاتيف'),
  vivid('ألوان حيوية'),
  warm('دافئ سينمائي');

  const CinemaFilter(this.label);
  final String label;
}

/// Output containers for the video-convert tool.
enum VideoContainer {
  mp4('mp4', 'MP4 — يشتغل في كل حتة'),
  mkv('mkv', 'MKV — مرن وعالي الجودة'),
  mov('mov', 'MOV — لأجهزة آبل والمونتاج');

  const VideoContainer(this.ext, this.label);
  final String ext;
  final String label;
}

class FfmpegArgs {
  FfmpegArgs._();

  // ---------------------------------------------------------------- helpers

  /// Formats a double for FFmpeg: `5`, `1.5`, `0.125` (no trailing zeros).
  static String num(double v) {
    var s = v.toStringAsFixed(3);
    if (s.contains('.')) {
      s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    }
    return s;
  }

  static void _checkPath(String path, String name) {
    if (path.trim().isEmpty) {
      throw ArgumentError.value(path, name, 'مسار الملف فاضي');
    }
  }

  static void _checkPositive(double v, String name) {
    if (v.isNaN || v.isInfinite || v <= 0) {
      throw ArgumentError.value(v, name, 'لازم تكون قيمة أكبر من صفر');
    }
  }

  /// Standard H.264 + AAC encode tail shared by most builders.
  static List<String> _encode({
    int crf = 20,
    String preset = 'veryfast',
    int audioBitrateK = 160,
    bool audio = true,
  }) => [
    '-c:v',
    'libx264',
    '-preset',
    preset,
    '-crf',
    '$crf',
    '-pix_fmt',
    'yuv420p',
    if (audio) ...['-c:a', 'aac', '-b:a', '${audioBitrateK}k'],
    '-movflags',
    '+faststart',
  ];

  /// Builds the `atempo` chain for a speed [factor]. A single `atempo`
  /// accepts 0.5–2.0, so wider factors are chained (e.g. 4 = atempo=2,2).
  static String atempoChain(double factor) {
    _checkPositive(factor, 'factor');
    final parts = <String>[];
    var rest = factor;
    while (rest > 2.0) {
      parts.add('atempo=2');
      rest /= 2.0;
    }
    while (rest < 0.5) {
      parts.add('atempo=0.5');
      rest /= 0.5;
    }
    parts.add('atempo=${num(rest)}');
    return parts.join(',');
  }

  // ------------------------------------------------------------------- trim

  /// Accurate trim from [startSec] to [endSec] (re-encoded).
  ///
  /// `-ss` goes *before* `-i` for fast keyframe seeking; FFmpeg then resets
  /// timestamps to zero, so `-to` after the input is the clip length
  /// (`end - start`), not the absolute end position.
  static List<String> trim({
    required String input,
    required String output,
    required double startSec,
    required double endSec,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (startSec < 0) {
      throw ArgumentError.value(startSec, 'startSec', 'البداية لا تكون سالبة');
    }
    if (endSec <= startSec) {
      throw ArgumentError('نهاية القص لازم تكون بعد البداية');
    }
    return [
      '-y',
      '-ss',
      num(startSec),
      '-i',
      input,
      '-to',
      num(endSec - startSec),
      ..._encode(),
      output,
    ];
  }

  // ------------------------------------------------------------------ merge

  /// Merges [inputs] into one video, normalizing every clip to
  /// [width]x[height] @ [fps] with letterbox padding and 44.1kHz audio, so
  /// clips from different phones concat cleanly.
  ///
  /// Inputs without an audio stream would break the concat filter. Pass
  /// [hasAudio] (from probing) plus [durationsSec]; silent inputs then get a
  /// generated silent track (`anullsrc` trimmed to the clip duration).
  /// When [hasAudio] is omitted every input is assumed to have audio.
  static List<String> merge({
    required List<String> inputs,
    required String output,
    int width = 1280,
    int height = 720,
    int fps = 30,
    List<bool>? hasAudio,
    List<double>? durationsSec,
  }) {
    _checkPath(output, 'output');
    if (inputs.length < 2) {
      throw ArgumentError('الدمج محتاج فيديوهين على الأقل');
    }
    for (final p in inputs) {
      _checkPath(p, 'inputs');
    }
    if (hasAudio != null && hasAudio.length != inputs.length) {
      throw ArgumentError('hasAudio لازم تكون بنفس عدد الفيديوهات');
    }
    if (durationsSec != null && durationsSec.length != inputs.length) {
      throw ArgumentError('durationsSec لازم تكون بنفس عدد الفيديوهات');
    }

    final filters = <String>[];
    final concatInputs = StringBuffer();
    for (var i = 0; i < inputs.length; i++) {
      filters.add(
        '[$i:v]scale=$width:$height:force_original_aspect_ratio=decrease,'
        'pad=$width:$height:(ow-iw)/2:(oh-ih)/2,fps=$fps,setsar=1[v$i]',
      );
      final silent = hasAudio != null && !hasAudio[i];
      if (silent) {
        final d = durationsSec?[i];
        if (d == null || d <= 0) {
          throw ArgumentError(
            'الفيديو رقم ${i + 1} بدون صوت ومحتاجين مدته لتوليد صوت صامت',
          );
        }
        filters.add(
          'anullsrc=channel_layout=stereo:sample_rate=44100,'
          'atrim=0:${num(d)},asetpts=PTS-STARTPTS[a$i]',
        );
      } else {
        filters.add('[$i:a]aresample=44100[a$i]');
      }
      concatInputs.write('[v$i][a$i]');
    }
    filters.add('${concatInputs}concat=n=${inputs.length}:v=1:a=1[vout][aout]');

    return [
      '-y',
      for (final p in inputs) ...['-i', p],
      '-filter_complex',
      filters.join(';'),
      '-map',
      '[vout]',
      '-map',
      '[aout]',
      ..._encode(),
      output,
    ];
  }

  // ------------------------------------------------------------------ audio

  /// Puts [audioInput] onto [videoInput].
  ///
  /// [AudioMixMode.replace] drops the original sound; [AudioMixMode.mix]
  /// blends both with independent volumes (the video must have an audio
  /// stream for mixing — probe first and fall back to replace).
  /// Video is stream-copied, so this is fast and lossless.
  static List<String> audioMix({
    required String videoInput,
    required String audioInput,
    required String output,
    required AudioMixMode mode,
    double originalVolume = 1.0,
    double newVolume = 1.0,
    bool shortest = true,
  }) {
    _checkPath(videoInput, 'videoInput');
    _checkPath(audioInput, 'audioInput');
    _checkPath(output, 'output');
    for (final (v, name) in [
      (originalVolume, 'originalVolume'),
      (newVolume, 'newVolume'),
    ]) {
      if (v < 0 || v > 3) {
        throw ArgumentError.value(v, name, 'مستوى الصوت من 0 إلى 3');
      }
    }

    final args = <String>['-y', '-i', videoInput, '-i', audioInput];
    if (mode == AudioMixMode.replace) {
      args.addAll([
        '-map',
        '0:v',
        '-map',
        '1:a',
        '-c:v',
        'copy',
        '-af',
        'volume=${num(newVolume)}',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
      ]);
    } else {
      args.addAll([
        '-filter_complex',
        '[0:a]volume=${num(originalVolume)}[va];'
            '[1:a]volume=${num(newVolume)}[aa];'
            '[va][aa]amix=inputs=2:duration=first:dropout_transition=0[aout]',
        '-map',
        '0:v',
        '-map',
        '[aout]',
        '-c:v',
        'copy',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
      ]);
    }
    if (shortest) args.add('-shortest');
    args.addAll(['-movflags', '+faststart', output]);
    return args;
  }

  /// Extracts the audio track as a 192kbps MP3.
  static List<String> extractAudioMp3({
    required String input,
    required String output,
    int bitrateK = 192,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (bitrateK < 64 || bitrateK > 320) {
      throw ArgumentError.value(bitrateK, 'bitrateK', 'من 64 إلى 320');
    }
    return [
      '-y',
      '-i',
      input,
      '-vn',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateK}k',
      output,
    ];
  }

  /// Removes the audio track entirely (video stream-copied).
  static List<String> mute({required String input, required String output}) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    return [
      '-y',
      '-i',
      input,
      '-map',
      '0:v',
      '-c:v',
      'copy',
      '-an',
      '-movflags',
      '+faststart',
      output,
    ];
  }

  /// Multiplies the audio level by [factor] (1–3 in the UI). A limiter
  /// after the gain prevents harsh clipping. Video is stream-copied.
  static List<String> volumeBoost({
    required String input,
    required String output,
    required double factor,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (factor <= 0 || factor > 4) {
      throw ArgumentError.value(factor, 'factor', 'معامل الصوت من 0 إلى 4');
    }
    return [
      '-y',
      '-i',
      input,
      '-map',
      '0:v',
      '-map',
      '0:a',
      '-c:v',
      'copy',
      '-af',
      'volume=${num(factor)},alimiter=limit=0.95',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      output,
    ];
  }

  // ------------------------------------------------------------------ speed

  /// Changes playback speed (0.5 slow-motion … 2.0 fast) for picture and
  /// sound together. Pass [hasAudio] false (from probing) for silent
  /// videos so no audio filter is applied.
  static List<String> speed({
    required String input,
    required String output,
    required double factor,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (factor < 0.5 || factor > 2.0) {
      throw ArgumentError.value(factor, 'factor', 'السرعة من 0.5 إلى 2');
    }
    if (!hasAudio) {
      return [
        '-y',
        '-i',
        input,
        '-vf',
        'setpts=PTS/${num(factor)}',
        '-an',
        ..._encode(audio: false),
        output,
      ];
    }
    return [
      '-y',
      '-i',
      input,
      '-filter_complex',
      '[0:v]setpts=PTS/${num(factor)}[vout];'
          '[0:a]${atempoChain(factor)}[aout]',
      '-map',
      '[vout]',
      '-map',
      '[aout]',
      ..._encode(),
      output,
    ];
  }

  // --------------------------------------------------------------- compress

  /// Downscales to [targetHeight] (720 or 480; never upscales) and
  /// re-encodes at [crf] (higher = smaller file, lower quality).
  static List<String> compress({
    required String input,
    required String output,
    required int targetHeight,
    int crf = 26,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (targetHeight != 720 && targetHeight != 480) {
      throw ArgumentError.value(
        targetHeight,
        'targetHeight',
        'الجودة 720 أو 480 بس',
      );
    }
    if (crf < 16 || crf > 36) {
      throw ArgumentError.value(crf, 'crf', 'من 16 إلى 36');
    }
    return [
      '-y',
      '-i', input,
      // min() keeps small videos from being upscaled; the comma inside the
      // expression must be escaped for the filtergraph parser.
      '-vf', 'scale=-2:min($targetHeight\\,ih)',
      ..._encode(crf: crf, audioBitrateK: 128),
      output,
    ];
  }

  // ----------------------------------------------------------------- rotate

  static List<String> rotateFlip({
    required String input,
    required String output,
    required RotateMode mode,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    final filter = switch (mode) {
      RotateMode.cw90 => 'transpose=1',
      RotateMode.ccw90 => 'transpose=2',
      RotateMode.rotate180 => 'hflip,vflip',
      RotateMode.flipHorizontal => 'hflip',
      RotateMode.flipVertical => 'vflip',
    };
    return [
      '-y',
      '-i',
      input,
      '-vf',
      filter,
      ..._encode(audio: false),
      '-c:a',
      'copy',
      output,
    ];
  }

  // ------------------------------------------------------- frame & GIF etc.

  /// Grabs one frame at [atSec] as a high-quality JPEG.
  static List<String> extractFrame({
    required String input,
    required String output,
    required double atSec,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (atSec < 0) {
      throw ArgumentError.value(atSec, 'atSec', 'اللحظة لا تكون سالبة');
    }
    return [
      '-y',
      '-ss',
      num(atSec),
      '-i',
      input,
      '-frames:v',
      '1',
      '-q:v',
      '2',
      output,
    ];
  }

  /// Converts a clip to an animated GIF with a generated color palette
  /// (single pass: split → palettegen / paletteuse) for much better colors
  /// than the default GIF encoder.
  static List<String> gif({
    required String input,
    required String output,
    required double startSec,
    required double durationSec,
    int fps = 12,
    int width = 480,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (startSec < 0) {
      throw ArgumentError.value(startSec, 'startSec', 'البداية لا تكون سالبة');
    }
    _checkPositive(durationSec, 'durationSec');
    if (fps < 5 || fps > 30) {
      throw ArgumentError.value(fps, 'fps', 'من 5 إلى 30');
    }
    if (width < 120 || width > 1280) {
      throw ArgumentError.value(width, 'width', 'من 120 إلى 1280');
    }
    return [
      '-y',
      '-ss',
      num(startSec),
      '-i',
      input,
      '-t',
      num(durationSec),
      '-filter_complex',
      '[0:v]fps=$fps,scale=$width:-1:flags=lanczos,split[s0][s1];'
          '[s0]palettegen=max_colors=128[p];'
          '[s1][p]paletteuse=dither=bayer[vout]',
      '-map',
      '[vout]',
      '-loop',
      '0',
      output,
    ];
  }

  /// Reframes the video to a social [preset]. [AspectMode.crop] fills the
  /// frame and cuts the overflow; [AspectMode.padBlur] keeps the whole
  /// picture over a blurred copy of itself (the classic Reels look).
  static List<String> aspectPreset({
    required String input,
    required String output,
    required AspectPreset preset,
    required AspectMode mode,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    final w = preset.width;
    final h = preset.height;
    final filter = switch (mode) {
      AspectMode.crop =>
        '[0:v]scale=$w:$h:force_original_aspect_ratio=increase,'
            'crop=$w:$h,setsar=1[vout]',
      AspectMode.padBlur =>
        '[0:v]split[bg][fg];'
            '[bg]scale=$w:$h:force_original_aspect_ratio=increase,'
            'crop=$w:$h,boxblur=20:5[bg2];'
            '[fg]scale=$w:$h:force_original_aspect_ratio=decrease[fg2];'
            '[bg2][fg2]overlay=(W-w)/2:(H-h)/2,setsar=1[vout]',
    };
    return [
      '-y',
      '-i', input,
      '-filter_complex', filter,
      '-map', '[vout]',
      '-map', '0:a?', // optional: keep audio when present
      ..._encode(audio: false),
      '-c:a', 'copy',
      output,
    ];
  }

  /// Smooth fade-in + fade-out for picture and sound. [fadeSec] is clamped
  /// to just under half the [durationSec] so short clips still work.
  static List<String> fade({
    required String input,
    required String output,
    required double durationSec,
    required double fadeSec,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    _checkPositive(durationSec, 'durationSec');
    _checkPositive(fadeSec, 'fadeSec');
    final f = fadeSec.clamp(0.1, durationSec / 2 - 0.05).toDouble();
    final outStart = durationSec - f;
    return [
      '-y',
      '-i',
      input,
      '-vf',
      'fade=t=in:st=0:d=${num(f)},fade=t=out:st=${num(outStart)}:d=${num(f)}',
      if (hasAudio) ...[
        '-af',
        'afade=t=in:st=0:d=${num(f)},'
            'afade=t=out:st=${num(outStart)}:d=${num(f)}',
      ] else
        '-an',
      ..._encode(audio: hasAudio),
      output,
    ];
  }

  /// Plays the video backwards (picture and sound). FFmpeg buffers the
  /// whole clip in RAM, so very long videos may be slow or fail — the UI
  /// warns about that.
  static List<String> reverse({
    required String input,
    required String output,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    return [
      '-y',
      '-i',
      input,
      '-vf',
      'reverse',
      if (hasAudio) ...['-af', 'areverse'] else '-an',
      ..._encode(audio: hasAudio),
      output,
    ];
  }

  /// Overlays a logo image in one corner. [sizePercent] is the logo width
  /// as a percentage of the video width (via `scale2ref`, preserving the
  /// logo's aspect), [opacity] 0–1, [margin] pixels from the edges.
  static List<String> watermarkOverlay({
    required String input,
    required String imageInput,
    required String output,
    WatermarkCorner corner = WatermarkCorner.bottomRight,
    double opacity = 0.85,
    double sizePercent = 20,
    int margin = 24,
  }) {
    _checkPath(input, 'input');
    _checkPath(imageInput, 'imageInput');
    _checkPath(output, 'output');
    if (opacity <= 0 || opacity > 1) {
      throw ArgumentError.value(opacity, 'opacity', 'الشفافية من 0 إلى 1');
    }
    if (sizePercent < 3 || sizePercent > 60) {
      throw ArgumentError.value(sizePercent, 'sizePercent', 'من 3 إلى 60');
    }
    if (margin < 0) {
      throw ArgumentError.value(margin, 'margin', 'الهامش لا يكون سالبًا');
    }
    final ratio = num(sizePercent / 100);
    final position = switch (corner) {
      WatermarkCorner.topRight => 'W-w-$margin:$margin',
      WatermarkCorner.topLeft => '$margin:$margin',
      WatermarkCorner.bottomRight => 'W-w-$margin:H-h-$margin',
      WatermarkCorner.bottomLeft => '$margin:H-h-$margin',
    };
    return [
      '-y',
      '-i',
      input,
      '-i',
      imageInput,
      '-filter_complex',
      '[1:v][0:v]scale2ref=w=main_w*$ratio:h=main_w*$ratio*ih/iw[wm0][base];'
          '[wm0]format=yuva420p,colorchannelmixer=aa=${num(opacity)}[wm];'
          '[base][wm]overlay=$position[vout]',
      '-map',
      '[vout]',
      '-map',
      '0:a?',
      ..._encode(audio: false),
      '-c:a',
      'copy',
      output,
    ];
  }

  // ------------------------------------------------------------- v2: crop
  /// Crops a percentage off each side of the picture (0–45% per side,
  /// opposite sides together must stay under 90%). Dimensions are forced
  /// even for H.264. Audio is stream-copied when present.
  static List<String> crop({
    required String input,
    required String output,
    double leftPct = 0,
    double rightPct = 0,
    double topPct = 0,
    double bottomPct = 0,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    for (final (v, name) in [
      (leftPct, 'leftPct'),
      (rightPct, 'rightPct'),
      (topPct, 'topPct'),
      (bottomPct, 'bottomPct'),
    ]) {
      if (v.isNaN || v < 0 || v > 45) {
        throw ArgumentError.value(v, name, 'نسبة القص من 0 إلى 45');
      }
    }
    if (leftPct + rightPct >= 90 || topPct + bottomPct >= 90) {
      throw ArgumentError('مجموع القص من جهتين متقابلتين لازم يكون أقل من 90%');
    }
    final wFrac = num(1 - (leftPct + rightPct) / 100);
    final hFrac = num(1 - (topPct + bottomPct) / 100);
    final xFrac = num(leftPct / 100);
    final yFrac = num(topPct / 100);
    return [
      '-y',
      '-i',
      input,
      '-vf',
      'crop=w=trunc(iw*$wFrac/2)*2:h=trunc(ih*$hFrac/2)*2'
          ':x=iw*$xFrac:y=ih*$yFrac',
      ..._encode(audio: false),
      if (hasAudio) ...['-c:a', 'copy'] else '-an',
      output,
    ];
  }

  // -------------------------------------------------------------- v2: fps
  /// Changes the frame rate to [fps] (frames are dropped/duplicated,
  /// duration and audio stay the same).
  static List<String> frameRate({
    required String input,
    required String output,
    required int fps,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (fps < 1 || fps > 120) {
      throw ArgumentError.value(fps, 'fps', 'من 1 إلى 120');
    }
    return [
      '-y',
      '-i',
      input,
      '-vf',
      'fps=$fps',
      ..._encode(audio: false),
      if (hasAudio) ...['-c:a', 'copy'] else '-an',
      output,
    ];
  }

  // ---------------------------------------------------------- v2: enhance
  /// Picture enhancement: [brightness] -0.5..0.5, [contrast] 0.5..1.5,
  /// [saturation] 0..2 (1 = unchanged), optional sharpening and denoise.
  static List<String> enhance({
    required String input,
    required String output,
    double brightness = 0,
    double contrast = 1,
    double saturation = 1,
    bool sharpen = false,
    bool denoise = false,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (brightness < -0.5 || brightness > 0.5) {
      throw ArgumentError.value(brightness, 'brightness', 'من -0.5 إلى 0.5');
    }
    if (contrast < 0.5 || contrast > 1.5) {
      throw ArgumentError.value(contrast, 'contrast', 'من 0.5 إلى 1.5');
    }
    if (saturation < 0 || saturation > 2) {
      throw ArgumentError.value(saturation, 'saturation', 'من 0 إلى 2');
    }
    final filters = <String>[
      if (denoise) 'hqdn3d=4:3:6:4.5',
      'eq=brightness=${num(brightness)}:contrast=${num(contrast)}'
          ':saturation=${num(saturation)}',
      if (sharpen) 'unsharp=5:5:0.8:5:5:0.0',
    ];
    return [
      '-y',
      '-i',
      input,
      '-vf',
      filters.join(','),
      ..._encode(audio: false),
      if (hasAudio) ...['-c:a', 'copy'] else '-an',
      output,
    ];
  }

  // ------------------------------------------------------------- v2: loop
  /// Repeats the whole clip [times] times in total (2–10) by re-encoding
  /// through the concat filter, so any codec/container works.
  static List<String> loop({
    required String input,
    required String output,
    required int times,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (times < 2 || times > 10) {
      throw ArgumentError.value(times, 'times', 'من 2 إلى 10');
    }
    final args = <String>['-y'];
    for (var i = 0; i < times; i++) {
      args.addAll(['-i', input]);
    }
    final parts = <String>[
      for (var i = 0; i < times; i++) hasAudio ? '[$i:v][$i:a]' : '[$i:v]',
    ];
    final filter =
        '${parts.join()}concat=n=$times:v=1:a=${hasAudio ? 1 : 0}'
        '${hasAudio ? '[vout][aout]' : '[vout]'}';
    args.addAll([
      '-filter_complex',
      filter,
      '-map',
      '[vout]',
      if (hasAudio) ...['-map', '[aout]'],
      ..._encode(audio: hasAudio),
      output,
    ]);
    return args;
  }

  // ------------------------------------------------------- v2: audio trim
  /// Cuts [startSec]..[endSec] out of an audio file, saved as MP3.
  static List<String> audioTrim({
    required String input,
    required String output,
    required double startSec,
    required double endSec,
    int bitrateK = 192,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (startSec < 0) {
      throw ArgumentError.value(startSec, 'startSec', 'البداية لا تكون سالبة');
    }
    if (endSec <= startSec) {
      throw ArgumentError('النهاية لازم تكون بعد البداية');
    }
    if (bitrateK < 64 || bitrateK > 320) {
      throw ArgumentError.value(bitrateK, 'bitrateK', 'من 64 إلى 320');
    }
    return [
      '-y',
      '-ss',
      num(startSec),
      '-i',
      input,
      '-to',
      num(endSec - startSec),
      '-vn',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateK}k',
      output,
    ];
  }

  // ------------------------------------------------------ v2: audio merge
  /// Concatenates 2+ audio files into one MP3 (sample rates unified).
  static List<String> audioMerge({
    required List<String> inputs,
    required String output,
    int bitrateK = 192,
  }) {
    if (inputs.length < 2) {
      throw ArgumentError.value(inputs, 'inputs', 'اختر ملفين صوت على الأقل');
    }
    for (final i in inputs) {
      _checkPath(i, 'inputs');
    }
    _checkPath(output, 'output');
    if (bitrateK < 64 || bitrateK > 320) {
      throw ArgumentError.value(bitrateK, 'bitrateK', 'من 64 إلى 320');
    }
    final args = <String>['-y'];
    for (final i in inputs) {
      args.addAll(['-i', i]);
    }
    final filters = <String>[
      for (var i = 0; i < inputs.length; i++) '[$i:a]aresample=44100[a$i]',
      '${[for (var i = 0; i < inputs.length; i++) '[a$i]'].join()}'
          'concat=n=${inputs.length}:v=0:a=1[aout]',
    ];
    args.addAll([
      '-filter_complex',
      filters.join(';'),
      '-map',
      '[aout]',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateK}k',
      output,
    ]);
    return args;
  }

  // ---------------------------------------------------- v2: audio convert
  /// Converts an audio file to [format] (mp3/m4a/wav/ogg).
  static List<String> audioConvert({
    required String input,
    required String output,
    required AudioFormat format,
    int bitrateK = 192,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (bitrateK < 64 || bitrateK > 320) {
      throw ArgumentError.value(bitrateK, 'bitrateK', 'من 64 إلى 320');
    }
    return [
      '-y',
      '-i',
      input,
      '-vn',
      '-c:a',
      format.codec,
      if (format.lossy) ...['-b:a', '${bitrateK}k'],
      output,
    ];
  }

  // ------------------------------------------------------------ v3 tools

  /// Boomerang: forward then reverse, seamlessly looped (Instagram style).
  /// Audio (when present) is reversed and concatenated the same way.
  static List<String> boomerang({
    required String input,
    required String output,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    final filter = hasAudio
        ? '[0:v]split[va][vb];[vb]reverse[vr];'
              '[va][vr]concat=n=2:v=1:a=0[vout];'
              '[0:a]asplit[aa][ab];[ab]areverse[ar];'
              '[aa][ar]concat=n=2:v=0:a=1[aout]'
        : '[0:v]split[va][vb];[vb]reverse[vr];'
              '[va][vr]concat=n=2:v=1:a=0[vout]';
    return [
      '-y',
      '-i',
      input,
      '-filter_complex',
      filter,
      '-map',
      '[vout]',
      if (hasAudio) ...['-map', '[aout]'] else '-an',
      ..._encode(audio: hasAudio),
      output,
    ];
  }

  /// Loudness normalization to broadcast standard (EBU R128, -16 LUFS —
  /// the level YouTube/Spotify target). Video is stream-copied (fast,
  /// lossless picture); only audio is re-encoded.
  static List<String> loudnorm({
    required String input,
    required String output,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    return [
      '-y',
      '-i',
      input,
      '-map',
      '0:v?',
      '-map',
      '0:a',
      '-c:v',
      'copy',
      '-af',
      'loudnorm=I=-16:TP=-1.5:LRA=11',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      output,
    ];
  }

  /// Contact sheet: one image with a [cols]x[rows] grid of frames spread
  /// evenly across the whole video. [durationSec] comes from probing.
  static List<String> contactSheet({
    required String input,
    required String output,
    required double durationSec,
    int cols = 3,
    int rows = 3,
    int thumbWidth = 360,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    _checkPositive(durationSec, 'durationSec');
    if (cols < 2 || cols > 6 || rows < 2 || rows > 6) {
      throw ArgumentError('الشبكة من 2×2 إلى 6×6');
    }
    if (thumbWidth < 160 || thumbWidth > 640) {
      throw ArgumentError.value(thumbWidth, 'thumbWidth', 'من 160 إلى 640');
    }
    final count = cols * rows;
    // Sample slightly faster than needed so the tile always fills, then
    // keep exactly one tiled frame.
    final fps = num(count / durationSec * 1.05);
    return [
      '-y',
      '-i',
      input,
      '-vf',
      'fps=$fps,scale=$thumbWidth:-2,'
          'tile=${cols}x$rows:margin=10:padding=10:color=0x12172B',
      '-frames:v',
      '1',
      '-q:v',
      '3',
      output,
    ];
  }

  /// Waveform picture of the audio track (for covers / sharing).
  static List<String> waveformImage({
    required String input,
    required String output,
    int width = 1600,
    int height = 600,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (width < 400 || width > 2400 || height < 200 || height > 1200) {
      throw ArgumentError('أبعاد صورة الموجة غير صحيحة');
    }
    return [
      '-y',
      '-i',
      input,
      '-filter_complex',
      '[0:a]aformat=channel_layouts=mono,'
          'showwavespic=s=${width}x$height:colors=0x7C4DFF|0x00D4FF,'
          'pad=iw+40:ih+40:20:20:color=0x12172B[vout]',
      '-map',
      '[vout]',
      '-frames:v',
      '1',
      output,
    ];
  }

  /// One-tap cinematic look applied to the whole video.
  static List<String> cinemaFilter({
    required String input,
    required String output,
    required CinemaFilter filter,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    final vf = switch (filter) {
      CinemaFilter.bw => 'hue=s=0,eq=contrast=1.08',
      CinemaFilter.sepia =>
        'colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131',
      CinemaFilter.invert => 'negate',
      CinemaFilter.vivid => 'eq=saturation=1.55:contrast=1.12:brightness=0.02',
      CinemaFilter.warm => 'colorbalance=rs=0.12:gs=0.02:bs=-0.12,eq=saturation=1.15:contrast=1.05',
    };
    return [
      '-y',
      '-i',
      input,
      '-vf',
      vf,
      ..._encode(audio: false),
      if (hasAudio) ...['-c:a', 'copy'] else '-an',
      output,
    ];
  }

  /// Converts any video to MP4/MKV/MOV (H.264 + AAC, faststart where the
  /// container supports it).
  static List<String> convertVideo({
    required String input,
    required String output,
    required VideoContainer format,
    bool hasAudio = true,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    return [
      '-y',
      '-i',
      input,
      '-map',
      '0:v:0',
      if (hasAudio) ...['-map', '0:a:0?'] else '-an',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '20',
      '-pix_fmt',
      'yuv420p',
      if (hasAudio) ...['-c:a', 'aac', '-b:a', '160k'],
      if (format != VideoContainer.mkv) ...['-movflags', '+faststart'],
      output,
    ];
  }

  /// Voice-recording cleanup: rumble cut + FFT noise reduction.
  /// [strengthDb] 6 (gentle) .. 24 (aggressive).
  static List<String> audioDenoise({
    required String input,
    required String output,
    int strengthDb = 14,
    int bitrateK = 192,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (strengthDb < 6 || strengthDb > 24) {
      throw ArgumentError.value(strengthDb, 'strengthDb', 'من 6 إلى 24');
    }
    if (bitrateK < 64 || bitrateK > 320) {
      throw ArgumentError.value(bitrateK, 'bitrateK', 'من 64 إلى 320');
    }
    return [
      '-y',
      '-i',
      input,
      '-vn',
      '-af',
      'highpass=f=80,afftdn=nr=$strengthDb:nf=-28,'
          'loudnorm=I=-16:TP=-1.5:LRA=11',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateK}k',
      output,
    ];
  }

  /// Removes long silences from a voice recording. [thresholdDb] is the
  /// level below which audio counts as silence (-30 loud room .. -55
  /// quiet room); pauses shorter than [keepPauseSec] are kept natural.
  static List<String> audioRemoveSilence({
    required String input,
    required String output,
    int thresholdDb = -42,
    double keepPauseSec = 0.35,
    int bitrateK = 192,
  }) {
    _checkPath(input, 'input');
    _checkPath(output, 'output');
    if (thresholdDb < -60 || thresholdDb > -25) {
      throw ArgumentError.value(thresholdDb, 'thresholdDb', 'من -60 إلى -25');
    }
    if (keepPauseSec < 0.1 || keepPauseSec > 2) {
      throw ArgumentError.value(keepPauseSec, 'keepPauseSec', 'من 0.1 إلى 2');
    }
    if (bitrateK < 64 || bitrateK > 320) {
      throw ArgumentError.value(bitrateK, 'bitrateK', 'من 64 إلى 320');
    }
    final t = '${thresholdDb}dB';
    final d = num(keepPauseSec);
    return [
      '-y',
      '-i',
      input,
      '-vn',
      '-af',
      'silenceremove=start_periods=1:start_duration=$d:start_threshold=$t'
          ':stop_periods=-1:stop_duration=$d:stop_threshold=$t',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateK}k',
      output,
    ];
  }
}
