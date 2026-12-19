import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'app_state.dart';
import 'catalog.dart';

/// Full-screen luxurious gradient backdrop with soft glows.
class LuxuryBackground extends StatelessWidget {
  const LuxuryBackground({super.key, required this.child, this.accent});
  final Widget child;
  final List<Color>? accent;

  @override
  Widget build(BuildContext context) {
    final colors =
        accent ?? kAccentThemes[AppState.instance.accentIndex.value].colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.bg2, AppColors.bg],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -120,
            right: -80,
            child: _Glow(color: colors.first, size: 320),
          ),
          Positioned(
            bottom: -140,
            left: -100,
            child: _Glow(color: colors.last, size: 340),
          ),
          child,
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.28), Colors.transparent],
          ),
        ),
      ),
    );
  }
}

/// Glassy card used across the whole app.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.onLongPress,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.card.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.stroke.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: AppColors.light ? 0.08 : 0.35,
            ),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    if (onTap == null && onLongPress == null) return card;
    return PressScale(onTap: onTap, onLongPress: onLongPress, child: card);
  }
}

/// Subtle press-scale micro-animation.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              AppState.instance.tap();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? 0.965 : 1,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Staggered fade + slide entrance for grids and lists.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delay = math.min(index, 12) * 45;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delay),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        final v = ((t * (420 + delay) - delay) / 420).clamp(0.0, 1.0);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - v)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class GradientIcon extends StatelessWidget {
  const GradientIcon({
    super.key,
    required this.icon,
    required this.colors,
    this.size = 52,
    this.iconSize = 27,
  });
  final IconData icon;
  final List<Color> colors;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.45),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: iconSize),
    );
  }
}

/// One tool tile: icon + title + one-line description. Long-press explains.
class ToolTile extends StatelessWidget {
  const ToolTile({
    super.key,
    required this.tool,
    required this.onTap,
    this.selected = false,
    this.showFavorite = false,
  });
  final ToolDef tool;
  final VoidCallback onTap;
  final bool selected;
  final bool showFavorite;

  @override
  Widget build(BuildContext context) {
    final colors = studioGradient(tool.tab);
    return PressScale(
      onTap: onTap,
      onLongPress: () => showToolHelp(context, tool),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? colors.first.withValues(alpha: 0.18)
              : AppColors.card.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? colors.first : AppColors.stroke,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIcon(
                  icon: tool.icon,
                  colors: colors,
                  size: 46,
                  iconSize: 24,
                ),
                const Spacer(),
                if (tool.isNew)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: colors),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'جديد',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'شرح الأداة',
                  onPressed: () => showToolHelp(context, tool),
                  icon: Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.muted,
                    size: 20,
                  ),
                ),
                if (showFavorite)
                  ValueListenableBuilder<Set<String>>(
                    valueListenable: AppState.instance.favorites,
                    builder: (context, favs, _) {
                      final isFav = favs.contains(tool.id);
                      return IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: isFav ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                        onPressed: () =>
                            AppState.instance.toggleFavorite(tool.id),
                        icon: Icon(
                          isFav
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: isFav ? AppColors.gold : AppColors.muted,
                          size: 22,
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tool.title,
              style: Theme.of(context).textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              tool.subtitle,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showToolHelp(BuildContext context, ToolDef tool) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIcon(icon: tool.icon, colors: studioGradient(tool.tab)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    tool.title,
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(tool.help, style: Theme.of(ctx).textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text('إزاي تستخدمها؟', style: Theme.of(ctx).textTheme.titleSmall),
            const SizedBox(height: 8),
            for (var i = 0; i < tool.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: studioGradient(tool.tab),
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tool.steps[i],
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Text(
              'كل الشغل بيتم على جهازك بدون إنترنت 🔒',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// The simple 3-step flow shown at the top of every editor.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.step});
  final int step; // 0,1,2

  @override
  Widget build(BuildContext context) {
    const labels = ['اختر الملف', 'عدّل', 'احفظ وشارك'];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: i <= step
                        ? const LinearGradient(
                            colors: [Color(0xFF7C4DFF), Color(0xFF00D4FF)],
                          )
                        : null,
                    color: i <= step ? null : AppColors.surface,
                    border: Border.all(
                      color: i <= step ? Colors.transparent : AppColors.stroke,
                    ),
                  ),
                  child: Center(
                    child: i < step
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 18,
                          )
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: i <= step ? Colors.white : AppColors.muted,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: i <= step ? AppColors.text : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          if (i < 2)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 22),
                color: i < step ? const Color(0xFF00D4FF) : AppColors.stroke,
              ),
            ),
        ],
      ],
    );
  }
}

/// The one obvious primary action of a screen.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.colors,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final List<Color>? colors;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c =
        colors ?? kAccentThemes[AppState.instance.accentIndex.value].colors;
    final enabled = onPressed != null && !busy;
    return PressScale(
      onTap: enabled ? onPressed : null,
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.45,
        duration: const Duration(milliseconds: 200),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: c),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: c.first.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, color: Colors.white, size: 22),
                        const SizedBox(width: 9),
                      ],
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Tajawal',
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.colors,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
      child: Column(
        children: [
          GradientIcon(
            icon: icon,
            colors: colors ?? studioGradient(StudioTab.home),
            size: 72,
            iconSize: 36,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            PrimaryButton(
              label: actionLabel!,
              icon: Icons.folder_open_rounded,
              colors: colors,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

/// Drawn logo mark: a gradient rounded square with a stylized "A" spark.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 96, this.colors});
  final double size;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final c =
        colors ?? kAccentThemes[AppState.instance.accentIndex.value].colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: c,
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          BoxShadow(
            color: c.first.withValues(alpha: 0.55),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Stylized A
    final path = Path()
      ..moveTo(w * 0.28, h * 0.74)
      ..lineTo(w * 0.5, h * 0.26)
      ..lineTo(w * 0.72, h * 0.74)
      ..moveTo(w * 0.38, h * 0.56)
      ..lineTo(w * 0.62, h * 0.56);
    canvas.drawPath(path, paint);
    // Spark
    final spark = Paint()..color = AppColors.gold;
    final cx = w * 0.76;
    final cy = h * 0.24;
    final r = w * 0.075;
    final star = Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx, cy, cx + r, cy)
      ..quadraticBezierTo(cx, cy, cx, cy + r)
      ..quadraticBezierTo(cx, cy, cx - r, cy)
      ..quadraticBezierTo(cx, cy, cx, cy - r);
    canvas.drawPath(star, spark);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Animated gradient progress bar used while long operations run.
/// [value] 0..1, or null for an indeterminate shimmer sweep.
class LuxuryProgress extends StatefulWidget {
  const LuxuryProgress({super.key, this.value, this.colors});
  final double? value;
  final List<Color>? colors;

  @override
  State<LuxuryProgress> createState() => _LuxuryProgressState();
}

class _LuxuryProgressState extends State<LuxuryProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors =
        widget.colors ??
        kAccentThemes[AppState.instance.accentIndex.value].colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 10,
        color: AppColors.stroke.withValues(alpha: 0.55),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final value = widget.value;
                final double barWidth;
                final double offset;
                if (value != null) {
                  barWidth = width * value.clamp(0.02, 1.0);
                  offset = 0;
                } else {
                  barWidth = width * 0.38;
                  offset = (width + barWidth) * _controller.value - barWidth;
                }
                return Stack(
                  children: [
                    Positioned(
                      left: offset,
                      top: 0,
                      bottom: 0,
                      width: barWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: colors),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Smooth fade + slide transition between tool panels.
class PanelSwitcher extends StatelessWidget {
  const PanelSwitcher({super.key, required this.panelKey, required this.child});
  final String panelKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.045),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(panelKey), child: child),
    );
  }
}

/// Fade-through page transition (Material 3 style) for pushed screens.
Route<T> fadeThroughRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
