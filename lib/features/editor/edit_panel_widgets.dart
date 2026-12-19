/// عناصر لوحات أدوات بسيطة مشتركة: منزلق بعنوان وقيمة، مفتاح، وشرائح
/// اختيار — كل لوحة تبقى 1-3 عناصر ظاهرة قدر الإمكان.
library;

import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import 'edit_project_doc.dart';

/// كل تعديل من اللوحات يمر من هنا: مشروع جديد + مفتاح دمج اختياري
/// (سحب منزلق = خطوة تراجع واحدة).
typedef EditChanged =
    void Function(EditProject project, {String? coalesceKey});

class PanelSlider extends StatelessWidget {
  const PanelSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onChangeEnd,
    this.format,
    this.divisions,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeEnd;
  final String Function(double value)? format;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: palette.text,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              format?.call(value) ?? value.toStringAsFixed(2),
              style: TextStyle(color: palette.muted, fontSize: 12.5),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
          onChangeEnd: (_) => onChangeEnd?.call(),
        ),
      ],
    );
  }
}

class PanelSwitch extends StatelessWidget {
  const PanelSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(
        label,
        style: TextStyle(
          color: palette.text,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(color: palette.muted, fontSize: 11.5),
            ),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// شرائح اختيار أفقية قابلة للتمرير.
class PanelChips<T> extends StatelessWidget {
  const PanelChips({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });
  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final value in values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(labelOf(value)),
                selected: value == selected,
                onSelected: (_) => onSelected(value),
              ),
            ),
        ],
      ),
    );
  }
}

class PanelNote extends StatelessWidget {
  const PanelNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(color: context.palette.muted, fontSize: 12),
      ),
    );
  }
}
