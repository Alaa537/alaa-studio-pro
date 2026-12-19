import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../tools/pdf_tool_common.dart';
import '../tools/pdf_tool_widgets.dart';
import 'smart_base.dart';
import 'smart_logic.dart';
import 'smart_service.dart';

/// pdf_redact_auto — finds sensitive text (emails, phones, long
/// numbers, user words), previews every location for confirmation,
/// then removes it for real: affected pages are re-rendered as
/// images with the boxes painted in, so no copyable text remains
/// under the cover (unlike the visual-only pdf_redact).
class PdfRedactAutoTool extends PdfToolWidget {
  const PdfRedactAutoTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfRedactAutoTool> createState() => _PdfRedactAutoToolState();
}

class _PdfRedactAutoToolState extends SmartToolState<PdfRedactAutoTool> {
  RedactScan? _scan;
  final Set<int> _excluded = {};
  int _previewPage = 0;
  bool _scanning = false;
  String? _scannedPath;

  @override
  String get toolId => 'pdf_redact_auto';
  @override
  String get runLabel => 'تغطية المحدد وحفظ نسخة آمنة';
  @override
  IconData get runIcon => Icons.visibility_off_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {
    'emails': true,
    'phones': true,
    'longNumbers': true,
  };

  @override
  void onFileChanged(PickedFile? file) {
    _scan = null;
    _excluded.clear();
    _scannedPath = null;
  }

  List<RedactHit> get _selected => [
    if (_scan != null)
      for (var i = 0; i < _scan!.hits.length; i++)
        if (!_excluded.contains(i)) _scan!.hits[i],
  ];

  Future<void> _runScan(
    PickedFile file,
    ToolSettingsController settings,
  ) async {
    setState(() => _scanning = true);
    try {
      final words = ctrl('words').text
          .split(RegExp(r'[,،\n]'))
          .map((w) => w.trim())
          .where((w) => w.isNotEmpty)
          .toList();
      final scan = await SmartPdfService.instance.scanForRedaction(
        file.path,
        words: words,
        emails: settings.getBool('emails', true),
        phones: settings.getBool('phones', true),
        longNumbers: settings.getBool('longNumbers', true),
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _scan = scan;
        _excluded.clear();
        _scannedPath = file.path;
        _previewPage = scan.hits.isEmpty ? 0 : scan.hits.first.pageIndex;
      });
      if (scan.hits.isEmpty) {
        snack('ملقيناش بيانات حساسة بالأنماط المختارة في الملف ده.');
      }
    } catch (e) {
      if (mounted) showError(context, e, 'البحث عن البيانات الحساسة');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final scan = _scan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl('words'),
          decoration: const InputDecoration(
            labelText: 'كلمات أو أسماء عايز تخفيها (اختياري)',
            hintText: 'مثال: اسم الشركة، رقم العميل — افصل بفاصلة',
            prefixIcon: Icon(Icons.text_fields_rounded),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('بريد إلكتروني'),
          value: settings.getBool('emails', true),
          onChanged: (v) => settings.set('emails', v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('أرقام هاتف'),
          value: settings.getBool('phones', true),
          onChanged: (v) => settings.set('phones', v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('أرقام طويلة (10 أرقام فأكثر)'),
          subtitle: const Text('رقم قومي، بطاقة، حساب بنكي…'),
          value: settings.getBool('longNumbers', true),
          onChanged: (v) => settings.set('longNumbers', v),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: file == null || _scanning
              ? null
              : () => _runScan(file, settings),
          icon: _scanning
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.search_rounded),
          label: Text(_scanning ? 'جارٍ البحث…' : 'ابحث واعرض الأماكن'),
        ),
        if (scan != null && scan.hits.isNotEmpty && file != null) ...[
          const SizedBox(height: 14),
          sectionLabel(context, _summary(scan)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final page in scan.affectedPages.toList()..sort())
                ChoiceChip(
                  label: Text('صفحة ${page + 1}'),
                  selected: _previewPage == page,
                  onSelected: (_) => setState(() => _previewPage = page),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SmartPagePreview(
            path: file.path,
            pageIndex: _previewPage,
            overlay: (context, size) => _boxesOverlay(scan, size),
          ),
          const SizedBox(height: 8),
          hintText(
            context,
            'المربعات الحمراء هي اللي هتتغطى. شيل العلامة من أي '
            'عنصر عايز تسيبه ظاهر.',
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < scan.hits.length; i++)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: !_excluded.contains(i),
              title: Text(
                scan.hits[i].text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${scan.hits[i].kind.label} • صفحة ${scan.hits[i].pageIndex + 1}',
              ),
              onChanged: (v) => setState(() {
                if (v ?? true) {
                  _excluded.remove(i);
                } else {
                  _excluded.add(i);
                }
              }),
            ),
        ],
        const SizedBox(height: 10),
        hintText(
          context,
          'التغطية هنا حقيقية: الصفحات المتأثرة بتتحول لصور '
          'والمربعات بتترسم فيها، فالنص المخفي بيتمسح فعليًا '
          'ومش بيبقى قابل للنسخ أو البحث. باقي الصفحات بتفضل '
          'زي ما هي. ملحوظة: النص اللي في صور ممسوحة مش بيتلاقى '
          'بالبحث النصي.',
        ),
      ],
    );
  }

  String _summary(RedactScan scan) {
    final counts = <RedactPatternKind, int>{};
    for (final h in _selected) {
      counts[h.kind] = (counts[h.kind] ?? 0) + 1;
    }
    final parts = [
      for (final e in counts.entries) '${e.value} ${e.key.label}',
    ];
    return 'لقينا ${_selected.length} عنصر في '
        '${scan.affectedPages.length} صفحة: ${parts.join('، ')}';
  }

  Widget _boxesOverlay(RedactScan scan, Size size) {
    final pageSize = scan.pageSizes[_previewPage];
    return Stack(
      children: [
        for (var i = 0; i < scan.hits.length; i++)
          if (scan.hits[i].pageIndex == _previewPage &&
              !_excluded.contains(i))
            Positioned(
              left: scan.hits[i].bounds.left / pageSize.width * size.width,
              top: scan.hits[i].bounds.top / pageSize.height * size.height,
              width: scan.hits[i].bounds.width / pageSize.width * size.width,
              height:
                  scan.hits[i].bounds.height / pageSize.height * size.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.35),
                  border: Border.all(color: Colors.red, width: 1.5),
                ),
              ),
            ),
      ],
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    if (_scan == null || _scannedPath != files.first.path) {
      snack('ابحث الأول واعرض الأماكن عشان تأكد التغطية.', error: true);
      return;
    }
    final selected = _selected;
    if (selected.isEmpty) {
      snack('مفيش عناصر محددة للتغطية.', error: true);
      return;
    }
    await runPdfJob(
      title: 'التغطية التلقائية الآمنة',
      resultTitle: 'تمت التغطية وإزالة النص فعليًا',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) => SmartPdfService.instance.applySecureRedaction(
        files.first.path,
        hits: selected,
        password: password,
        onProgress: (p, stage) => ctx.reportProgress(p, stage: stage),
        isCancelled: () => ctx.isCancelled,
      ),
    );
  }
}
