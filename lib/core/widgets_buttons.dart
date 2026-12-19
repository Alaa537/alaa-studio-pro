part of 'widgets.dart';

/// The one obvious primary action of a screen: gradient, glow shadow,
/// loading state and a clearly disabled state.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.colors,
    this.busy = false,
    this.busyLabel,
    this.expand = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final List<Color>? colors;

  /// Shows a spinner and blocks taps.
  final bool busy;

  /// Label shown while [busy] (defaults to [label]).
  final String? busyLabel;

  /// Fill the available width; set false inside rows.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null && !busy;
    return _withAccent(colors, (c) {
      final gradientColors = enabled
          ? c
          : [
              Color.lerp(c.first, palette.muted, 0.65) ?? c.first,
              Color.lerp(c.last, palette.muted, 0.65) ?? c.last,
            ];
      final button = AnimatedOpacity(
        opacity: enabled || busy ? 1 : 0.55,
        duration: context.motion.fast,
        child: Container(
          height: 56,
          padding: expand
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 26),
          decoration: BoxDecoration(
            gradient: AppGradients.directional(gradientColors),
            borderRadius: AppRadius.controlAll,
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            boxShadow: enabled ? AppShadows.glow(c.first, alpha: 0.45) : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.controlAll,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [
                        Colors.white.withValues(alpha: 0.2),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (busy)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: Colors.white,
                          ),
                        )
                      else if (icon != null)
                        Icon(icon, color: Colors.white, size: 22),
                      if (busy || icon != null) const SizedBox(width: 9),
                      Text(
                        busy ? (busyLabel ?? label) : label,
                        maxLines: 1,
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
            ],
          ),
        ),
      );
      return Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: PressScale(
          onTap: enabled ? onPressed : null,
          child: expand
              ? SizedBox(width: double.infinity, child: button)
              : button,
        ),
      );
    });
  }
}

/// Quiet companion to [PrimaryButton]: glass fill, hairline border,
/// accent-tinted content.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.colors,
    this.busy = false,
    this.expand = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final List<Color>? colors;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null && !busy;
    return _withAccent(colors, (c) {
      final contentColor = enabled ? palette.text : palette.muted;
      final button = AnimatedOpacity(
        opacity: enabled || busy ? 1 : 0.55,
        duration: context.motion.fast,
        child: Container(
          height: 52,
          padding: expand
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                palette.card.withValues(alpha: 0.85),
                palette.surface.withValues(alpha: 0.75),
              ],
            ),
            borderRadius: AppRadius.controlAll,
            border: Border.all(
              color: enabled ? c.first.withValues(alpha: 0.55) : palette.stroke,
            ),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy)
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: c.last,
                        ),
                      )
                    else if (icon != null)
                      Icon(icon, color: c.last, size: 21),
                    if (busy || icon != null) const SizedBox(width: 8),
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: contentColor,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Tajawal',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: PressScale(
          onTap: enabled ? onPressed : null,
          child: expand
              ? SizedBox(width: double.infinity, child: button)
              : button,
        ),
      );
    });
  }
}

/// Small pill button with an icon and an optional label; gradient-filled
/// when [selected]. Good for filters, chips and quick actions.
class IconPillButton extends StatelessWidget {
  const IconPillButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.label,
    this.selected = false,
    this.colors,
    this.tooltip,
  });
  final IconData icon;
  final VoidCallback? onPressed;
  final String? label;
  final bool selected;
  final List<Color>? colors;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null;
    return _withAccent(colors, (c) {
      final contentColor = selected ? Colors.white : palette.text;
      Widget pill = AnimatedContainer(
        duration: context.motion.fast,
        curve: context.motion.standard,
        padding: EdgeInsets.symmetric(
          horizontal: label == null ? 11 : 15,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          gradient: selected ? AppGradients.directional(c) : null,
          color: selected ? null : palette.surface.withValues(alpha: 0.8),
          borderRadius: AppRadius.pillAll,
          border: Border.all(
            color: selected ? Colors.transparent : palette.stroke,
          ),
          boxShadow: selected ? AppShadows.glow(c.first, alpha: 0.35) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: selected ? Colors.white : c.last),
            if (label != null) ...[
              const SizedBox(width: 7),
              Text(
                label!,
                style: TextStyle(
                  color: contentColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Tajawal',
                ),
              ),
            ],
          ],
        ),
      );
      pill = Semantics(
        button: true,
        enabled: enabled,
        selected: selected,
        label: label ?? tooltip,
        child: PressScale(onTap: onPressed, child: pill),
      );
      if (tooltip != null) {
        pill = Tooltip(message: tooltip!, child: pill);
      }
      return pill;
    });
  }
}
