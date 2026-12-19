/// لوحات المقطع المحدد: قص/تقسيم، سرعة وعكس وتجميد، صوت المقطع والعام.
library;

import 'package:material_ui/material_ui.dart';

import '../video/tools/timeline_logic.dart';
import 'edit_ops.dart';
import 'edit_panel_widgets.dart';
import 'edit_project_doc.dart';

/// أزرار عمليات المقطع: قسّم هنا / تكرار / حذف / علامة.
class EditClipActionsPanel extends StatelessWidget {
  const EditClipActionsPanel({
    super.key,
    required this.project,
    required this.selectedClip,
    required this.playheadSec,
    required this.onChanged,
    required this.onSelectClip,
  });

  final EditProject project;
  final EditClip? selectedClip;
  final double playheadSec;
  final EditChanged onChanged;
  final ValueChanged<String> onSelectClip;

  @override
  Widget build(BuildContext context) {
    final clip = selectedClip;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => onChanged(project.splitAt(playheadSec)),
              icon: const Icon(Icons.content_cut_rounded),
              label: const Text('قسّم هنا'),
            ),
            OutlinedButton.icon(
              onPressed: clip == null
                  ? null
                  : () => onChanged(project.duplicateClip(clip.id)),
              icon: const Icon(Icons.copy_rounded),
              label: const Text('تكرار المقطع'),
            ),
            OutlinedButton.icon(
              onPressed: clip == null || project.clips.length == 1
                  ? null
                  : () {
                      final next = project.deleteClipRipple(clip.id);
                      onChanged(next);
                      if (next.clips.isNotEmpty) {
                        onSelectClip(next.clips.first.id);
                      }
                    },
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('حذف المقطع'),
            ),
            OutlinedButton.icon(
              onPressed: () => onChanged(
                project.copyWith(
                  markers: [
                    ...project.markers,
                    EditMarker(id: newEditId('mark'), atSec: playheadSec),
                  ],
                ),
              ),
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('علامة هنا'),
            ),
          ],
        ),
        const PanelNote(
          'اسحب مقبضي المقطع المحدد للقص المغناطيسي، واضغط مطوّلًا على '
          'مقطع واسحبه لإعادة الترتيب. الحذف يزيح العناصر والموسيقى معه.',
        ),
        if (clip != null)
          Text(
            'المقطع المحدد: من ${formatPrecise(clip.sourceStartSec)} '
            'إلى ${formatPrecise(clip.sourceEndSec)} من المصدر، '
            'مدته في الناتج ${formatPrecise(clip.outputDurationSec)}',
            style: const TextStyle(fontSize: 12.5),
          ),
      ],
    );
  }
}

/// سرعة 0.25-4x مع حفاظ طبقة الصوت، عكس، تجميد.
class EditSpeedPanel extends StatelessWidget {
  const EditSpeedPanel({
    super.key,
    required this.project,
    required this.selectedClip,
    required this.onChanged,
    required this.onCoalesceEnd,
  });

  final EditProject project;
  final EditClip? selectedClip;
  final EditChanged onChanged;
  final VoidCallback onCoalesceEnd;

  @override
  Widget build(BuildContext context) {
    final clip = selectedClip;
    if (clip == null) return const PanelNote('اختر مقطعًا أولًا');
    void update(EditClip next, {String? key}) =>
        onChanged(project.replaceClip(next), coalesceKey: key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelChips<double>(
          values: const [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4],
          selected: clip.speed,
          labelOf: (v) => '${v}x',
          onSelected: (v) => update(clip.copyWith(speed: v)),
        ),
        PanelSlider(
          label: 'السرعة',
          value: clip.speed,
          min: 0.25,
          max: 4,
          format: (v) => '${v.toStringAsFixed(2)}x',
          onChanged: (v) =>
              update(clip.copyWith(speed: v), key: 'speed_${clip.id}'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSwitch(
          label: 'الحفاظ على طبقة الصوت',
          subtitle: 'بدونها يرتفع الصوت مع التسريع وينخفض مع الإبطاء',
          value: clip.keepPitch,
          onChanged: (v) => update(clip.copyWith(keepPitch: v)),
        ),
        PanelSwitch(
          label: 'عكس المقطع',
          subtitle: 'يُشغَّل للخلف صورة وصوتًا (المعاينة تقريبية)',
          value: clip.reversed,
          onChanged: (v) => update(clip.copyWith(reversed: v)),
        ),
        PanelSlider(
          label: 'تجميد آخر إطار بعد المقطع',
          value: clip.freezeSec,
          min: 0,
          max: 5,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) =>
              update(clip.copyWith(freezeSec: v), key: 'freeze_${clip.id}'),
          onChangeEnd: onCoalesceEnd,
        ),
      ],
    );
  }
}

/// صوت المقطع (مستوى/كتم/تلاشي) والصوت العام (تطبيع/إزالة صمت).
class EditAudioPanel extends StatelessWidget {
  const EditAudioPanel({
    super.key,
    required this.project,
    required this.selectedClip,
    required this.onChanged,
    required this.onCoalesceEnd,
  });

  final EditProject project;
  final EditClip? selectedClip;
  final EditChanged onChanged;
  final VoidCallback onCoalesceEnd;

  @override
  Widget build(BuildContext context) {
    final clip = selectedClip;
    final audio = project.audio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (clip != null) ...[
          PanelSlider(
            label: 'مستوى صوت المقطع',
            value: clip.volume,
            min: 0,
            max: 2,
            format: (v) => '${(v * 100).round()}%',
            onChanged: (v) => onChanged(
              project.replaceClip(clip.copyWith(volume: v)),
              coalesceKey: 'vol_${clip.id}',
            ),
            onChangeEnd: onCoalesceEnd,
          ),
          PanelSwitch(
            label: 'كتم المقطع',
            value: clip.muted,
            onChanged: (v) =>
                onChanged(project.replaceClip(clip.copyWith(muted: v))),
          ),
          PanelSlider(
            label: 'تلاشي دخول المقطع',
            value: clip.fadeInSec,
            min: 0,
            max: 3,
            format: (v) => '${v.toStringAsFixed(1)} ث',
            onChanged: (v) => onChanged(
              project.replaceClip(clip.copyWith(fadeInSec: v)),
              coalesceKey: 'fadein_${clip.id}',
            ),
            onChangeEnd: onCoalesceEnd,
          ),
          PanelSlider(
            label: 'تلاشي خروج المقطع',
            value: clip.fadeOutSec,
            min: 0,
            max: 3,
            format: (v) => '${v.toStringAsFixed(1)} ث',
            onChanged: (v) => onChanged(
              project.replaceClip(clip.copyWith(fadeOutSec: v)),
              coalesceKey: 'fadeout_${clip.id}',
            ),
            onChangeEnd: onCoalesceEnd,
          ),
          const Divider(),
        ],
        PanelSlider(
          label: 'المستوى العام',
          value: audio.masterVolume,
          min: 0,
          max: 2,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => onChanged(
            project.copyWith(audio: audio.copyWith(masterVolume: v)),
            coalesceKey: 'master_vol',
          ),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSwitch(
          label: 'تطبيع مستوى الصوت',
          subtitle: 'يوحّد علوّ الصوت عند التصدير (loudnorm)',
          value: audio.normalize,
          onChanged: (v) => onChanged(
            project.copyWith(audio: audio.copyWith(normalize: v)),
          ),
        ),
        PanelSwitch(
          label: 'إزالة فترات الصمت',
          subtitle:
              'يُمسح الصمت قبل التصدير وتُقصّ المقاطع حوله فعليًا',
          value: audio.removeSilence,
          onChanged: (v) => onChanged(
            project.copyWith(audio: audio.copyWith(removeSilence: v)),
          ),
        ),
        if (audio.removeSilence) ...[
          PanelSlider(
            label: 'حساسية الصمت',
            value: audio.silenceThresholdDb,
            min: -60,
            max: -20,
            format: (v) => '${v.round()} dB',
            onChanged: (v) => onChanged(
              project.copyWith(
                audio: audio.copyWith(silenceThresholdDb: v),
              ),
              coalesceKey: 'silence_db',
            ),
            onChangeEnd: onCoalesceEnd,
          ),
          PanelSlider(
            label: 'أقل مدة صمت تُحذف',
            value: audio.silenceMinSec,
            min: 0.2,
            max: 3,
            format: (v) => '${v.toStringAsFixed(1)} ث',
            onChanged: (v) => onChanged(
              project.copyWith(audio: audio.copyWith(silenceMinSec: v)),
              coalesceKey: 'silence_min',
            ),
            onChangeEnd: onCoalesceEnd,
          ),
        ],
      ],
    );
  }
}
