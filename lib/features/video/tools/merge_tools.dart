import 'dart:io';

import 'package:file_picker/file_picker.dart' show FileType;
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../../../core/widgets.dart';
import '../ffmpeg_args.dart';
import '../video_service.dart';
import 'thumb_cache.dart';
import 'tool_widgets.dart';
import 'video_job_runner.dart';

/// «vid_merge»: drag to reorder + thumbnails. Same `FfmpegArgs.merge`
/// (unified 1280×720 / 720×1280 by first clip orientation) as v3.
class VideoMergeTool extends StatefulWidget {
  const VideoMergeTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  State<VideoMergeTool> createState() => _VideoMergeToolState();
}

class _VideoMergeToolState extends State<VideoMergeTool> {
  List<String> _order = const [];

  List<PickedFile> _ordered(List<PickedFile> files) =>
      _applyOrder(files, _order);

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('vid_merge')!,
      fileType: FileType.video,
      allowMultiple: true,
      minFiles: 2,
      fileStepTitle: 'اختر الفيديوهات',
      pickLabel: 'اضغط لاختيار فيديوهات',
      runLabel: 'دمج الفيديوهات',
      runIcon: Icons.video_library_rounded,
      initialFiles: [?widget.initialFile],
      settingsBuilder: (context, settings, files) {
        final ordered = _ordered(files);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اسحب أي فيديو من مقبض السحب عشان تغيّر ترتيبه. '
              'هنوحّد المقاس والجودة وندمجهم في فيديو واحد.',
            ),
            const SizedBox(height: 14),
            if (ordered.isEmpty)
              const Text('لسه مفيش فيديوهات مختارة.')
            else
              _ReorderList(
                files: ordered,
                isVideo: true,
                onReorder: (next) =>
                    setState(() => _order = [for (final f in next) f.path]),
              ),
            if (ordered.length < 2)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: WarningText('محتاج فيديوهين على الأقل للدمج.'),
              ),
          ],
        );
      },
      onRun: (files, settings) async {
        final ordered = _ordered(files);
        if (ordered.length < 2) {
          showSnack(context, 'محتاج فيديوهين على الأقل للدمج.', error: true);
          return;
        }
        final infos = <MediaInfo>[];
        for (final f in ordered) {
          final info = await probeForRun(context, f);
          if (info == null || !context.mounted) return;
          infos.add(info);
        }
        final total = infos.fold<double>(0, (a, b) => a + b.durationSec);
        final first = infos.first;
        final portrait = first.height > first.width && first.width > 0;
        if (!context.mounted) return;
        await runVideoJob(
          context,
          toolId: 'vid_merge',
          title: 'دمج الفيديوهات',
          kind: 'video',
          prefix: 'video_merge',
          ext: 'mp4',
          expectedDurationSec: total > 0 ? total : null,
          originalSizeBytes: ordered.fold<int>(0, (a, f) => a + f.sizeBytes),
          resultTitle: 'تم دمج الفيديوهات',
          args: FfmpegArgs.merge(
            inputs: [for (final f in ordered) f.path],
            output: kOutputPlaceholder,
            width: portrait ? 720 : 1280,
            height: portrait ? 1280 : 720,
            hasAudio: [for (final i in infos) i.hasAudio],
            durationsSec: [for (final i in infos) i.durationSec],
          ),
        );
      },
    );
  }
}

/// «aud_merge»: drag to reorder. Same `FfmpegArgs.audioMerge` as v3.
class AudioMergeTool extends StatefulWidget {
  const AudioMergeTool({super.key, this.initialFile});

  final PickedFile? initialFile;

  @override
  State<AudioMergeTool> createState() => _AudioMergeToolState();
}

class _AudioMergeToolState extends State<AudioMergeTool> {
  List<String> _order = const [];

  List<PickedFile> _ordered(List<PickedFile> files) =>
      _applyOrder(files, _order);

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      tool: toolById('aud_merge')!,
      fileType: FileType.audio,
      allowMultiple: true,
      minFiles: 2,
      fileStepTitle: 'اختر ملفات الصوت',
      pickLabel: 'اضغط لاختيار ملفات صوت',
      runLabel: 'دمج ملفات الصوت',
      runIcon: Icons.queue_music_rounded,
      initialFiles: [?widget.initialFile],
      settingsBuilder: (context, settings, files) {
        final ordered = _ordered(files);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اسحب أي ملف من مقبض السحب عشان تغيّر ترتيبه قبل الدمج.',
            ),
            const SizedBox(height: 14),
            if (ordered.isEmpty)
              const Text('لسه مفيش ملفات صوت مختارة.')
            else
              _ReorderList(
                files: ordered,
                isVideo: false,
                onReorder: (next) =>
                    setState(() => _order = [for (final f in next) f.path]),
              ),
            if (ordered.length < 2)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: WarningText('محتاج ملفين صوت على الأقل للدمج.'),
              ),
          ],
        );
      },
      onRun: (files, settings) async {
        final ordered = _ordered(files);
        if (ordered.length < 2) {
          showSnack(context, 'محتاج ملفين صوت على الأقل للدمج.', error: true);
          return;
        }
        await runVideoJob(
          context,
          toolId: 'aud_merge',
          title: 'دمج الأصوات',
          kind: 'audio',
          prefix: 'audio_merge',
          ext: 'mp3',
          originalSizeBytes: ordered.fold<int>(0, (a, f) => a + f.sizeBytes),
          resultTitle: 'تم دمج الأصوات',
          args: FfmpegArgs.audioMerge(
            inputs: [for (final f in ordered) f.path],
            output: kOutputPlaceholder,
          ),
        );
      },
    );
  }
}

/// Applies a remembered path order to the scaffold's file list: known
/// paths keep their dragged order, newly added files append at the end,
/// removed files drop out.
List<PickedFile> _applyOrder(List<PickedFile> files, List<String> order) {
  final byPath = {for (final f in files) f.path: f};
  final out = <PickedFile>[];
  for (final path in order) {
    final f = byPath.remove(path);
    if (f != null) out.add(f);
  }
  out.addAll(byPath.values);
  return out;
}

/// Drag-to-reorder list with thumbnails (video) / icon (audio), order
/// numbers, name and size. Removal stays in ToolScaffold's file step.
class _ReorderList extends StatelessWidget {
  const _ReorderList({
    required this.files,
    required this.isVideo,
    required this.onReorder,
  });

  final List<PickedFile> files;
  final bool isVideo;
  final ValueChanged<List<PickedFile>> onReorder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: files.length,
      onReorderItem: (oldIndex, newIndex) {
        final next = List<PickedFile>.of(files);
        final moved = next.removeAt(oldIndex);
        next.insert(newIndex, moved);
        onReorder(next);
      },
      itemBuilder: (context, i) {
        final file = files[i];
        return Container(
          key: ValueKey(file.path),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.stroke),
          ),
          child: Row(
            children: [
              if (isVideo)
                _Thumb(path: file.path)
              else
                GradientIcon(
                  icon: Icons.audiotrack_rounded,
                  colors: videoColors,
                  size: 48,
                  iconSize: 24,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${file.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      formatBytes(file.sizeBytes),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ReorderableDragStartListener(
                index: i,
                child: Semantics(
                  label: 'اسحب لإعادة ترتيب ${file.name}',
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: MediaThumbCache.singleThumb(path),
      builder: (context, snap) {
        final file = snap.data;
        if (file == null) {
          return GradientIcon(
            icon: Icons.movie_rounded,
            colors: videoColors,
            size: 48,
            iconSize: 24,
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            file,
            width: 64,
            height: 48,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => GradientIcon(
              icon: Icons.movie_rounded,
              colors: videoColors,
              size: 48,
              iconSize: 24,
            ),
          ),
        );
      },
    );
  }
}
