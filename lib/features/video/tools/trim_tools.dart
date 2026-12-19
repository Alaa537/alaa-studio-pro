import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import 'segment_player.dart';
import 'timeline_logic.dart';
import 'tool_widgets.dart';
import 'trim_timeline.dart';
import 'video_job_runner.dart';

/// «vid_trim»: filmstrip timeline + segment loop preview + exact seconds
/// in the advanced section. Same `FfmpegArgs.trim` as v3.
class VideoTrimTool extends StatefulWidget {
  const VideoTrimTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  State<VideoTrimTool> createState() => _VideoTrimToolState();
}

class _VideoTrimToolState extends State<VideoTrimTool> {
  TrimSelection? _sel;
  String? _selPath;
  final _startCtrl = TextEditingController(text: '0');
  final _endCtrl = TextEditingController(text: '0');

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  TrimSelection _effective(String path, double duration) {
    if (_selPath != path || _sel == null) {
      return TrimSelection(0, duration);
    }
    return clampSelection(_sel!.startSec, _sel!.endSec, duration);
  }

  void _setSelection(String path, TrimSelection sel) {
    setState(() {
      _sel = sel;
      _selPath = path;
      _startCtrl.text = sel.startSec.toStringAsFixed(1);
      _endCtrl.text = sel.endSec.toStringAsFixed(1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_trim')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'قص الفيديو',
      runIcon: Icons.content_cut_rounded,
      initialFiles: [?widget.initialFile],
      settingsBuilder: (context, settings, files) {
        if (files.isEmpty) {
          return const Text(
            'اختر فيديو الأول، وبعدين حدّد الجزء اللي عايزه بالمقبضين.',
          );
        }
        final file = files.first;
        return MediaProbe(
          path: file.path,
          builder: (context, info) {
            if (info == null) return const _LoadingInfo();
            final sel = _effective(file.path, info.durationSec);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentPlayer(
                  key: ValueKey(file.path),
                  path: file.path,
                  selection: sel,
                ),
                const SizedBox(height: 16),
                TrimTimeline(
                  path: file.path,
                  durationSec: info.durationSec,
                  selection: sel,
                  onChanged: (s) => _setSelection(file.path, s),
                ),
              ],
            );
          },
        );
      },
      advancedBuilder: (context, settings, files) {
        if (files.isEmpty) return const SizedBox.shrink();
        final file = files.first;
        return MediaProbe(
          path: file.path,
          builder: (context, info) {
            final duration = info?.durationSec ?? 0;
            return _SecondsFields(
              startCtrl: _startCtrl,
              endCtrl: _endCtrl,
              onApply: () {
                final start = double.tryParse(_startCtrl.text.trim()) ?? 0;
                final end = double.tryParse(_endCtrl.text.trim()) ?? duration;
                if (duration > 0) {
                  _setSelection(
                    file.path,
                    clampSelection(start, end, duration),
                  );
                }
              },
            );
          },
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        if (info.durationSec <= 0) {
          showSnack(context, 'مش قادر أحدد مدة الفيديو ده.', error: true);
          return;
        }
        final sel = _effective(file.path, info.durationSec);
        await runVideoJob(
          context,
          toolId: 'vid_trim',
          title: 'قص الفيديو',
          kind: 'video',
          prefix: 'video_trim',
          ext: 'mp4',
          expectedDurationSec: sel.durationSec,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم قص الفيديو',
          args: FfmpegArgs.trim(
            input: file.path,
            output: kOutputPlaceholder,
            startSec: sel.startSec,
            endSec: sel.endSec,
          ),
        );
      },
    );
  }
}

/// «aud_trim»: waveform timeline + segment loop preview. Same
/// `FfmpegArgs.audioTrim` (MP3 192kbps) as v3.
class AudioTrimTool extends StatefulWidget {
  const AudioTrimTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  State<AudioTrimTool> createState() => _AudioTrimToolState();
}

class _AudioTrimToolState extends State<AudioTrimTool> {
  TrimSelection? _sel;
  String? _selPath;
  final _startCtrl = TextEditingController(text: '0');
  final _endCtrl = TextEditingController(text: '0');

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  TrimSelection _effective(String path, double duration) {
    if (_selPath != path || _sel == null) return TrimSelection(0, duration);
    return clampSelection(_sel!.startSec, _sel!.endSec, duration);
  }

  void _setSelection(String path, TrimSelection sel) {
    setState(() {
      _sel = sel;
      _selPath = path;
      _startCtrl.text = sel.startSec.toStringAsFixed(1);
      _endCtrl.text = sel.endSec.toStringAsFixed(1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('aud_trim')!,
      fileType: FileType.audio,
      fileStepTitle: 'اختر ملف الصوت',
      pickLabel: 'اضغط لاختيار ملف صوت',
      runLabel: 'قص الصوت وحفظ MP3',
      runIcon: Icons.content_cut_rounded,
      initialFiles: [?widget.initialFile],
      settingsBuilder: (context, settings, files) {
        if (files.isEmpty) {
          return const Text(
            'اختر ملف صوت الأول، وبعدين حدّد الجزء بالمقبضين على الموجة.',
          );
        }
        final file = files.first;
        return MediaProbe(
          path: file.path,
          builder: (context, info) {
            if (info == null) return const _LoadingInfo();
            final sel = _effective(file.path, info.durationSec);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentPlayer(
                  key: ValueKey(file.path),
                  path: file.path,
                  selection: sel,
                  isAudio: true,
                ),
                const SizedBox(height: 16),
                TrimTimeline(
                  path: file.path,
                  durationSec: info.durationSec,
                  selection: sel,
                  isAudio: true,
                  onChanged: (s) => _setSelection(file.path, s),
                ),
                const SizedBox(height: 10),
                Text(
                  'النتيجة MP3 بجودة 192kbps.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        );
      },
      advancedBuilder: (context, settings, files) {
        if (files.isEmpty) return const SizedBox.shrink();
        final file = files.first;
        return MediaProbe(
          path: file.path,
          builder: (context, info) {
            final duration = info?.durationSec ?? 0;
            return _SecondsFields(
              startCtrl: _startCtrl,
              endCtrl: _endCtrl,
              onApply: () {
                final start = double.tryParse(_startCtrl.text.trim()) ?? 0;
                final end = double.tryParse(_endCtrl.text.trim()) ?? duration;
                if (end <= start) {
                  showSnack(
                    context,
                    'النهاية لازم تكون بعد البداية.',
                    error: true,
                  );
                  return;
                }
                if (duration > 0) {
                  _setSelection(
                    file.path,
                    clampSelection(start, end, duration),
                  );
                }
              },
            );
          },
        );
      },
      onRun: (files, settings) async {
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        if (info.durationSec <= 0) {
          showSnack(context, 'مش قادر أحدد مدة الملف ده.', error: true);
          return;
        }
        final sel = _effective(file.path, info.durationSec);
        await runVideoJob(
          context,
          toolId: 'aud_trim',
          title: 'قص الصوت',
          kind: 'audio',
          prefix: 'audio_trim',
          ext: 'mp3',
          expectedDurationSec: sel.durationSec,
          originalSizeBytes: file.sizeBytes,
          resultTitle: 'تم قص الصوت',
          args: FfmpegArgs.audioTrim(
            input: file.path,
            output: kOutputPlaceholder,
            startSec: sel.startSec,
            endSec: sel.endSec,
          ),
        );
      },
    );
  }
}

class _LoadingInfo extends StatelessWidget {
  const _LoadingInfo();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        SizedBox(width: 12),
        Expanded(child: Text('بنقرأ بيانات الملف…')),
      ],
    );
  }
}

/// Exact start/end seconds (advanced), applied with the button or submit.
class _SecondsFields extends StatelessWidget {
  const _SecondsFields({
    required this.startCtrl,
    required this.endCtrl,
    required this.onApply,
  });

  final TextEditingController startCtrl;
  final TextEditingController endCtrl;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController ctrl, String label, IconData icon) {
      return TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        onSubmitted: (_) => onApply(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final start = field(
              startCtrl,
              'البداية (ثانية)',
              Icons.play_arrow_rounded,
            );
            final end = field(endCtrl, 'النهاية (ثانية)', Icons.stop_rounded);
            if (constraints.maxWidth < 300) {
              return Column(children: [start, const SizedBox(height: 12), end]);
            }
            return Row(
              children: [
                Expanded(child: start),
                const SizedBox(width: 12),
                Expanded(child: end),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onApply,
          icon: const Icon(Icons.done_rounded),
          label: const Text('تطبيق الثواني على المقبضين'),
        ),
      ],
    );
  }
}
