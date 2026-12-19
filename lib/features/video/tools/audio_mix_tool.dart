import 'dart:math' as math;

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../ffmpeg_args.dart';
import '../video_service.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_audio»: mix or replace the video's audio with a picked file.
/// Mode basic; volumes + shortest advanced. Same options/defaults as v3.
class VideoAudioTool extends StatefulWidget {
  const VideoAudioTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  State<VideoAudioTool> createState() => _VideoAudioToolState();
}

class _VideoAudioToolState extends State<VideoAudioTool> {
  PickedFile? _audioFile;
  MediaInfo? _audioInfo;

  AudioMixMode _mode(ToolSettingsController s) =>
      AudioMixMode.values.firstWhere(
        (m) => m.name == s.getString('mode', 'mix'),
        orElse: () => AudioMixMode.mix,
      );

  Future<void> _pickAudio() async {
    try {
      final picked = await pickOne(
        extensions: const ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
        title: 'اختر ملف صوت',
      );
      if (picked == null || !mounted) return;
      MediaInfo? info;
      try {
        info = await MediaProbeCache.probe(picked.path);
      } catch (_) {
        info = null; // Duration only feeds the progress estimate.
      }
      if (!mounted) return;
      setState(() {
        _audioFile = picked;
        _audioInfo = info;
      });
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار ملف الصوت');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ToolScaffold(
      tool: toolById('vid_audio')!,
      fileType: FileType.video,
      fileStepTitle: 'اختر الفيديو',
      pickLabel: 'اضغط لاختيار فيديو',
      runLabel: 'تركيب الصوت',
      runIcon: Icons.library_music_rounded,
      initialFiles: [?widget.initialFile],
      defaultSettings: const {
        'mode': 'mix',
        'originalVolume': 0.7,
        'newVolume': 1.0,
        'shortest': true,
      },
      settingsBuilder: (context, settings, files) {
        final mode = _mode(settings);
        final file = files.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaPreview(file: file),
            OutlinedButton.icon(
              onPressed: _pickAudio,
              icon: const Icon(Icons.library_music_rounded),
              label: Text(
                _audioFile == null
                    ? 'اختيار ملف صوت (MP3 / WAV…)'
                    : 'تغيير ملف الصوت',
              ),
            ),
            if (_audioFile != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.music_note_rounded, color: videoColors.last),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_audioFile!.name} • ${formatBytes(_audioFile!.sizeBytes)}'
                      '${_audioInfo != null ? ' • ${formatDuration(_audioInfo!.duration)}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: WarningText('اختر ملف الصوت الأول عشان نقدر ننفذ.'),
              ),
            const SizedBox(height: 16),
            ChipsGroup<AudioMixMode>(
              title: 'طريقة التركيب',
              options: const [AudioMixMode.mix, AudioMixMode.replace],
              selected: mode,
              labelOf: (m) => m == AudioMixMode.mix
                  ? 'دمج مع الصوت الأصلي'
                  : 'استبدال الصوت الأصلي',
              onSelected: (m) => settings.set('mode', m.name),
            ),
            if (file != null && mode == AudioMixMode.mix)
              MediaProbe(
                path: file.path,
                builder: (context, info) => (info != null && !info.hasAudio)
                    ? const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: WarningText(
                          'الفيديو ده بدون صوت أصلًا، فاختار «استبدال» '
                          'عشان نركّب الصوت الجديد.',
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        );
      },
      advancedBuilder: (context, settings, files) {
        final mode = _mode(settings);
        final original = settings
            .getDouble('originalVolume', 0.7)
            .clamp(0.0, 1.5)
            .toDouble();
        final added = settings
            .getDouble('newVolume', 1.0)
            .clamp(0.0, 1.5)
            .toDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (mode == AudioMixMode.mix)
              LabeledSlider(
                label: 'مستوى الصوت الأصلي',
                valueText: '${(original * 100).round()}%',
                slider: Slider(
                  value: original,
                  min: 0,
                  max: 1.5,
                  divisions: 30,
                  onChanged: (v) => settings.set('originalVolume', v),
                ),
              ),
            LabeledSlider(
              label: 'مستوى الصوت الجديد',
              valueText: '${(added * 100).round()}%',
              slider: Slider(
                value: added,
                min: 0,
                max: 1.5,
                divisions: 30,
                onChanged: (v) => settings.set('newVolume', v),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('إيقاف عند نهاية الأقصر'),
              subtitle: const Text('الفيديو والصوت يخلصوا مع بعض'),
              value: settings.getBool('shortest', true),
              onChanged: (v) => settings.set('shortest', v),
            ),
          ],
        );
      },
      onRun: (files, settings) async {
        final audio = _audioFile;
        if (audio == null) {
          showSnack(context, 'اختر ملف الصوت الأول.', error: true);
          return;
        }
        final file = files.first;
        final info = await probeForRun(context, file);
        if (info == null || !context.mounted) return;
        final mode = _mode(settings);
        if (mode == AudioMixMode.mix && !info.hasAudio) {
          showSnack(
            context,
            'الفيديو ده بدون صوت أصلًا، فاختار «استبدال» عشان نركّب الصوت الجديد.',
            error: true,
          );
          return;
        }
        final shortest = settings.getBool('shortest', true);
        final audioDur = _audioInfo?.durationSec ?? 0;
        final expected = shortest && audioDur > 0
            ? math.min(info.durationSec, audioDur)
            : info.durationSec;
        await runVideoJob(
          context,
          toolId: 'vid_audio',
          title: 'تركيب الصوت',
          kind: 'video',
          prefix: 'video_audio',
          ext: 'mp4',
          expectedDurationSec: expected > 0 ? expected : null,
          originalSizeBytes: file.sizeBytes,
          resultTitle: mode == AudioMixMode.mix
              ? 'تم دمج الصوت'
              : 'تم استبدال الصوت',
          args: FfmpegArgs.audioMix(
            videoInput: file.path,
            audioInput: audio.path,
            output: kOutputPlaceholder,
            mode: mode,
            originalVolume: settings
                .getDouble('originalVolume', 0.7)
                .clamp(0.0, 1.5)
                .toDouble(),
            newVolume: settings
                .getDouble('newVolume', 1.0)
                .clamp(0.0, 1.5)
                .toDouble(),
            shortest: shortest,
          ),
        );
      },
    );
  }
}
