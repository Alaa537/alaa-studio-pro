import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' show PdfCompressionLevel;

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart' show StudioTab;
import '../../../core/widgets.dart' show GradientIcon;
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../page_picker.dart';
import 'pdf_placement.dart';

/// Small shared controls for the PDF tools, bound to the persisted
/// ToolSettingsController (last-used settings per tool).

const List<Color> kPdfTextColors = [
  Color(0xFF1E1E3C),
  Color(0xFFD32F2F),
  Color(0xFF1565C0),
  Color(0xFF2E7D32),
  Color(0xFF6A1B9A),
  Color(0xFFF57C00),
  Colors.white,
];

Widget sectionLabel(BuildContext context, String text) =>
    Text(text, style: Theme.of(context).textTheme.titleSmall);

Widget hintText(BuildContext context, String text) =>
    Text(text, style: Theme.of(context).textTheme.bodySmall);

/// Compression level chips; stored as the enum name string.
Widget compressionChips(
  ToolSettingsController settings, {
  String key = 'compression',
}) {
  final current = settings.getString(key, 'normal');
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (label, value) in const [
        ('بدون ضغط', 'none'),
        ('عادي', 'normal'),
        ('أقصى ضغط', 'best'),
      ])
        ChoiceChip(
          label: Text(label),
          selected: current == value,
          onSelected: (_) => settings.set(key, value),
        ),
    ],
  );
}

PdfCompressionLevel compressionLevel(ToolSettingsController settings) =>
    switch (settings.getString('compression', 'normal')) {
      'none' => PdfCompressionLevel.none,
      'best' => PdfCompressionLevel.best,
      _ => PdfCompressionLevel.normal,
    };

/// Corner chips for stamp-like tools.
Widget cornerChips(
  ToolSettingsController settings, {
  String key = 'corner',
  bool includeCenter = true,
}) {
  final current = settings.getString(key, 'bottomRight');
  final corners = includeCenter
      ? kStampCorners
      : kStampCorners.where((c) => c != 'center').toList();
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final corner in corners)
        ChoiceChip(
          label: Text(cornerLabel(corner)),
          selected: current == corner,
          onSelected: (_) => settings.set(key, corner),
        ),
    ],
  );
}

/// Label + slider + value, wrapping safely at large font scales.
Widget sliderRow({
  required BuildContext context,
  required String label,
  required double value,
  required double min,
  required double max,
  required String display,
  required ValueChanged<double> onChanged,
  int? divisions,
}) {
  return Row(
    children: [
      SizedBox(
        width: 92,
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      Expanded(
        child: Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ),
      SizedBox(width: 64, child: Text(display, textAlign: TextAlign.end)),
    ],
  );
}

/// Color swatches; stored as ARGB int in settings.
Widget colorRow(ToolSettingsController settings, {String key = 'color'}) {
  final selected = settings.getInt(key, kPdfTextColors.first.toARGB32());
  return Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final c in kPdfTextColors)
        GestureDetector(
          onTap: () => settings.set(key, c.toARGB32()),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected == c.toARGB32()
                    ? AppColors.gold
                    : AppColors.stroke,
                width: selected == c.toARGB32() ? 3 : 1,
              ),
            ),
            child: selected == c.toARGB32()
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: c == Colors.white ? Colors.black : Colors.white,
                  )
                : null,
          ),
        ),
    ],
  );
}

Color colorSetting(ToolSettingsController settings, {String key = 'color'}) =>
    Color(settings.getInt(key, kPdfTextColors.first.toARGB32()));

/// Page-number text field (advanced fallback for placement tools).
Widget pageNumberField(
  TextEditingController controller, {
  int? pages,
  String label = 'رقم الصفحة',
}) {
  return TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      labelText: label,
      helperText: pages == null ? null : 'من 1 إلى $pages',
      prefixIcon: const Icon(Icons.numbers_rounded),
    ),
  );
}

/// Summary line for a visual page selection, e.g. «محدد 3 صفحات: 1-3».
Widget selectionSummary(BuildContext context, List<int> selected) {
  if (selected.isEmpty) {
    return hintText(context, 'لسه مخترتش صفحات.');
  }
  return hintText(
    context,
    'محدد ${selected.length} صفحة: ${indicesToRangeText(selected)}',
  );
}

/// Opens the full-screen visual page picker and returns its result,
/// or null when the user backed out.
Future<PagePickerResult?> openPagePicker(
  BuildContext context, {
  required String path,
  List<int> initialSelected = const [],
  Map<int, int> initialRotations = const {},
  Set<int> initialDeleted = const {},
  bool showPageActions = false,
  bool singleSelect = false,
  String title = 'اختيار الصفحات',
}) {
  AppState.instance.tap();
  return Navigator.of(context).push<PagePickerResult>(
    MaterialPageRoute(
      builder: (_) => PagePickerScreen(
        path: path,
        initialSelected: initialSelected,
        initialRotations: initialRotations,
        initialDeleted: initialDeleted,
        showPageActions: showPageActions,
        singleSelect: singleSelect,
        title: title,
      ),
    ),
  );
}

/// File info line: pages + size (+ password note).
Widget fileInfoLine(
  BuildContext context,
  PickedFile file, {
  int? pages,
  bool unlocked = false,
}) {
  return hintText(
    context,
    '${pages == null ? '' : '$pages صفحة • '}${formatBytes(file.sizeBytes)}'
    '${unlocked ? ' • مفتوح بكلمة مرور' : ''}',
  );
}

/// Progress / cancel dialog shown while a PDF job runs.
class PdfProgressDialog extends StatelessWidget {
  const PdfProgressDialog({
    super.key,
    required this.title,
    required this.progress,
    required this.stage,
    required this.onCancel,
  });

  final String title;
  final ValueNotifier<double?> progress;
  final ValueNotifier<String?> stage;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = studioGradient(StudioTab.pdf);
    return AlertDialog(
      content: ValueListenableBuilder<double?>(
        valueListenable: progress,
        builder: (context, value, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GradientIcon(
              icon: Icons.picture_as_pdf_rounded,
              colors: colors,
              size: 62,
              iconSize: 30,
            ),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            ValueListenableBuilder<String?>(
              valueListenable: stage,
              builder: (context, s, _) => Text(
                s ??
                    (value == null
                        ? 'بنجهّز المعالجة، استنى لحظة'
                        : 'خلصنا ${(value * 100).round()}%'),
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 9,
                backgroundColor: AppColors.stroke,
                valueColor: AlwaysStoppedAnimation(colors.first),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: onCancel,
          icon: const Icon(Icons.close_rounded),
          label: const Text('إلغاء'),
        ),
      ],
    );
  }
}
