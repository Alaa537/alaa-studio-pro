import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import '../pdf_service.dart';
import '../tools/pdf_tool_common.dart';
import '../tools/pdf_tool_widgets.dart';
import 'smart_base.dart';
import 'smart_logic.dart';
import 'smart_service.dart';

/// pdf_blank_pages — measures every page's content ratio from a
/// rendered thumbnail, shows the pages with their ratios, and
/// deletes the confirmed blank ones. Sensitivity controls how
/// strict "blank" is (stray marks / page numbers).
class PdfBlankPagesTool extends PdfToolWidget {
  const PdfBlankPagesTool({super.key, super.initialFiles, super.presetSettings});

  @override
  State<PdfBlankPagesTool> createState() => _PdfBlankPagesToolState();
}

class _PdfBlankPagesToolState extends SmartToolState<PdfBlankPagesTool> {
  List<PageBlankInfo>? _infos;
  final Set<int> _selected = {};
  bool _analyzing = false;
  String? _analyzedPath;

  @override
  String get toolId => 'pdf_blank_pages';
  @override
  String get runLabel => 'حذف الصفحات المحددة وحفظ';
  @override
  IconData get runIcon => Icons.cleaning_services_rounded;
  @override
  Map<String, Object?> get defaultSettings => const {'sensitivity': 0.4};

  @override
  void onFileChanged(PickedFile? file) {
    _infos = null;
    _selected.clear();
    _analyzedPath = null;
  }

  void _applySensitivity(double sensitivity) {
    final infos = _infos;
    if (infos == null) return;
    _selected
      ..clear()
      ..addAll([
        for (final info in infos)
          if (isBlankRatio(info.ratio, sensitivity)) info.index,
      ]);
  }

  Future<void> _analyze(
    PickedFile file,
    ToolSettingsController settings,
  ) async {
    setState(() => _analyzing = true);
    try {
      final infos = await SmartPdfService.instance.analyzeBlankPages(
        file.path,
      );
      if (!mounted) return;
      setState(() {
        _infos = infos;
        _analyzedPath = file.path;
        _applySensitivity(settings.getDouble('sensitivity', 0.4));
      });
      if (_selected.isEmpty) {
        snack('ملقيناش صفحات فاضية بالحساسية الحالية. زوّد الحساسية وجرّب.');
      }
    } catch (e) {
      if (e is FormatException) {
        snack(e.message, error: true);
      } else if (mounted) {
        showError(context, e, 'فحص الصفحات الفاضية');
      }
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  @override
  Widget basicSettings(
    BuildContext context,
    ToolSettingsController settings,
    List<PickedFile> files,
  ) {
    final file = files.firstOrNull;
    final sensitivity = settings.getDouble('sensitivity', 0.4);
    final infos = _infos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sliderRow(
          context: context,
          label: 'الحساسية',
          value: sensitivity,
          min: 0,
          max: 1,
          display: '${(sensitivity * 100).round()}%',
          onChanged: (v) {
            settings.set('sensitivity', v);
            setState(() => _applySensitivity(v));
          },
        ),
        hintText(
          context,
          'حساسية قليلة: الصفحات البيضاء تمامًا بس. حساسية عالية: '
          'الصفحات اللي فيها علامة صغيرة أو رقم صفحة بس كمان.',
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: file == null || _analyzing
              ? null
              : () => _analyze(file, settings),
          icon: _analyzing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.search_rounded),
          label: Text(_analyzing ? 'جارٍ الفحص…' : 'افحص الصفحات'),
        ),
        if (infos != null) ...[
          const SizedBox(height: 14),
          sectionLabel(
            context,
            'محدد للحذف: ${_selected.length} من ${infos.length} صفحة — '
            'اضغط على أي صفحة لتغيير تحديدها',
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.62,
            ),
            itemCount: infos.length,
            itemBuilder: (context, i) => _pageCell(context, infos[i]),
          ),
        ],
      ],
    );
  }

  Widget _pageCell(BuildContext context, PageBlankInfo info) {
    final selected = _selected.contains(info.index);
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () => setState(() {
        if (selected) {
          _selected.remove(info.index);
        } else {
          _selected.add(info.index);
        }
      }),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(
            color: selected ? Colors.redAccent : theme.dividerColor,
            width: selected ? 2.5 : 1,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(9),
                ),
                child: info.thumbBytes == null
                    ? const Center(child: Icon(Icons.description_rounded))
                    : Image.memory(
                        info.thumbBytes!,
                        fit: BoxFit.cover,
                        width: double.infinity,
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'صفحة ${info.index + 1} • محتوى '
                '${(info.ratio * 100).toStringAsFixed(1)}%'
                '${selected ? ' • هتتحذف' : ''}',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Future<void> onRun(
    List<PickedFile> files,
    ToolSettingsController settings,
  ) async {
    final infos = _infos;
    if (infos == null || _analyzedPath != files.first.path) {
      snack('افحص الصفحات الأول عشان تأكد اللي هيتحذف.', error: true);
      return;
    }
    if (_selected.isEmpty) {
      snack('مفيش صفحات محددة للحذف.', error: true);
      return;
    }
    if (_selected.length >= infos.length) {
      snack('مش هينفع تحذف كل الصفحات. سيب صفحة واحدة على الأقل.',
          error: true);
      return;
    }
    final kept = [
      for (final info in infos)
        if (!_selected.contains(info.index)) info.index,
    ];
    await runPdfJob(
      title: 'حذف الصفحات الفاضية',
      resultTitle: 'تم حذف الصفحات الفاضية',
      originalSizeBytes: files.first.sizeBytes,
      runner: (ctx) async {
        ctx.reportProgress(null, stage: 'جارٍ حذف الصفحات الفاضية…');
        return PdfService.instance.organize(
          files.first.path,
          order: kept,
          rotations: const {},
          password: password,
        );
      },
    );
  }
}
