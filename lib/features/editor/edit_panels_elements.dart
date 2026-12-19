/// لوحة العناصر: إضافة نص عربي/إنجليزي وملصقات وأشكال ولوجو من المعرض،
/// وتحرير العنصر المحدد (توقيت/حجم/تدوير/لون/حركة دخول وخروج).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/file_service.dart';
import 'edit_ops.dart';
import 'edit_panel_widgets.dart';
import 'edit_project_doc.dart';
import 'edit_sticker_painter.dart';
import 'edit_stickers.dart';

const List<int> _kElementColors = [
  0xFFFFFFFF, 0xFF000000, 0xFFF5C86B, 0xFFFF6B6B,
  0xFF00D4FF, 0xFF2ED573, 0xFFFF4D8D, 0xFF7C4DFF,
];

class EditElementsPanel extends StatelessWidget {
  const EditElementsPanel({
    super.key,
    required this.project,
    required this.playheadSec,
    required this.selectedElementId,
    required this.onChanged,
    required this.onSelectElement,
    required this.onCoalesceEnd,
  });

  final EditProject project;
  final double playheadSec;
  final String? selectedElementId;
  final EditChanged onChanged;
  final ValueChanged<String?> onSelectElement;
  final VoidCallback onCoalesceEnd;

  double get _endAt =>
      (playheadSec + 3).clamp(0, project.outputDurationSec).toDouble();

  void _add(EditElement element) {
    onChanged(project.upsertElement(element));
    onSelectElement(element.id);
  }

  Future<void> _addText(BuildContext context) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('نص جديد'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'اكتب النص (عربي أو إنجليزي)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    _add(
      EditElement(
        id: newEditId('el'),
        kind: EditElementKind.text,
        text: text,
        startSec: playheadSec,
        endSec: _endAt,
        y: 0.8,
        scale: 0.7,
      ),
    );
  }

  Future<void> _addLogo() async {
    final picked = await pickImage();
    if (picked == null) return;
    _add(
      EditElement(
        id: newEditId('el'),
        kind: EditElementKind.logo,
        imagePath: picked.path,
        startSec: 0,
        endSec: project.outputDurationSec,
        x: 0.85,
        y: 0.12,
        scale: 0.22,
        animIn: EditElementAnim.none,
        animOut: EditElementAnim.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = project.elements
        .where((e) => e.id == selectedElementId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _addText(context),
              icon: const Icon(Icons.text_fields_rounded),
              label: const Text('نص'),
            ),
            OutlinedButton.icon(
              onPressed: _addLogo,
              icon: const Icon(Icons.image_outlined),
              label: const Text('لوجو من المعرض'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 118,
          child: GridView.builder(
            scrollDirection: Axis.horizontal,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: kEditStickers.length,
            itemBuilder: (context, i) {
              final sticker = kEditStickers[i];
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _add(
                  EditElement(
                    id: newEditId('el'),
                    kind: sticker.kind,
                    text: sticker.glyph,
                    stickerId: sticker.id,
                    startSec: playheadSec,
                    endSec: _endAt,
                    x: 0.5,
                    y: isFrameSticker(sticker.id) ? 0.5 : 0.35,
                    scale: isFrameSticker(sticker.id) ? 1 : 0.3,
                  ),
                ),
                child: Tooltip(
                  message: sticker.label,
                  child: Container(
                    width: 54,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: sticker.glyph.isNotEmpty
                        ? Center(
                            child: Text(
                              sticker.glyph,
                              style: const TextStyle(fontSize: 26),
                            ),
                          )
                        : EditShapeView(
                            stickerId: sticker.id,
                            color: const Color(0xFFF5C86B),
                          ),
                  ),
                ),
              );
            },
          ),
        ),
        const PanelNote(
          'العنصر الجديد يظهر 3 ثوانٍ من موضع التشغيل الحالي. اسحبه فوق '
          'المعاينة لتحريكه، وعدّل توقيته وحجمه من الأسفل.',
        ),
        if (project.elements.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final element in project.elements)
                ChoiceChip(
                  label: Text(_elementLabel(element)),
                  selected: element.id == selectedElementId,
                  onSelected: (_) => onSelectElement(element.id),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (selected != null) _editor(context, selected),
      ],
    );
  }

  String _elementLabel(EditElement e) => switch (e.kind) {
    EditElementKind.text =>
      e.text.length > 14 ? '${e.text.substring(0, 14)}…' : e.text,
    EditElementKind.logo => 'لوجو',
    _ => stickerById(e.stickerId)?.label ?? 'عنصر',
  };

  Widget _editor(BuildContext context, EditElement element) {
    void update(EditElement next, {String? key}) =>
        onChanged(project.upsertElement(next), coalesceKey: key);
    final duration = project.outputDurationSec;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (element.kind == EditElementKind.text)
          TextFormField(
            key: ValueKey(element.id),
            initialValue: element.text,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'النص'),
            onChanged: (v) =>
                update(element.copyWith(text: v), key: 'text_${element.id}'),
            onEditingComplete: onCoalesceEnd,
          ),
        PanelSlider(
          label: 'يظهر من',
          value: element.startSec,
          min: 0,
          max: duration,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) => update(
            element.copyWith(
              startSec: v.clamp(0, element.endSec - 0.1).toDouble(),
            ),
            key: 'el_start_${element.id}',
          ),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'يختفي عند',
          value: element.endSec,
          min: 0,
          max: duration,
          format: (v) => '${v.toStringAsFixed(1)} ث',
          onChanged: (v) => update(
            element.copyWith(
              endSec: v.clamp(element.startSec + 0.1, duration).toDouble(),
            ),
            key: 'el_end_${element.id}',
          ),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'الحجم',
          value: element.scale,
          min: 0.08,
          max: 1,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) =>
              update(element.copyWith(scale: v), key: 'el_scale'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'التدوير',
          value: element.rotationDeg,
          min: -180,
          max: 180,
          format: (v) => '${v.round()}°',
          onChanged: (v) =>
              update(element.copyWith(rotationDeg: v), key: 'el_rot'),
          onChangeEnd: onCoalesceEnd,
        ),
        PanelSlider(
          label: 'الشفافية',
          value: element.opacity,
          min: 0.1,
          max: 1,
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) =>
              update(element.copyWith(opacity: v), key: 'el_opacity'),
          onChangeEnd: onCoalesceEnd,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final argb in _kElementColors)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: InkWell(
                  onTap: () => update(element.copyWith(colorArgb: argb)),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(argb),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: element.colorArgb == argb
                            ? Colors.white
                            : Colors.grey,
                        width: element.colorArgb == argb ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (element.kind == EditElementKind.text)
          PanelSwitch(
            label: 'خلفية داكنة خلف النص',
            value: element.backgroundArgb != null,
            onChanged: (v) => update(
              v
                  ? element.copyWith(backgroundArgb: 0xAA000000)
                  : element.copyWith(clearBackground: true),
            ),
          ),
        const Text(
          'حركة الدخول',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        PanelChips<EditElementAnim>(
          values: EditElementAnim.values,
          selected: element.animIn,
          labelOf: (v) => v.label,
          onSelected: (v) => update(element.copyWith(animIn: v)),
        ),
        const Text(
          'حركة الخروج',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        PanelChips<EditElementAnim>(
          values: EditElementAnim.values,
          selected: element.animOut,
          labelOf: (v) => v.label,
          onSelected: (v) => update(element.copyWith(animOut: v)),
        ),
        TextButton.icon(
          onPressed: () {
            onChanged(project.removeElement(element.id));
            onSelectElement(null);
          },
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text('حذف العنصر'),
        ),
      ],
    );
  }
}
