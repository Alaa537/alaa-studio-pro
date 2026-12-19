/// لوحتا الموسيقى الخارجية والترجمة المحترقة (المشروطة بدعم FFmpeg).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/file_service.dart';
import 'edit_export.dart';
import 'edit_panel_widgets.dart';
import 'edit_project_doc.dart';

/// موسيقى: اختيار ملف، مستوى، بداية، تكرار، تلاشي.
class EditMusicPanel extends StatelessWidget {
  const EditMusicPanel({
    super.key,
    required this.project,
    required this.onChanged,
    required this.onCoalesceEnd,
  });

  final EditProject project;
  final EditChanged onChanged;
  final VoidCallback onCoalesceEnd;

  Future<void> _pick() async {
    final picked = await pickOne(
      extensions: const ['mp3', 'm4a', 'wav', 'aac', 'ogg'],
      title: 'اختر ملف موسيقى',
    );
    if (picked == null) return;
    onChanged(
      project.copyWith(
        music: (project.music ?? const EditMusic(path: '')).copyWith(
          path: picked.path,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final music = project.music;
    if (music == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.library_music_rounded),
            label: const Text('إضافة موسيقى خارجية'),
          ),
          const PanelNote(
            'الموسيقى تُخلط فوق صوت الفيديو عند التصدير، ولا تُسمع في '
            'المعاينة التقريبية.',
          ),
        ],
      );
    }
    void update(EditMusic next, {String? key}) =>
        onChanged(project.copyWith(music: next), coalesceKey: key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.music_note_rounded),
          title: Text(
            music.path.split('/').last,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: 'حذف الموسيقى',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => onChanged(project.copyWith(clearMusic: true)),
          ),
        ),
        OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Text('تغيير الملف'),
        ),
        PanelSlider(
          label: 'مستوى الموسيقى',
          value: music.volume,
          min: 0,
          max: 2,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) =>
              update(music.copyWith(volume: v), key: 'music_vol'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'تبدأ على خط الفيديو عند',
          value: music.timelineStartSec,
          min: 0,
          max: project.outputDurationSec,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) =>
              update(music.copyWith(timelineStartSec: v), key: 'music_at'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'تخطي من أول الموسيقى',
          value: music.startOffsetSec,
          min: 0,
          max: 120,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) =>
              update(music.copyWith(startOffsetSec: v), key: 'music_off'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSwitch(
          label: 'تكرار الموسيقى حتى نهاية الفيديو',
          value: music.loop,
          onChanged: (v) => update(music.copyWith(loop: v)),
        ),
        PanelSlider(
          label: 'تلاشي دخول',
          value: music.fadeInSec,
          min: 0,
          max: 5,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) =>
              update(music.copyWith(fadeInSec: v), key: 'music_fin'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'تلاشي خروج',
          value: music.fadeOutSec,
          min: 0,
          max: 5,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) =>
              update(music.copyWith(fadeOutSec: v), key: 'music_fout'),
          onChangeEnd: onCoalesceEnd,
        ),
      ],
    );
  }
}

/// ترجمة محترقة من ملف SRT — تظهر فقط إن دعمت نسخة FFmpeg فلتر
/// subtitles (فحص خاص عبر FFmpegKit في edit_export). إن لم تدعمه
/// تُخفى اللوحة تمامًا بدل وعد كاذب.
class EditCaptionsPanel extends StatelessWidget {
  const EditCaptionsPanel({
    super.key,
    required this.project,
    required this.onChanged,
  });

  final EditProject project;
  final EditChanged onChanged;

  Future<void> _pick() async {
    final picked = await pickOne(
      extensions: const ['srt'],
      title: 'اختر ملف ترجمة SRT',
    );
    if (picked == null) return;
    onChanged(
      project.copyWith(captionsPath: picked.path, burnCaptions: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: editCaptionsSupported(),
      builder: (context, snapshot) {
        if (snapshot.data != true) {
          return const PanelNote(
            'حرق الترجمة غير متاح في نسخة محرك الفيديو الحالية على '
            'هذا الجهاز، فأخفينا إعداداته.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (project.captionsPath != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.subtitles_rounded),
                title: Text(
                  project.captionsPath!.split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'حذف الترجمة',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => onChanged(
                    project.copyWith(
                      clearCaptions: true,
                      burnCaptions: false,
                    ),
                  ),
                ),
              ),
            FilledButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.subtitles_outlined),
              label: Text(
                project.captionsPath == null
                    ? 'إضافة ملف ترجمة SRT'
                    : 'تغيير ملف الترجمة',
              ),
            ),
            PanelSwitch(
              label: 'حرق الترجمة في الصورة',
              subtitle: 'تظهر الترجمة داخل الفيديو نفسه عند التصدير',
              value: project.burnCaptions,
              onChanged: project.captionsPath == null
                  ? (_) {}
                  : (v) => onChanged(project.copyWith(burnCaptions: v)),
            ),
          ],
        );
      },
    );
  }
}
