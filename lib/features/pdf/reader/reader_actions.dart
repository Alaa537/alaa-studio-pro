part of 'pdf_reader_pro.dart';

/// Reader actions (search, save annotated copy, text dialog, annotate
/// toggle) split from the main state class to keep files reviewable.
extension _ReaderActions on _PdfReaderProState {
  // ---------------------------------------------------------------- actions
  Future<void> _openSearch() async {
    if (_extracted == null) {
      showSnack(context, 'بجهّز البحث داخل الملف…');
      try {
        _extracted = await extractDocumentText(widget.path);
      } on PdfPasswordException {
        if (mounted) {
          showSnack(
            context,
            'الملف محمي بكلمة مرور، فالبحث مش متاح.',
            error: true,
          );
        }
        return;
      } catch (e) {
        if (mounted) showError(context, e, 'البحث');
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReaderSearchSheet(
        extracted: _extracted!,
        onJump: (hit) => _goToPage(hit.page),
        onHitsChanged: (hits) => _rebuild(() => _hits = hits),
      ),
    );
    if (mounted) _rebuild(() => _hits = const []);
  }

  Future<void> _saveAnnotatedCopy() async {
    if (_engine.document.isEmpty) {
      showSnack(context, 'ارسم أو اكتب حاجة الأول وبعدين احفظ النسخة.');
      return;
    }
    _rebuild(() => _saving = true);
    try {
      final file = await AnnotationFlattener.saveCopy(
        path: widget.path,
        document: _engine.document,
      );
      final rec = await AppState.instance.registerOutput(file, 'pdf');
      // Draft is now baked into the copy; clear it so reopening the
      // original does not resurrect already-saved annotations.
      await _prefs?.remove('annot_draft_$_fileKey');
      if (mounted) await showResultSheet(context, rec, title: 'اتحفظت النسخة بالتعليقات 🎉');
    } on PdfPasswordException {
      if (mounted) {
        showSnack(
          context,
          'الملف محمي بكلمة مرور، فمش قادر أحفظ نسخة بالتعليقات.',
          error: true,
        );
      }
    } catch (e) {
      if (mounted) showError(context, e, 'حفظ النسخة بالتعليقات');
    } finally {
      if (mounted) _rebuild(() => _saving = false);
    }
  }

  Future<void> _onTextTap(int page, NormPoint anchor) async {
    final controller = TextEditingController();
    var fontSize = 0.045;
    final text = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('إضافة نص'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'اكتب النص…',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final (label, size) in [
                    ('صغير', 0.032),
                    ('وسط', 0.045),
                    ('كبير', 0.065),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: fontSize == size,
                      onSelected: (_) => setState(() => fontSize = size),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    _engine.add(
      Annotation(
        id: _engine.nextId(),
        kind: AnnotationKind.text,
        page: page,
        points: [anchor],
        colorArgb: _engine.colorArgb,
        width: _engine.widthNorm,
        text: text.trim(),
        fontSize: fontSize,
      ),
    );
  }

  void _toggleAnnotate() {
    _rebuild(() {
      _annotateMode = !_annotateMode;
      _chromeVisible = true;
    });
    _engine.setTool(
      _annotateMode ? AnnotationTool.pen : AnnotationTool.hand,
    );
    if (_annotateMode && _engine.document.totalCount > 0) {
      showSnack(
        context,
        'رجّعنا مسودة التعليقات (${_engine.document.totalCount}) — كمّل من حيث وقفت.',
      );
    }
  }

}
