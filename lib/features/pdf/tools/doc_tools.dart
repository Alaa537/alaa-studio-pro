import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import 'pdf_tool_common.dart';
import 'pdf_tool_widgets.dart';

/// pdf_text_to_pdf — create a PDF from typed text (no input file).
class PdfTextToPdfTool extends PdfToolWidget {
  const PdfTextToPdfTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfTextToPdfTool> createState() => _PdfTextToPdfToolState();
}

class _PdfTextToPdfToolState extends PdfToolState<PdfTextToPdfTool> {
  @override
  String get toolId => 'pdf_text_to_pdf';
  @override
  String get runLabel => 'إنشاء ملف PDF';
  @override
  IconData get runIcon => Icons.note_alt_rounded;
  @override
  bool get requireFile => false;
  @override
  bool get hasAdvanced => true;
  @override
  Map<String, Object?> get defaultSettings => const {'fontSize': 16.0};

  @override
  void probe(List<PickedFile> files) {}

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl('title'),
          decoration: const InputDecoration(
            labelText: 'العنوان (اختياري)',
            prefixIcon: Icon(Icons.title_rounded),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: ctrl('body'),
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'النص',
            hintText: 'اكتب أو الصق النص هنا…',
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
  }

  @override
  Widget advancedSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final fontSize = settings.getDouble('fontSize', 16);
    return sliderRow(
      context: context,
      label: 'حجم الخط',
      value: fontSize,
      min: 11,
      max: 28,
      display: '${fontSize.round()}',
      divisions: 17,
      onChanged: (v) => settings.set('fontSize', v),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    if (ctrl('body').text.trim().isEmpty && ctrl('title').text.trim().isEmpty) {
      snack('اكتب نص الأول.', error: true);
      return;
    }
    await runPdfJob(
      title: 'إنشاء PDF من النص',
      resultTitle: 'تم إنشاء ملف PDF',
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ إنشاء الملف…');
        return PdfService.instance.textToPdf(
          title: ctrl('title').text,
          body: ctrl('body').text,
          fontSize: settings.getDouble('fontSize', 16),
        );
      },
    );
  }
}

/// pdf_extract_text — extract text as a TXT file.
class PdfExtractTextTool extends PdfToolWidget {
  const PdfExtractTextTool({
    super.key,
    super.initialFiles,
    super.presetSettings,
  });

  @override
  State<PdfExtractTextTool> createState() => _PdfExtractTextToolState();
}

class _PdfExtractTextToolState extends PdfToolState<PdfExtractTextTool> {
  @override
  String get toolId => 'pdf_extract_text';
  @override
  String get runLabel => 'استخراج النص كملف TXT';
  @override
  IconData get runIcon => Icons.text_snippet_rounded;

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (file != null) ...[
          fileInfoLine(context, file, pages: pages, unlocked: password != null),
          const SizedBox(height: 10),
        ],
        hintText(
          context,
          'هنطلّع الكلام من كل صفحة ونحفظه ملف نصي في مكتبتي. '
          'لو الملف صور ممسوحة ضوئيًا، ممكن ما يكونش فيه نص قابل للاستخراج.',
        ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    await runJob(
      title: 'استخراج النص',
      outputKind: 'text',
      resultOf: (f) => f,
      resultTitle: 'تم استخراج النص',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ استخراج النص…');
        return PdfService.instance.extractText(
          files.first.path,
          password: password,
        );
      },
    );
  }
}

/// pdf_password — protect with a password, or remove protection.
class PdfPasswordTool extends PdfToolWidget {
  const PdfPasswordTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfPasswordTool> createState() => _PdfPasswordToolState();
}

class _PdfPasswordToolState extends PdfToolState<PdfPasswordTool> {
  @override
  String get toolId => 'pdf_password';
  @override
  String get runLabel => 'تنفيذ';
  @override
  IconData get runIcon => Icons.lock_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'protect': true};

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final protect = settings.getBool('protect', true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('حماية بكلمة مرور'),
              selected: protect,
              onSelected: (_) => settings.set('protect', true),
            ),
            ChoiceChip(
              label: const Text('إزالة الحماية'),
              selected: !protect,
              onSelected: (_) => settings.set('protect', false),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (protect)
          TextField(
            controller: ctrl('newPassword'),
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور الجديدة',
              helperText: '4 حروف على الأقل — احفظها كويس',
              prefixIcon: Icon(Icons.lock_rounded),
            ),
          )
        else
          hintText(
            context,
            password != null
                ? 'الملف مفتوح حاليًا بكلمة المرور. هنحفظ نسخة من غير حماية.'
                : 'لو الملف محمي، هنطلب منك كلمة المرور الأول.',
          ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    if (settings.getBool('protect', true)) {
      if (ctrl('newPassword').text.trim().length < 4) {
        snack('كلمة المرور لازم تكون 4 حروف على الأقل.', error: true);
        return;
      }
      await runPdfJob(
        title: 'حماية الملف',
        resultTitle: 'تمت حماية الملف',
        originalSizeBytes: files.first.sizeBytes,
        runner: (ctx) async {
          ctx.reportProgress(null, stage: 'جارٍ حماية الملف…');
          return PdfService.instance.protect(
            files.first.path,
            newPassword: ctrl('newPassword').text,
            currentPassword: password,
          );
        },
      );
    } else {
      var pw = password;
      pw ??= await askPassword();
      if (pw == null || pw.isEmpty || !mounted) return;
      await runPdfJob(
        title: 'إزالة الحماية',
        resultTitle: 'تم حفظ نسخة بدون حماية',
        originalSizeBytes: files.first.sizeBytes,
        runner: (ctx) async {
          ctx.reportProgress(null, stage: 'جارٍ إزالة الحماية…');
          return PdfService.instance.removePassword(
            files.first.path,
            password: pw!,
          );
        },
      );
    }
  }
}

/// pdf_metadata — read / write title, author, subject, keywords.
class PdfMetadataTool extends PdfToolWidget {
  const PdfMetadataTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfMetadataTool> createState() => _PdfMetadataToolState();
}

class _PdfMetadataToolState extends PdfToolState<PdfMetadataTool> {
  bool _reading = false;

  @override
  String get toolId => 'pdf_metadata';
  @override
  String get runLabel => 'حفظ البيانات في نسخة جديدة';
  @override
  IconData get runIcon => Icons.save_rounded;

  Future<void> _loadMetadata(PickedFile file) async {
    if (_reading) return;
    setState(() => _reading = true);
    try {
      final meta = await PdfService.instance.readMetadata(
        file.path,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        ctrl('title').text = meta.title;
        ctrl('author').text = meta.author;
        ctrl('subject').text = meta.subject;
        ctrl('keywords').text = meta.keywords;
      });
      snack('تمت قراءة بيانات الملف');
    } on PdfPasswordException {
      snack('الملف محمي بكلمة مرور أو كلمة المرور غلط.', error: true);
    } catch (e) {
      if (mounted) showError(context, e, 'قراءة البيانات');
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Widget _field(String key, String label, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: ctrl(key),
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    ),
  );

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: file == null || _reading
              ? null
              : () => _loadMetadata(file),
          icon: _reading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_rounded),
          label: const Text('قراءة البيانات الحالية من الملف'),
        ),
        const SizedBox(height: 16),
        _field('title', 'عنوان الملف', Icons.title_rounded),
        _field('author', 'اسم المؤلف', Icons.person_rounded),
        _field('subject', 'الموضوع', Icons.subject_rounded),
        _field('keywords', 'كلمات مفتاحية (افصل بفاصلة)', Icons.key_rounded),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    await runPdfJob(
      title: 'حفظ بيانات الملف',
      resultTitle: 'تم حفظ البيانات',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ حفظ البيانات…');
        return PdfService.instance.writeMetadata(
          files.first.path,
          metadata: PdfMetadata(
            title: ctrl('title').text,
            author: ctrl('author').text,
            subject: ctrl('subject').text,
            keywords: ctrl('keywords').text,
          ),
          password: password,
        );
      },
    );
  }
}
