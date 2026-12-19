import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart' show formatDate;
import 'ffmpeg_capabilities.dart';

/// Hidden debug screen: shows which FFmpeg filters/encoders this
/// device's FFmpegKit build actually has.
///
/// Not wired into navigation on purpose (same convention as
/// WidgetCatalogScreen). Push it from a debug entry point:
/// `Navigator.push(context, MaterialPageRoute(
///   builder: (_) => const FfmpegCapabilitiesScreen()))`.
class FfmpegCapabilitiesScreen extends StatefulWidget {
  const FfmpegCapabilitiesScreen({super.key});

  @override
  State<FfmpegCapabilitiesScreen> createState() =>
      _FfmpegCapabilitiesScreenState();
}

class _FfmpegCapabilitiesScreenState extends State<FfmpegCapabilitiesScreen> {
  FfmpegCapabilitiesResult? _result;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _result = FfmpegCapabilities.cached;
    _load();
  }

  Future<void> _load() async {
    final cached = await FfmpegCapabilities.loadCached();
    if (!mounted) return;
    setState(() => _result = cached ?? _result);
    if (cached == null || cached.isEmpty) await _probe();
  }

  Future<void> _probe() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await FfmpegCapabilities.probe(force: true);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
      _error = result.isEmpty
          ? 'الفحص فشل: مفيش ناتج من FFmpeg على الجهاز ده.'
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(
        title: const Text('قدرات FFmpeg'),
        actions: [
          IconButton(
            tooltip: 'إعادة الفحص',
            onPressed: _busy ? null : _probe,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _busy && (result == null || result.isEmpty)
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text(
                  'أداة فحص داخلية: بتسأل FFmpeg نفسه عن الفلاتر '
                  'والترميزات المتاحة في نسخة الجهاز، عشان الأدوات '
                  'غير المدعومة تتخفي بدل ما تفشل وقت التشغيل.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.error_outline_rounded),
                      title: Text(_error!),
                    ),
                  ),
                if (result != null && !result.isEmpty) ...[
                  _summaryCard(context, result),
                  const SizedBox(height: 16),
                  _sectionTitle(context, 'الفلاتر المطلوبة'),
                  for (final name in kRequiredFfmpegFilters)
                    _capTile(name, result.hasFilter(name)),
                  const SizedBox(height: 16),
                  _sectionTitle(context, 'الترميزات المطلوبة'),
                  for (final name in kRequiredFfmpegEncoders)
                    _capTile(name, result.hasEncoder(name)),
                  const SizedBox(height: 16),
                  Text(
                    'إجمالي ما وجده الفحص: ${result.filters.length} فلتر، '
                    '${result.encoders.length} ترميز.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (_busy) ...[
                  const SizedBox(height: 20),
                  const Center(child: CircularProgressIndicator()),
                ],
              ],
            ),
    );
  }

  Widget _summaryCard(BuildContext context, FfmpegCapabilitiesResult r) {
    final ok = r.allRequiredAvailable;
    final at = r.probedAtMs;
    return Card(
      child: ListTile(
        leading: Icon(
          ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
          color: ok ? Colors.green : Colors.orange,
        ),
        title: Text(
          ok
              ? 'كل القدرات المطلوبة متاحة'
              : 'في قدرات ناقصة: '
                    '${r.missingRequiredFilters.length} فلتر، '
                    '${r.missingRequiredEncoders.length} ترميز',
        ),
        subtitle: at == null ? null : Text('آخر فحص: ${formatDate(at)}'),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _capTile(String name, bool available) => ListTile(
    dense: true,
    leading: Icon(
      available ? Icons.check_circle_rounded : Icons.cancel_rounded,
      color: available ? Colors.green : Colors.redAccent,
      size: 20,
    ),
    title: Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          name,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
        ),
      ),
    ),
    trailing: Text(available ? 'متاح' : 'غير متاح'),
  );
}
