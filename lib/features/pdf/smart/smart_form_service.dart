import 'dart:io';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../core/app_state.dart';
import '../pdf_service.dart';

/// AcroForm filling (v5 part 4, tool 5) on syncfusion_flutter_pdf
/// 36.1.28. Verified against the installed package: PdfTextBoxField
/// (text / multiline / password / maxLength), PdfCheckBoxField,
/// PdfRadioButtonListField (items + selectedIndex/selectedValue),
/// PdfComboBoxField and PdfListBoxField (items + selectedIndex(es))
/// are all readable and writable on a loaded document, and
/// PdfForm.flattenAllFields() flattens. PdfButtonField and
/// PdfSignatureField are reported as unsupported in the UI (buttons
/// run actions; signatures need a certificate) — never faked.
enum SmartFieldKind { text, checkBox, radio, combo, listBox, unsupported }

class SmartFormField {
  SmartFormField({
    required this.index,
    required this.name,
    required this.kind,
    this.textValue = '',
    this.checked = false,
    this.options = const [],
    this.selectedIndex = -1,
    this.selectedIndexes = const [],
    this.multiline = false,
    this.readOnly = false,
    this.unsupportedReason = '',
  });

  /// Index into doc.form.fields — the stable handle for saving.
  final int index;
  final String name;
  final SmartFieldKind kind;
  String textValue;
  bool checked;
  final List<String> options;
  int selectedIndex;
  List<int> selectedIndexes;
  final bool multiline;
  final bool readOnly;
  final String unsupportedReason;

  String get kindLabel => switch (kind) {
    SmartFieldKind.text => 'نص',
    SmartFieldKind.checkBox => 'مربع اختيار',
    SmartFieldKind.radio => 'اختيار واحد',
    SmartFieldKind.combo => 'قائمة منسدلة',
    SmartFieldKind.listBox => 'قائمة',
    SmartFieldKind.unsupported => 'غير مدعوم',
  };
}

class SmartFormService {
  SmartFormService._();
  static final SmartFormService instance = SmartFormService._();

  /// Reads every AcroForm field of the document. Throws
  /// FormatException with an Arabic message when there is no form.
  Future<List<SmartFormField>> readFields(
    String path, {
    String? password,
  }) async {
    final doc = await PdfService.instance.open(path, password: password);
    try {
      final fields = doc.form.fields;
      if (fields.count == 0) {
        throw const FormatException(
          'الملف ده مفيهوش نموذج قابل للتعبئة (AcroForm). '
          'جرّب ملف استمارة أو طلب رسمي.',
        );
      }
      return [
        for (var i = 0; i < fields.count; i++) _describe(i, fields[i]),
      ];
    } finally {
      doc.dispose();
    }
  }

  SmartFormField _describe(int index, PdfField field) {
    final name = (field.name ?? '').trim().isEmpty
        ? 'حقل ${index + 1}'
        : field.name!.trim();
    final readOnly = field.readOnly;
    return switch (field) {
      PdfTextBoxField f => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.text,
        textValue: f.text,
        multiline: f.multiline,
        readOnly: readOnly,
      ),
      PdfCheckBoxField f => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.checkBox,
        checked: f.isChecked,
        readOnly: readOnly,
      ),
      PdfRadioButtonListField f => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.radio,
        options: [
          for (var i = 0; i < f.items.count; i++) f.items[i].value,
        ],
        selectedIndex: f.selectedIndex,
        readOnly: readOnly,
      ),
      PdfComboBoxField f => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.combo,
        options: [
          for (var i = 0; i < f.items.count; i++) f.items[i].text,
        ],
        selectedIndex: f.selectedIndex,
        readOnly: readOnly,
      ),
      PdfListBoxField f => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.listBox,
        options: [
          for (var i = 0; i < f.items.count; i++) f.items[i].text,
        ],
        selectedIndexes: f.selectedIndexes,
        readOnly: readOnly,
      ),
      PdfSignatureField _ => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.unsupported,
        readOnly: true,
        unsupportedReason:
            'حقل توقيع رقمي — يحتاج شهادة توقيع، غير مدعوم هنا. '
            'استخدم أداة «توقيع PDF» للتوقيع بالرسم.',
      ),
      PdfButtonField _ => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.unsupported,
        readOnly: true,
        unsupportedReason: 'زر إجراء داخل النموذج، لا يُعبَّأ.',
      ),
      _ => SmartFormField(
        index: index,
        name: name,
        kind: SmartFieldKind.unsupported,
        readOnly: true,
        unsupportedReason: 'نوع حقل غير معروف في هذا الإصدار.',
      ),
    };
  }

  /// Writes the edited values back and saves a copy. With [flatten]
  /// the fields become fixed page content (no longer editable).
  /// Arabic text values get the bundled Tajawal font so they render.
  Future<File> fillAndSave(
    String path, {
    required List<SmartFormField> values,
    bool flatten = false,
    String? password,
  }) async {
    final doc = await PdfService.instance.open(path, password: password);
    try {
      final fields = doc.form.fields;
      final arabicFont = await PdfService.instance.font(12);
      for (final value in values) {
        if (value.index < 0 || value.index >= fields.count) continue;
        if (value.readOnly) continue;
        final field = fields[value.index];
        switch (field) {
          case PdfTextBoxField f:
            if (_hasArabic(value.textValue)) f.font = arabicFont;
            f.text = value.textValue;
          case PdfCheckBoxField f:
            f.isChecked = value.checked;
          case PdfRadioButtonListField f:
            if (value.selectedIndex >= 0) {
              f.selectedIndex = value.selectedIndex;
            }
          case PdfComboBoxField f:
            if (value.selectedIndex >= 0) {
              f.selectedIndex = value.selectedIndex;
            }
          case PdfListBoxField f:
            f.selectedIndexes = value.selectedIndexes;
          default:
            break;
        }
      }
      if (flatten) {
        try {
          doc.form.flattenAllFields();
        } catch (_) {
          // No form dictionary to flatten; the copy is still valid.
        }
      }
      final bytes = await doc.save();
      final file = await OutputDirs.newFile('pdf', 'pdf_form_filled', 'pdf');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } finally {
      doc.dispose();
    }
  }

  bool _hasArabic(String text) =>
      text.runes.any((r) => r >= 0x620 && r <= 0x64A);
}
