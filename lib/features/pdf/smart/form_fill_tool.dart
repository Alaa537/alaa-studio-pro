import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../tools/pdf_tool_common.dart';
import '../tools/pdf_tool_widgets.dart';
import 'smart_base.dart';
import 'smart_form_service.dart';

/// pdf_form_fill — reads AcroForm fields (text / checkbox / radio /
/// combo / list) into a fill-in UI and saves a filled copy, with
/// optional flattening. Signature and button fields are shown with
/// an honest "not supported here" note instead of a fake control.
class PdfFormFillTool extends PdfToolWidget {
  const PdfFormFillTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfFormFillTool> createState() => _PdfFormFillToolState();
}

class _PdfFormFillToolState extends SmartToolState<PdfFormFillTool> {
  List<SmartFormField>? _fields;
  bool _loading = false;
  String? _loadedPath;
  String? _loadError;

  @override
  String get toolId => 'pdf_form_fill';
  @override
  String get runLabel => 'حفظ نسخة معبأة';
  @override
  IconData get runIcon => Icons.assignment_turned_in_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'flatten': false};

  @override
  void onFileChanged(PickedFile? file) {
    _fields = null;
    _loadedPath = null;
    _loadError = null;
    if (file != null) {
      // Probe (page count / password) runs in the base; give it a
      // beat, then read the fields automatically.
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (mounted && _loadedPath != file.path && !_loading) {
          _load(file);
        }
      });
    }
  }

  Future<void> _load(PickedFile file) async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final fields = await SmartFormService.instance.readFields(
        file.path,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _fields = fields;
        _loadedPath = file.path;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (e) {
      if (mounted) showError(context, e, 'قراءة حقول النموذج');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final fields = _fields;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null) ...[
          hintText(context, _loadError!),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: file == null ? null : () => _load(file),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('حاول قراءة الحقول تاني'),
          ),
        ] else if (fields == null)
          OutlinedButton.icon(
            onPressed: file == null ? null : () => _load(file),
            icon: const Icon(Icons.assignment_rounded),
            label: const Text('اقرأ حقول النموذج'),
          )
        else ...[
          sectionLabel(context, 'لقينا ${fields.length} حقل — عبّي اللي تحتاجه'),
          const SizedBox(height: 10),
          for (final field in fields) _fieldWidget(context, field),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('تسطيح الحقول بعد التعبئة'),
            subtitle: const Text(
              'الحقول تبقى جزء ثابت من الصفحة ومش قابلة للتعديل بعد كده',
            ),
            value: settings.getBool('flatten', false),
            onChanged: (v) => settings.set('flatten', v),
          ),
        ],
      ],
    );
  }

  Widget _fieldWidget(BuildContext context, SmartFormField field) {
    final label = '${field.name} (${field.kindLabel})';
    final Widget control = switch (field.kind) {
      SmartFieldKind.text => TextFormField(
        initialValue: field.textValue,
        enabled: !field.readOnly,
        maxLines: field.multiline ? 3 : 1,
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => field.textValue = v,
      ),
      SmartFieldKind.checkBox => CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(field.name),
        value: field.checked,
        onChanged: field.readOnly
            ? null
            : (v) => setState(() => field.checked = v ?? false),
      ),
      SmartFieldKind.radio => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionLabel(context, label),
          for (var i = 0; i < field.options.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                field.selectedIndex == i
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
              ),
              title: Text(field.options[i]),
              onTap: field.readOnly
                  ? null
                  : () => setState(() => field.selectedIndex = i),
            ),
        ],
      ),
      SmartFieldKind.combo => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionLabel(context, label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < field.options.length; i++)
                ChoiceChip(
                  label: Text(field.options[i]),
                  selected: field.selectedIndex == i,
                  onSelected: field.readOnly
                      ? null
                      : (_) => setState(() => field.selectedIndex = i),
                ),
            ],
          ),
        ],
      ),
      SmartFieldKind.listBox => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionLabel(context, label),
          for (var i = 0; i < field.options.length; i++)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(field.options[i]),
              value: field.selectedIndexes.contains(i),
              onChanged: field.readOnly
                  ? null
                  : (v) => setState(() {
                      final next = [...field.selectedIndexes];
                      if (v ?? false) {
                        next.add(i);
                      } else {
                        next.remove(i);
                      }
                      field.selectedIndexes = next;
                    }),
            ),
        ],
      ),
      SmartFieldKind.unsupported => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.info_outline_rounded),
        title: Text(field.name),
        subtitle: Text(field.unsupportedReason),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: control,
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final fields = _fields;
    if (fields == null || _loadedPath != files.first.path) {
      snack('اقرأ حقول النموذج الأول وعبّيها.', error: true);
      return;
    }
    await runPdfJob(
      title: 'تعبئة النموذج',
      resultTitle: 'تم حفظ النسخة المعبأة',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ حفظ النموذج المعبأ…');
        return SmartFormService.instance.fillAndSave(
          files.first.path,
          values: fields,
          flatten: settings.getBool('flatten', false),
          password: password,
        );
      },
    );
  }
}
