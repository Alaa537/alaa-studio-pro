/// لوحات المظهر: ألوان وفلاتر جاهزة، تحويل هندسي، قوالب سوشيال.
library;

import 'package:material_ui/material_ui.dart';

import 'edit_panel_widgets.dart';
import 'edit_project_doc.dart';

/// ألوان: فلتر جاهز بقوة + منزلقات + تحسين تلقائي.
class EditColorPanel extends StatelessWidget {
  const EditColorPanel({
    super.key,
    required this.project,
    required this.onChanged,
    required this.onCoalesceEnd,
  });

  final EditProject project;
  final EditChanged onChanged;
  final VoidCallback onCoalesceEnd;

  @override
  Widget build(BuildContext context) {
    final color = project.color;
    void update(EditColor next, {String? key}) =>
        onChanged(project.copyWith(color: next), coalesceKey: key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelChips<EditFilterPreset>(
          values: EditFilterPreset.values,
          selected: color.preset,
          labelOf: (v) => v.label,
          onSelected: (v) => update(color.copyWith(preset: v)),
        ),
        if (color.preset != EditFilterPreset.none)
          PanelSlider(
            label: 'قوة الفلتر',
            value: color.presetStrength,
            min: 0,
            max: 1,
            format: (v) => '${(v * 100).round()}%',
            onChanged: (v) =>
                update(color.copyWith(presetStrength: v), key: 'preset_s'),
            onChangeEnd: onCoalesceEnd,
          ),
        PanelSwitch(
          label: 'تحسين تلقائي',
          subtitle: 'تباين وتشبع وحدة وتنقية خفيفة عند التصدير',
          value: color.autoEnhance,
          onChanged: (v) => update(color.copyWith(autoEnhance: v)),
        ),
        PanelSlider(
          label: 'السطوع',
          value: color.brightness,
          min: -0.5,
          max: 0.5,
          format: (v) => v.toStringAsFixed(2),
          onChanged: (v) =>
              update(color.copyWith(brightness: v), key: 'brightness'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'التباين',
          value: color.contrast,
          min: 0.5,
          max: 1.5,
          format: (v) => v.toStringAsFixed(2),
          onChanged: (v) =>
              update(color.copyWith(contrast: v), key: 'contrast'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'التشبع',
          value: color.saturation,
          min: 0,
          max: 2,
          format: (v) => v.toStringAsFixed(2),
          onChanged: (v) =>
              update(color.copyWith(saturation: v), key: 'saturation'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'الدفء',
          value: color.warmth,
          min: -1,
          max: 1,
          format: (v) =>
              v == 0 ? 'محايد' : (v > 0 ? 'دافئ' : 'بارد'),
          onChanged: (v) =>
              update(color.copyWith(warmth: v), key: 'warmth'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'الحدة',
          value: color.sharpness,
          min: 0,
          max: 1,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) =>
              update(color.copyWith(sharpness: v), key: 'sharpness'),
          onChangeEnd: onCoalesceEnd,
        ),
        TextButton.icon(
          onPressed: () => update(const EditColor()),
          icon: const Icon(Icons.restart_alt_rounded),
          label: const Text('إعادة الألوان للأصل'),
        ),
      ],
    );
  }
}

/// تحويل: تدوير/قلب/اقتصاص/مقاس قص أو خلفية ضبابية.
class EditTransformPanel extends StatelessWidget {
  const EditTransformPanel({
    super.key,
    required this.project,
    required this.onChanged,
    required this.onCoalesceEnd,
  });

  final EditProject project;
  final EditChanged onChanged;
  final VoidCallback onCoalesceEnd;

  @override
  Widget build(BuildContext context) {
    final t = project.transform;
    void update(EditTransform next, {String? key}) =>
        onChanged(project.copyWith(transform: next), coalesceKey: key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => update(
                t.copyWith(rotationDeg: (t.rotationDeg + 90) % 360),
              ),
              icon: const Icon(Icons.rotate_right_rounded),
              label: Text('تدوير ${t.rotationDeg}°'),
            ),
            OutlinedButton.icon(
              onPressed: () => update(t.copyWith(flipH: !t.flipH)),
              icon: const Icon(Icons.flip_rounded),
              label: Text(t.flipH ? 'قلب أفقي مفعّل' : 'قلب أفقي'),
            ),
            OutlinedButton.icon(
              onPressed: () => update(t.copyWith(flipV: !t.flipV)),
              icon: const Icon(Icons.flip_rounded),
              label: Text(t.flipV ? 'قلب رأسي مفعّل' : 'قلب رأسي'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'مقاس الإخراج',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
        const SizedBox(height: 6),
        PanelChips<EditAspect>(
          values: EditAspect.values,
          selected: t.aspect,
          labelOf: (v) => v.label,
          onSelected: (v) => update(t.copyWith(aspect: v)),
        ),
        if (t.aspect != EditAspect.original) ...[
          const SizedBox(height: 8),
          PanelChips<EditAspectMode>(
            values: EditAspectMode.values,
            selected: t.aspectMode,
            labelOf: (v) => v.label,
            onSelected: (v) => update(t.copyWith(aspectMode: v)),
          ),
          const PanelNote(
            'القصّ يملأ الإطار ويقطع الزائد، والخلفية الضبابية تُبقي '
            'الصورة كاملة فوق نسخة ضبابية منها.',
          ),
        ],
        PanelSlider(
          label: 'اقتصاص من اليمين والشمال',
          value: (t.cropLeft + t.cropRight) / 2,
          min: 0,
          max: 0.45,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => update(
            t.copyWith(cropLeft: v, cropRight: v),
            key: 'crop_x',
          ),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'اقتصاص من فوق وتحت',
          value: (t.cropTop + t.cropBottom) / 2,
          min: 0,
          max: 0.45,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => update(
            t.copyWith(cropTop: v, cropBottom: v),
            key: 'crop_y',
          ),
          onChangeEnd: onCoalesceEnd,
        ),
      ],
    );
  }
}

/// قالب سوشيال جاهز يضبط المقاس وطريقة الملء دفعة واحدة.
class EditSocialTemplate {
  const EditSocialTemplate(
    this.label,
    this.aspect,
    this.mode,
    this.note,
  );
  final String label;
  final EditAspect aspect;
  final EditAspectMode mode;
  final String note;
}

const List<EditSocialTemplate> kEditSocialTemplates = [
  EditSocialTemplate(
    'حالة واتساب',
    EditAspect.vertical9x16,
    EditAspectMode.blurPad,
    '9:16 — الحالة تُقصّ بعد 30 ثانية غالبًا',
  ),
  EditSocialTemplate(
    'ريلز إنستجرام',
    EditAspect.vertical9x16,
    EditAspectMode.crop,
    '9:16 بملء الإطار',
  ),
  EditSocialTemplate(
    'تيك توك',
    EditAspect.vertical9x16,
    EditAspectMode.crop,
    '9:16 بملء الإطار',
  ),
  EditSocialTemplate(
    'ستوري',
    EditAspect.vertical9x16,
    EditAspectMode.blurPad,
    '9:16 بخلفية ضبابية',
  ),
  EditSocialTemplate(
    'يوتيوب',
    EditAspect.wide16x9,
    EditAspectMode.blurPad,
    '16:9 أفقي',
  ),
  EditSocialTemplate(
    'يوتيوب شورتس',
    EditAspect.vertical9x16,
    EditAspectMode.crop,
    '9:16 — الشورتس حتى 3 دقائق',
  ),
  EditSocialTemplate(
    'بوست مربع',
    EditAspect.square1x1,
    EditAspectMode.crop,
    '1:1',
  ),
  EditSocialTemplate(
    'بوست عمودي',
    EditAspect.portrait4x5,
    EditAspectMode.crop,
    '4:5 أكبر مساحة في الخلاصة',
  ),
];

class EditTemplatesPanel extends StatelessWidget {
  const EditTemplatesPanel({
    super.key,
    required this.project,
    required this.onChanged,
  });

  final EditProject project;
  final EditChanged onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final template in kEditSocialTemplates)
              ChoiceChip(
                label: Text(template.label),
                selected:
                    project.transform.aspect == template.aspect &&
                    project.transform.aspectMode == template.mode,
                onSelected: (_) => onChanged(
                  project.copyWith(
                    transform: project.transform.copyWith(
                      aspect: template.aspect,
                      aspectMode: template.mode,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const PanelNote(
          'القالب يضبط مقاس الإخراج وطريقة ملء الإطار فقط، ولا يغيّر '
          'المقاطع أو العناصر.',
        ),
      ],
    );
  }
}
