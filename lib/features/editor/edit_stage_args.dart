part of 'edit_compiler.dart';

/// بناء أوامر مرحلة واحدة. المدخل 0 هو المصدر (full/base) أو الملف
/// المؤقت (finishing)، ثم صور العناصر، ثم الموسيقى أخيرًا.
List<String> _stageArgs(
  EditProject p,
  EditSourceFacts f,
  EditExportOptions options, {
  required _Phase phase,
  required String outputPath,
  required Map<String, String> overlayPaths,
  required Map<String, int> overlayWidths,
  required int outW,
  required int outH,
}) {
  final outDur = p.outputDurationSec;
  final withElements = phase != _Phase.base;
  final withMusic = phase != _Phase.base && p.music != null;
  final needAudio = f.hasAudio || p.music != null;
  final elements = withElements
      ? [
          for (final e in p.elements)
            if ((overlayPaths[e.id] ?? e.imagePath) != null) e,
        ]
      : const <EditElement>[];

  final args = <String>['-y', '-i', p.sourcePath];
  // في مرحلة الإنهاء المدخل 0 هو المؤقت، ويمرَّر مساره مكان sourcePath
  // من المنفّذ عبر نسخة مشروع مؤقتة — انظر edit_export.
  for (final e in elements) {
    args.addAll([
      '-loop', '1', '-framerate', '${options.fps}',
      '-i', overlayPaths[e.id] ?? e.imagePath!,
    ]);
  }
  int? musicIndex;
  if (withMusic) {
    musicIndex = 1 + elements.length;
    if (p.music!.loop) args.addAll(['-stream_loop', '-1']);
    args.addAll(['-i', p.music!.path]);
  }

  final graph = <String>[];
  String videoLabel;
  String? audioLabel;

  if (phase == _Phase.finishing) {
    graph.add('[0:v]setsar=1,format=yuv420p[vbase]');
    videoLabel = 'vbase';
    if (needAudio) {
      if (f.hasAudio || p.music == null) {
        graph.add(
          '[0:a]aresample=44100,'
          'aformat=sample_fmts=fltp:channel_layouts=stereo[abase]',
        );
      } else {
        graph.add(silentClipChain(outDur, 'abase'));
      }
      audioLabel = 'abase';
    }
  } else {
    for (var i = 0; i < p.clips.length; i++) {
      graph.add(clipVideoChain(p.clips[i], options.fps, 'v$i'));
      if (needAudio) {
        graph.add(
          f.hasAudio
              ? clipAudioChain(
                  p.clips[i],
                  'a$i',
                  sampleRate: f.sampleRate,
                )
              : silentClipChain(p.clips[i].outputDurationSec, 'a$i'),
        );
      }
    }
    final concatInputs = [
      for (var i = 0; i < p.clips.length; i++) ...[
        '[v$i]',
        if (needAudio) '[a$i]',
      ],
    ].join();
    graph.add(
      '${concatInputs}concat=n=${p.clips.length}:v=1'
      ':a=${needAudio ? 1 : 0}[vc]${needAudio ? '[ac]' : ''}',
    );
    videoLabel = 'vc';
    audioLabel = needAudio ? 'ac' : null;

    // التحويل أولًا ثم المقاس ثم الألوان (نفس ترتيب حساب الأبعاد).
    final transform = transformFilters(p.transform);
    if (transform.isNotEmpty) {
      graph.add('[$videoLabel]${transform.join(',')}[vtrans]');
      videoLabel = 'vtrans';
    }
    if (p.transform.aspect != EditAspect.original &&
        p.transform.aspectMode == EditAspectMode.crop) {
      graph.add(
        '[$videoLabel]scale=$outW:$outH'
        ':force_original_aspect_ratio=increase,crop=$outW:$outH[vaspect]',
      );
      videoLabel = 'vaspect';
    }
    final simple = colorFilters(p.color);
    if (p.transform.aspect != EditAspect.original &&
        p.transform.aspectMode == EditAspectMode.blurPad) {
      graph.add('[$videoLabel]split[vbg][vfg]');
      graph.add(
        '[vbg]scale=$outW:$outH:force_original_aspect_ratio=increase,'
        'crop=$outW:$outH,boxblur=20:5[vbgb]',
      );
      graph.add(
        '[vfg]scale=$outW:$outH:force_original_aspect_ratio=decrease[vfgs]',
      );
      graph.add('[vbgb][vfgs]overlay=(W-w)/2:(H-h)/2[vpad]');
      videoLabel = 'vpad';
    }
    if (simple.isNotEmpty) {
      graph.add('[$videoLabel]${simple.join(',')}[vstyled]');
      videoLabel = 'vstyled';
    }
  }

  // ترجمة محترقة (اختيارية ومشروطة بدعم النسخة — تُفحص قبل التفعيل).
  if (withElements &&
      p.burnCaptions &&
      p.captionsPath != null &&
      p.captionsPath!.isNotEmpty) {
    graph.add(
      '[$videoLabel]subtitles=${escapeFilterPath(p.captionsPath!)}'
      ":force_style='FontName=Tajawal,FontSize=20,PrimaryColour=&HFFFFFF,"
      "OutlineColour=&H80000000,BorderStyle=1,Outline=2'[vcap]",
    );
    videoLabel = 'vcap';
  }

  // العناصر فوق الفيديو بالترتيب.
  for (var i = 0; i < elements.length; i++) {
    final e = elements[i];
    final inputIndex = 1 + i;
    final width = overlayWidths[e.id] ?? 320;
    final prep = <String>[
      'format=rgba',
      'scale=$width:-2',
      if (e.opacity < 1) 'colorchannelmixer=aa=${ffNum(e.opacity)}',
      ..._elementAnimFilters(e),
      if (e.rotationDeg % 360 != 0)
        'rotate=${ffNum(e.rotationDeg * math.pi / 180)}:c=none'
            ':ow=rotw(${ffNum(e.rotationDeg * math.pi / 180)})'
            ':oh=roth(${ffNum(e.rotationDeg * math.pi / 180)})',
    ];
    graph.add('[$inputIndex:v]${prep.join(',')}[el$i]');
    final yExpr = _elementYExpr(e);
    graph.add(
      '[$videoLabel][el$i]overlay=x=\'W*${ffNum(e.x)}-w/2\''
      ':y=\'$yExpr\''
      ':enable=\'between(t,${ffNum(e.startSec)},${ffNum(e.endSec)})\''
      '[vov$i]',
    );
    videoLabel = 'vov$i';
  }
  graph.add('[$videoLabel]setsar=1,format=yuv420p[vout]');

  // الموسيقى والخلط والصوت النهائي.
  if (withMusic && musicIndex != null) {
    final m = p.music!;
    final fadeOutStart = math.max(
      0.0,
      outDur - m.timelineStartSec - m.fadeOutSec,
    );
    final musicFilters = <String>[
      if (m.startOffsetSec > 0)
        'atrim=start=${ffNum(m.startOffsetSec)}',
      'asetpts=PTS-STARTPTS',
      'volume=${ffNum(m.volume)}',
      if (m.fadeInSec > 0) 'afade=t=in:st=0:d=${ffNum(m.fadeInSec)}',
      if (m.fadeOutSec > 0)
        'afade=t=out:st=${ffNum(fadeOutStart)}:d=${ffNum(m.fadeOutSec)}',
      if (m.timelineStartSec > 0)
        'adelay=${(m.timelineStartSec * 1000).round()}'
            '|${(m.timelineStartSec * 1000).round()}',
      'apad',
      'atrim=0:${ffNum(outDur)}',
      'aresample=44100',
      'aformat=sample_fmts=fltp:channel_layouts=stereo',
    ];
    graph.add('[$musicIndex:a]${musicFilters.join(',')}[mus]');
    if (audioLabel != null) {
      graph.add(
        '[$audioLabel][mus]amix=inputs=2:duration=first'
        ':dropout_transition=0:normalize=0[amixed]',
      );
      audioLabel = 'amixed';
    } else {
      audioLabel = 'mus';
    }
  }
  if (audioLabel != null && phase != _Phase.base) {
    final master = <String>[
      'volume=${ffNum(p.audio.masterMuted ? 0 : p.audio.masterVolume)}',
      if (p.audio.fadeInSec > 0)
        'afade=t=in:st=0:d=${ffNum(p.audio.fadeInSec)}',
      if (p.audio.fadeOutSec > 0)
        'afade=t=out:st=${ffNum(math.max(0, outDur - p.audio.fadeOutSec))}'
            ':d=${ffNum(p.audio.fadeOutSec)}',
      if (p.audio.normalize) 'loudnorm=I=-16:TP=-1.5:LRA=11',
      'aresample=44100',
    ];
    graph.add('[$audioLabel]${master.join(',')}[aout]');
    audioLabel = 'aout';
  } else if (audioLabel != null) {
    graph.add('[$audioLabel]anull[aout]');
    audioLabel = 'aout';
  }

  args.addAll(['-filter_complex', graph.join(';'), '-map', '[vout]']);
  if (audioLabel != null) {
    args.addAll(['-map', '[aout]']);
  } else {
    args.add('-an');
  }
  args.addAll([
    '-c:v', 'libx264',
    '-preset', options.preset,
    '-crf', '${phase == _Phase.base ? math.min(options.crf, 16) : options.crf}',
    '-pix_fmt', 'yuv420p',
    '-r', '${options.fps}',
    if (audioLabel != null) ...[
      '-c:a', 'aac',
      '-b:a', '${phase == _Phase.base ? 192 : options.audioBitrateK}k',
    ],
    '-t', ffNum(outDur),
    '-movflags', '+faststart',
    outputPath,
  ]);
  return args;
}

/// فلاتر حركة العنصر على قناة الألفا/الحجم (دخول وخروج).
List<String> _elementAnimFilters(EditElement e) {
  final out = <String>[];
  final a = e.animSec;
  if (a <= 0) return out;
  String progress(double from) =>
      'min(max((t-${ffNum(from)})/${ffNum(a)},0),1)';
  for (final (anim, isIn) in [(e.animIn, true), (e.animOut, false)]) {
    final start = isIn ? e.startSec : math.max(e.startSec, e.endSec - a);
    switch (anim) {
      case EditElementAnim.none:
      case EditElementAnim.slideUp:
        break; // الانزلاق في تعبير y عند overlay
      case EditElementAnim.fade:
        out.add(
          'fade=t=${isIn ? 'in' : 'out'}:st=${ffNum(start)}'
          ':d=${ffNum(a)}:alpha=1',
        );
      case EditElementAnim.zoom:
      case EditElementAnim.pop:
        if (!isIn) {
          out.add(
            'fade=t=out:st=${ffNum(start)}:d=${ffNum(a)}:alpha=1',
          );
          break;
        }
        final p = progress(e.startSec);
        final factor = anim == EditElementAnim.zoom
            ? '0.5+0.5*$p'
            : '0.6+0.55*$p-0.15*$p*$p';
        out.add(
          "scale=w='trunc(iw*($factor)/2)*2'"
          ":h='trunc(ih*($factor)/2)*2':eval=frame",
        );
    }
  }
  return out;
}

/// تعبير y للعنصر مع انزلاق الدخول/الخروج.
String _elementYExpr(EditElement e) {
  var expr = 'H*${ffNum(e.y)}-h/2';
  final a = e.animSec;
  if (a > 0 && e.animIn == EditElementAnim.slideUp) {
    expr += '+(1-min(max((t-${ffNum(e.startSec)})/${ffNum(a)},0),1))'
        '*H*0.08';
  }
  if (a > 0 && e.animOut == EditElementAnim.slideUp) {
    final start = math.max(e.startSec, e.endSec - a);
    expr += '-min(max((t-${ffNum(start)})/${ffNum(a)},0),1)*H*0.08';
  }
  return expr;
}
