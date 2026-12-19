import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Tablet / large-screen layout helpers (v5) + edge-to-edge padding.
///
/// COORDINATOR WIRING:
/// - Library: `TwoPaneLayout(primary: fileList, secondary: detailOrStats)`
///   inside the existing tab body; on phones only [primary] shows (or the
///   secondary stacks below it with [TwoPaneLayout.stackOnNarrow]).
/// - Tools: replace the fixed grid delegate with
///   `SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:
///   adaptiveGridColumns(width), ...)` using a LayoutBuilder width, or use
///   [AdaptiveCardGrid] directly for simple lists of cards.
/// - Edge-to-edge: wrap shell content in [EdgeToEdgePadding] (or keep the
///   existing SafeArea) so nothing hides under the transparent bars; the
///   bottom nav must add `MediaQuery.viewPaddingOf(context).bottom`.

/// Width at which two panes sit side by side (small tablet / landscape).
const double kTwoPaneBreakpoint = 840;

/// Width at which grids gain a third column (large phone landscape).
const double kWideBreakpoint = 600;

/// Grid columns for a content [width]: 2 on phones, then 3/4/5 as the
/// screen grows. Pure function — unit-tested.
int adaptiveGridColumns(double width) {
  if (width >= 1200) return 5;
  if (width >= 900) return 4;
  if (width >= kWideBreakpoint) return 3;
  return 2;
}

bool isTwoPaneWidth(double width) => width >= kTwoPaneBreakpoint;

/// Two-pane layout: [primary] (list) + [secondary] (detail) side by side
/// on tablets, single pane (or stacked) on phones. RTL-aware: the primary
/// pane starts at the right in Arabic, matching reading order.
class TwoPaneLayout extends StatelessWidget {
  const TwoPaneLayout({
    super.key,
    required this.primary,
    required this.secondary,
    this.breakpoint = kTwoPaneBreakpoint,
    this.primaryWidth = 380,
    this.stackOnNarrow = false,
    this.gap = AppSpacing.md,
  });

  final Widget primary;
  final Widget secondary;
  final double breakpoint;

  /// Fixed width of the list pane on wide screens; detail takes the rest.
  final double primaryWidth;

  /// On narrow screens: stack secondary below primary instead of hiding it.
  final bool stackOnNarrow;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          if (!stackOnNarrow) return primary;
          return Column(
            children: [
              Expanded(child: primary),
              SizedBox(height: gap),
              Expanded(child: secondary),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: primaryWidth, child: primary),
            SizedBox(width: gap),
            VerticalDivider(width: 1, color: context.palette.stroke),
            SizedBox(width: gap),
            Expanded(child: secondary),
          ],
        );
      },
    );
  }
}

/// Card grid whose column count follows [adaptiveGridColumns]. For the
/// tools grid / library grid; pass [childAspectRatio] to match tile shape.
class AdaptiveCardGrid extends StatelessWidget {
  const AdaptiveCardGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.childAspectRatio = 1.05,
    this.spacing = AppSpacing.gap,
    this.padding = EdgeInsets.zero,
    this.shrinkWrap = false,
    this.physics,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double childAspectRatio;
  final double spacing;
  final EdgeInsets padding;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return GridView.builder(
          padding: padding,
          shrinkWrap: shrinkWrap,
          physics: physics,
          itemCount: itemCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: adaptiveGridColumns(constraints.maxWidth),
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
            childAspectRatio: childAspectRatio,
          ),
          itemBuilder: itemBuilder,
        );
      },
    );
  }
}

/// Centers content at a readable max width on tablets while staying
/// full-bleed on phones. Wrap list bodies of library/settings/bigapp.
class MaxWidthContent extends StatelessWidget {
  const MaxWidthContent({super.key, required this.child, this.maxWidth = 1100});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Padding that keeps content clear of the transparent status/navigation
/// bars under edge-to-edge, without double-padding where a Scaffold
/// AppBar already consumed the top inset.
class EdgeToEdgePadding extends StatelessWidget {
  const EdgeToEdgePadding({
    super.key,
    required this.child,
    this.top = true,
    this.bottom = true,
  });

  final Widget child;
  final bool top;
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    final view = MediaQuery.viewPaddingOf(context);
    return Padding(
      padding: EdgeInsets.only(
        top: top ? view.top : 0,
        bottom: bottom ? view.bottom : 0,
      ),
      child: child,
    );
  }
}
