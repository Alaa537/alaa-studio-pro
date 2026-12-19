import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/catalog.dart';
import '../../../core/widgets.dart';
import 'smart_start.dart';

/// The three studios as a depth-scaled PageView.
class StudiosPager extends StatefulWidget {
  const StudiosPager({
    super.key,
    required this.onOpenStudio,
    required this.onOpenTool,
  });
  final ValueChanged<StudioTab> onOpenStudio;
  final OpenTool onOpenTool;

  @override
  State<StudiosPager> createState() => _StudiosPagerState();
}

class _StudiosPagerState extends State<StudiosPager> {
  final _controller = PageController(viewportFraction: 0.88);
  double _page = 0;

  static const _tabs = [StudioTab.pdf, StudioTab.video, StudioTab.image];
  static const _descriptions = {
    StudioTab.pdf: 'دمج وتقسيم وضغط وتوقيع وتغطية حساسة ومقارنة ملفات',
    StudioTab.video: 'قص ودمج صوت وبوميرانج وفلاتر سينمائية ومقاسات ريلز',
    StudioTab.image: 'فلاتر وكولاج وميم وتأثيرات فنية وتحسين تلقائي',
  };

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      if (_controller.hasClients && _controller.page != null) {
        setState(() => _page = _controller.page!);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          title: 'الاستوديوهات',
          subtitle: 'ثلاثة استوديوهات كاملة في تطبيق واحد — اسحب بينهم',
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 196,
          child: PageView.builder(
            controller: _controller,
            itemCount: _tabs.length,
            itemBuilder: (context, i) {
              final tab = _tabs[i];
              final delta = (_page - i).abs().clamp(0.0, 1.0);
              final scale = 1 - delta * 0.07;
              return Transform.translate(
                offset: Offset(0, delta * 12),
                child: Transform.scale(
                  scale: scale,
                  child: Opacity(
                    opacity: 1 - delta * 0.35,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: _card(context, tab),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 3.5),
                width: _page.round() == i ? 26 : 8,
                height: 8,
                decoration: BoxDecoration(
                  gradient: _page.round() == i
                      ? LinearGradient(colors: studioGradient(_tabs[i]))
                      : null,
                  color: _page.round() == i ? null : AppColors.stroke,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _card(BuildContext context, StudioTab tab) {
    final colors = studioGradient(tab);
    final tools = toolsOf(tab);
    return PressScale(
      onTap: () => widget.onOpenStudio(tab),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              colors.first.withValues(alpha: AppColors.light ? 0.9 : 0.75),
              colors.last.withValues(alpha: AppColors.light ? 0.75 : 0.5),
            ],
          ),
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.4),
              blurRadius: 20,
              offset: const Offset(0, 9),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(studioIcon(tab), color: Colors.white, size: 29),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        studioTitle(tab),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${tools.length} أداة احترافية',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _descriptions[tab] ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const Spacer(),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final tool in tools.take(3))
                  ActionChip(
                    label: Text(tool.title),
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                    labelStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    onPressed: () => widget.onOpenTool(tool),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

