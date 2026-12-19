import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/widgets.dart';

/// Shared building blocks for the v5 «big app» screens (drafts, stats,
/// collections, cleanup, what's-new): section titles, ripple tiles with
/// haptics, a confirm dialog and Arabic relative-date formatting. Every
/// interactive element here ripples (Material InkWell over the glass) and
/// taps through [AppState.tap] so the haptics setting is honored.

class BigAppSectionTitle extends StatelessWidget {
  const BigAppSectionTitle({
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
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Glass tile with a real Material ripple + press haptic. [GlassCard]
/// alone only scales on press; this layers an InkWell above it.
class BigAppTile extends StatelessWidget {
  const BigAppTile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    this.accent,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsets padding;
  final List<Color>? accent;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.card);
    return Stack(
      children: [
        GlassCard(padding: padding, blur: false, accent: accent, child: child),
        if (onTap != null || onLongPress != null)
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                onTap: onTap == null
                    ? null
                    : () {
                        AppState.instance.tap();
                        onTap!();
                      },
                onLongPress: onLongPress == null
                    ? null
                    : () {
                        AppState.instance.tap();
                        onLongPress!();
                      },
              ),
            ),
          ),
      ],
    );
  }
}

/// Standard destructive-action confirmation. Returns true only on an
/// explicit tap of the confirm button — barrier/back dismiss = false.
/// Cleanup and draft deletion must go through this (never auto-delete).
Future<bool> showBigAppConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'حذف',
  bool destructive = true,
}) async {
  AppState.instance.tap();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: Colors.redAccent)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Arabic relative date: «منذ ٥ دقائق» style with western digits (matching
/// the rest of the app), falling back to [formatDate] after a week.
/// Null/unknown timestamps read «تاريخ غير معروف» — annotation drafts
/// saved before v5 carry no date, and we never invent one.
String formatRelativeDate(int? ms, {DateTime? now}) {
  if (ms == null || ms <= 0) return 'تاريخ غير معروف';
  final diff = (now ?? DateTime.now()).difference(
    DateTime.fromMillisecondsSinceEpoch(ms),
  );
  if (diff.isNegative || diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  if (diff.inDays == 1) return 'أمس';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} أيام';
  return formatDate(ms);
}

/// Entrance wrapper honoring reduce-motion (delegates to [FadeSlideIn],
/// which already collapses when motion is reduced).
class BigAppEntrance extends StatelessWidget {
  const BigAppEntrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FadeSlideIn(index: index, child: child);
}
