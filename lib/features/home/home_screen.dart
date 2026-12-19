import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/widgets.dart';
import '../assistant/assistant_bubble.dart';
import '../bigapp/draft_resume.dart';
import '../bigapp/drafts_screen.dart';
import '../bigapp/stats_widgets.dart';
import 'widgets/home_sections.dart';
import 'widgets/smart_start.dart';
import 'widgets/studios_pager.dart';

/// Home (v4 stage 4): greeting + gradient headline, Smart Start, search
/// with assistant button, one-tap templates, continue-where-you-left,
/// studios pager, recent work and tip of the day.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenTool,
    required this.onOpenStudio,
    required this.onOpenLibrary,
    required this.onOpenMore,
    required this.onAssistantNavigate,
    this.focusSearchNonce = 0,
  });

  /// Opens a tool, optionally with a file pre-loaded (Smart Start).
  final OpenTool onOpenTool;
  final ValueChanged<StudioTab> onOpenStudio;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenMore;
  final AssistantNavigate onAssistantNavigate;
  final int focusSearchNonce;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (widget.focusSearchNonce != old.focusSearchNonce) {
      _searchFocus.requestFocus();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير ☀️';
    if (h < 18) return 'نهارك سعيد 🌤️';
    return 'مساء الخير 🌙';
  }

  @override
  Widget build(BuildContext context) {
    final results = searchTools(_query);
    final accent = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return LuxuryBackground(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
          children: [
            _header(context),
            const SizedBox(height: 22),
            Text(
              _greeting,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text('ابدأ بملف…', style: Theme.of(context).textTheme.displaySmall),
            ShaderMask(
              shaderCallback: (bounds) =>
                  LinearGradient(colors: accent).createShader(bounds),
              child: Text(
                'وإحنا نكمّل ✨',
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(color: Colors.white),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'عدّل PDF وفيديو وصور باحتراف — بدون إنترنت، '
              'وبدون ما ملفاتك تخرج من جهازك.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            SmartStartCard(onOpenTool: widget.onOpenTool),
            const SizedBox(height: 14),
            // v5: document scanner, prominent on Home.
            GlassCard(
              onTap: () {
                final tool = toolById('scan_document');
                if (tool != null) widget.onOpenTool(tool);
              },
              child: Row(
                children: [
                  const GradientIcon(
                    icon: Icons.document_scanner_rounded,
                    colors: [Color(0xFFFF5E3A), Color(0xFFFF9F43)],
                    size: 52,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ماسح المستندات',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'صوّر الورق وحوّله PDF نضيف في ثواني',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: GlassCard(
                    onTap: () => Navigator.push(
                      context,
                      fadeThroughRoute(
                        const DraftsScreen(onResume: resumeDraft),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.drafts_rounded),
                        SizedBox(width: 10),
                        Expanded(child: Text('كمّل شغلك')),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassCard(
                    onTap: () => Navigator.push(
                      context,
                      fadeThroughRoute(const StatsScreen()),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.insights_rounded),
                        SizedBox(width: 10),
                        Expanded(child: Text('إحصائياتك')),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    focusNode: _searchFocus,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن أداة… مثال: قص فيديو، دمج PDF',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'مسح البحث',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                AssistantButton(onNavigate: widget.onAssistantNavigate),
              ],
            ),
            if (_query.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              if (results.isEmpty)
                GlassCard(
                  child: Text(
                    'مش لاقي أداة بالاسم ده 🤔 جرّب كلمة أبسط، '
                    'أو اسأل المساعد الذكي من زر AI جنب البحث.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: results.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 176,
                  ),
                  itemBuilder: (context, i) => ToolTile(
                    tool: results[i],
                    showFavorite: true,
                    onTap: () => widget.onOpenTool(results[i]),
                  ),
                ),
            ] else ...[
              const SizedBox(height: 26),
              TemplatesRow(onOpenTool: widget.onOpenTool),
              const SizedBox(height: 24),
              ContinueCard(onOpenTool: widget.onOpenTool),
              StudiosPager(
                onOpenStudio: widget.onOpenStudio,
                onOpenTool: widget.onOpenTool,
              ),
              const SizedBox(height: 26),
              RecentWork(onOpenLibrary: widget.onOpenLibrary),
              const SizedBox(height: 22),
              const TipOfDay(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Row(
      children: [
        const LogoMark(size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Alaa Studio Pro',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'استوديوك في جيبك',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'مكتبتي',
          onPressed: widget.onOpenLibrary,
          icon: const Icon(Icons.folder_special_rounded),
        ),
        IconButton(
          tooltip: 'الإعدادات والمزيد',
          onPressed: widget.onOpenMore,
          icon: const Icon(Icons.settings_rounded),
        ),
      ],
    );
  }
}
