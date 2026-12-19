import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import 'annotation_engine.dart';

/// Floating capsule toolbar for annotation mode: tools, ink colors
/// (presets + custom HSV), stroke width, undo/redo, clear page and
/// "save annotated copy". Pure presentation — all state lives in [engine].
class AnnotationToolbar extends StatelessWidget {
  const AnnotationToolbar({
    super.key,
    required this.engine,
    required this.onSaveCopy,
    required this.onClearPage,
    required this.saving,
  });

  final AnnotationEngine engine;
  final VoidCallback onSaveCopy;
  final VoidCallback onClearPage;
  final bool saving;

  static const _tools = <(AnnotationTool, IconData, String)>[
    (AnnotationTool.hand, Icons.pan_tool_rounded, 'يد (تنقّل)'),
    (AnnotationTool.pen, Icons.edit_rounded, 'قلم'),
    (AnnotationTool.highlighter, Icons.highlight_rounded, 'ماركر'),
    (AnnotationTool.eraser, Icons.auto_fix_off_rounded, 'ممحاة'),
    (AnnotationTool.text, Icons.text_fields_rounded, 'نص'),
    (AnnotationTool.rect, Icons.crop_square_rounded, 'مستطيل'),
    (AnnotationTool.circle, Icons.circle_outlined, 'دائرة'),
    (AnnotationTool.line, Icons.horizontal_rule_rounded, 'خط'),
    (AnnotationTool.arrow, Icons.north_east_rounded, 'سهم'),
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: engine,
      builder: (context, _) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.card.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppColors.stroke),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (tool, icon, label) in _tools)
                      _ToolButton(
                        icon: icon,
                        tooltip: label,
                        selected: engine.tool == tool,
                        onTap: () => engine.setTool(tool),
                      ),
                    _divider(),
                    _ToolButton(
                      icon: Icons.undo_rounded,
                      tooltip: 'تراجع',
                      selected: false,
                      enabled: engine.canUndo,
                      onTap: engine.undo,
                    ),
                    _ToolButton(
                      icon: Icons.redo_rounded,
                      tooltip: 'إعادة',
                      selected: false,
                      enabled: engine.canRedo,
                      onTap: engine.redo,
                    ),
                    _divider(),
                    _ToolButton(
                      icon: Icons.layers_clear_rounded,
                      tooltip: 'مسح تعليقات الصفحة',
                      selected: false,
                      onTap: onClearPage,
                    ),
                    _ToolButton(
                      icon: saving
                          ? Icons.hourglass_top_rounded
                          : Icons.save_alt_rounded,
                      tooltip: 'حفظ نسخة بالتعليقات',
                      selected: true,
                      enabled: !saving,
                      onTap: onSaveCopy,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in kAnnotationPresetColors)
                      _ColorDot(
                        argb: c,
                        selected: engine.colorArgb == c,
                        onTap: () => engine.setColor(c),
                      ),
                    _CustomColorDot(
                      currentArgb: engine.colorArgb,
                      onPicked: engine.setColor,
                    ),
                    _divider(),
                    for (var i = 0; i < kAnnotationWidths.length; i++)
                      _WidthDot(
                        widthNorm: kAnnotationWidths[i],
                        selected: engine.widthNorm == kAnnotationWidths[i],
                        onTap: () => engine.setWidth(kAnnotationWidths[i]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _divider() => Container(
    width: 1,
    height: 26,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: AppColors.stroke,
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = studioGradient(StudioTab.pdf).first;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.22) : null,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(
            icon,
            size: 21,
            color: !enabled
                ? AppColors.muted.withValues(alpha: 0.4)
                : selected
                ? accent
                : AppColors.text,
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.argb,
    required this.selected,
    required this.onTap,
  });

  final int argb;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: Color(argb),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.stroke,
            width: selected ? 3 : 1,
          ),
        ),
      ),
    );
  }
}

class _WidthDot extends StatelessWidget {
  const _WidthDot({
    required this.widthNorm,
    required this.selected,
    required this.onTap,
  });

  final double widthNorm;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dot = (widthNorm * 900).clamp(4.0, 18.0);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.stroke,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: Container(
          width: dot,
          height: dot,
          decoration: BoxDecoration(
            color: AppColors.text,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

/// Rainbow dot opening a simple HSV picker (hue / saturation / value).
class _CustomColorDot extends StatelessWidget {
  const _CustomColorDot({required this.currentArgb, required this.onPicked});

  final int currentArgb;
  final ValueChanged<int> onPicked;

  @override
  Widget build(BuildContext context) {
    final isCustom = !kAnnotationPresetColors.contains(currentArgb);
    return GestureDetector(
      onTap: () async {
        final picked = await showDialog<int>(
          context: context,
          builder: (_) => _HsvPickerDialog(initialArgb: currentArgb),
        );
        if (picked != null) onPicked(picked);
      },
      child: Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const SweepGradient(
            colors: [
              Color(0xFFFF0000),
              Color(0xFFFFFF00),
              Color(0xFF00FF00),
              Color(0xFF00FFFF),
              Color(0xFF0000FF),
              Color(0xFFFF00FF),
              Color(0xFFFF0000),
            ],
          ),
          border: Border.all(
            color: isCustom ? AppColors.gold : AppColors.stroke,
            width: isCustom ? 3 : 1,
          ),
        ),
        child: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
      ),
    );
  }
}

class _HsvPickerDialog extends StatefulWidget {
  const _HsvPickerDialog({required this.initialArgb});

  final int initialArgb;

  @override
  State<_HsvPickerDialog> createState() => _HsvPickerDialogState();
}

class _HsvPickerDialogState extends State<_HsvPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(Color(widget.initialArgb));

  Widget _slider(
    String label,
    double value,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 64, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(0.0, max),
            max: max,
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    return AlertDialog(
      title: const Text('لون مخصص'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 52,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.stroke),
            ),
          ),
          const SizedBox(height: 10),
          _slider('الدرجة', _hsv.hue, 360, (v) => _hsv = _hsv.withHue(v)),
          _slider('التشبع', _hsv.saturation, 1, (v) => _hsv = _hsv.withSaturation(v)),
          _slider('السطوع', _hsv.value, 1, (v) => _hsv = _hsv.withValue(v)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, color.toARGB32()),
          child: const Text('استخدام اللون'),
        ),
      ],
    );
  }
}
