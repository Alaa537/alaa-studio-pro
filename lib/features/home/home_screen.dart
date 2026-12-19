import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/widgets.dart';
import '../pdf/pdf_viewer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenTool,
    required this.onOpenTab,
    required this.onOpenLibrary,
    required this.onOpenSettings,
    this.focusSearchNonce = 0,
  });
  final ValueChanged<ToolDef> onOpenTool;
  final ValueChanged<StudioTab> onOpenTab;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenSettings;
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
    return LuxuryBackground(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
          children: [
            _topBar(context),
            const SizedBox(height: 20),
            Text(
              _greeting,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'استوديوك المتكامل\nفي جيبك ✨',
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const SizedBox(height: 8),
            Text(
              'عدّل PDF وفيديو وصور باحتراف — بدون إنترنت، وبدون ما ملفاتك تخرج من جهازك.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tab in [
                  StudioTab.pdf,
                  StudioTab.video,
                  StudioTab.image,
                ])
                  ActionChip(
                    avatar: Icon(studioIcon(tab), size: 17),
                    label: Text('${toolsOf(tab).length} أداة ${tab.label}'),
                    onPressed: () => widget.onOpenTab(tab),
                  ),
                const Chip(
                  avatar: Icon(Icons.wifi_off_rounded, size: 17),
                  label: Text('100% بدون إنترنت'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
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
            if (_query.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              if (results.isEmpty)
                GlassCard(
                  child: Text(
                    'مش لاقي أداة بالاسم ده 🤔 جرّب كلمة أبسط، أو اسأل المساعد الذكي من الفقاعة.',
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
              const SizedBox(height: 24),
              _favoritesSection(context),
              _recentToolsSection(context),
              _newToolsSection(context),
              const SectionTitle(
                title: 'الاستوديوهات',
                subtitle: 'ثلاثة استوديوهات كاملة في تطبيق واحد',
              ),
              const SizedBox(height: 14),
              for (final (i, tab) in [
                StudioTab.pdf,
                StudioTab.video,
                StudioTab.image,
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: FadeSlideIn(
                    index: i,
                    child: _studioCard(context, tab),
                  ),
                ),
              const SizedBox(height: 8),
              _recentOutputsSection(context),
              const SizedBox(height: 20),
              _developerCard(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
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
                '𝑨𝒍𝒂𝒂 𝑫𝒆𝒗',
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
          tooltip: 'الإعدادات',
          onPressed: widget.onOpenSettings,
          icon: const Icon(Icons.settings_rounded),
        ),
      ],
    );
  }

  Widget _favoritesSection(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: AppState.instance.favorites,
      builder: (context, favs, _) {
        final tools = favs.map(toolById).whereType<ToolDef>().toList();
        if (tools.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle(title: '⭐ أدواتي المفضلة'),
            const SizedBox(height: 12),
            SizedBox(
              height: 176,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: tools.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => SizedBox(
                  width: 168,
                  child: ToolTile(
                    tool: tools[i],
                    showFavorite: true,
                    onTap: () => widget.onOpenTool(tools[i]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
          ],
        );
      },
    );
  }

  Widget _recentToolsSection(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: AppState.instance.recentTools,
      builder: (context, recent, _) {
        final tools = recent
            .map(toolById)
            .whereType<ToolDef>()
            .take(6)
            .toList();
        if (tools.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle(title: 'آخر أدوات استخدمتها'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final tool in tools)
                  ActionChip(
                    avatar: Icon(tool.icon, size: 18),
                    label: Text(tool.title),
                    onPressed: () => widget.onOpenTool(tool),
                  ),
              ],
            ),
            const SizedBox(height: 22),
          ],
        );
      },
    );
  }

  Widget _newToolsSection(BuildContext context) {
    final tools = kTools.where((t) => t.isNew).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          title: '✨ جديد في الإصدار 3.0',
          subtitle: '${tools.length} أداة جديدة — اسحب وشوفهم كلهم',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 176,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tools.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => SizedBox(
              width: 168,
              child: ToolTile(
                tool: tools[i],
                showFavorite: true,
                onTap: () => widget.onOpenTool(tools[i]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
      ],
    );
  }

  Widget _studioCard(BuildContext context, StudioTab tab) {
    final colors = studioGradient(tab);
    final tools = toolsOf(tab);
    final description = switch (tab) {
      StudioTab.pdf => 'دمج وتقسيم ذكي وتغطية حساسة ومقارنة ملفات ووضع طباعة',
      StudioTab.video =>
        'بوميرانج وتطبيع صوت وتنقية تسجيل وفلاتر سينمائية وريلز',
      StudioTab.image =>
        'ميم وتأثيرات فنية وإخفاء حساس وشبكة إنستجرام وتحسين تلقائي',
      _ => '',
    };
    return GlassCard(
      onTap: () => widget.onOpenTab(tab),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GradientIcon(
                icon: studioIcon(tab),
                colors: colors,
                size: 58,
                iconSize: 30,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      studioTitle(tab),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${tools.length} أداة احترافية',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppColors.muted,
                size: 19,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(description, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tool in tools.take(5))
                ActionChip(
                  label: Text(tool.title),
                  onPressed: () => widget.onOpenTool(tool),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _recentOutputsSection(BuildContext context) {
    return ValueListenableBuilder<List<OutputRecord>>(
      valueListenable: AppState.instance.outputs,
      builder: (context, outputs, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(
              title: 'آخر شغلك',
              subtitle: outputs.isEmpty
                  ? 'الملفات اللي هتعملها هتظهر هنا'
                  : 'أحدث الملفات اللي أنتجتها',
              trailing: TextButton.icon(
                onPressed: widget.onOpenLibrary,
                icon: const Icon(Icons.folder_special_rounded, size: 18),
                label: const Text('مكتبتي'),
              ),
            ),
            const SizedBox(height: 12),
            if (outputs.isEmpty)
              GlassCard(
                child: Row(
                  children: [
                    const GradientIcon(
                      icon: Icons.auto_awesome_rounded,
                      colors: [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'ابدأ بأي أداة من فوق، وشغلك هيتحفظ هنا تلقائيًا 📂',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final rec in outputs.take(4))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _outputTile(context, rec),
                ),
          ],
        );
      },
    );
  }

  Widget _outputTile(BuildContext context, OutputRecord rec) {
    final tab = switch (rec.kind) {
      'pdf' => StudioTab.pdf,
      'video' || 'audio' => StudioTab.video,
      _ => StudioTab.image,
    };
    final icon = switch (rec.kind) {
      'pdf' => Icons.picture_as_pdf_rounded,
      'video' => Icons.movie_rounded,
      'audio' => Icons.audiotrack_rounded,
      'image' => Icons.image_rounded,
      _ => Icons.text_snippet_rounded,
    };
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => _openOutput(context, rec),
      child: Row(
        children: [
          if (rec.kind == 'image' && File(rec.path).existsSync())
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(rec.path),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              ),
            )
          else
            GradientIcon(
              icon: icon,
              colors: studioGradient(tab),
              size: 48,
              iconSize: 24,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rec.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  '${formatBytes(rec.sizeBytes)} • ${formatDate(rec.createdAtMs)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'مشاركة',
            icon: const Icon(Icons.share_rounded),
            onPressed: () async {
              try {
                await shareFile(rec.path);
              } catch (e) {
                if (context.mounted) showError(context, e, 'المشاركة');
              }
            },
          ),
        ],
      ),
    );
  }

  void _openOutput(BuildContext context, OutputRecord rec) {
    if (rec.kind == 'pdf') {
      Navigator.push(
        context,
        fadeThroughRoute(PdfViewerScreen(path: rec.path, name: rec.name)),
      );
    } else if (rec.kind == 'image') {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Image.file(File(rec.path), fit: BoxFit.contain),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        try {
                          await shareFile(rec.path);
                        } catch (e) {
                          if (context.mounted) {
                            showError(context, e, 'المشاركة');
                          }
                        }
                      },
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('مشاركة'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      shareFile(rec.path).catchError((Object e) {
        if (context.mounted) showError(context, e, 'فتح الملف');
      });
    }
  }

  Widget _developerCard(BuildContext context) {
    return GlassCard(
      onTap: () => widget.onOpenTab(StudioTab.developer),
      child: Row(
        children: [
          const GradientIcon(
            icon: Icons.code_rounded,
            colors: [Color(0xFFF5A623), Color(0xFFF5C86B)],
            size: 54,
            iconSize: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '𝑨𝒍𝒂𝒂 𝑫𝒆𝒗',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  'المطور • تواصل تليجرام @AR_Bou',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.muted,
            size: 19,
          ),
        ],
      ),
    );
  }
}
