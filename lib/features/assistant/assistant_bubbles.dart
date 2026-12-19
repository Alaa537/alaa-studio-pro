part of 'assistant_bubble.dart';

class _PressableAssistant extends StatefulWidget {
  const _PressableAssistant({
    required this.size,
    required this.colors,
    required this.onTap,
  });
  final double size;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_PressableAssistant> createState() => _PressableAssistantState();
}

class _PressableAssistantState extends State<_PressableAssistant> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: widget.colors,
            ),
            borderRadius: BorderRadius.circular(widget.size * 0.34),
            boxShadow: [
              BoxShadow(
                color: widget.colors.first.withValues(alpha: 0.5),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 23),
              Text(
                'AI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    required this.colors,
    required this.onChip,
  });
  final _Message message;
  final List<Color> colors;
  final ValueChanged<String> onChip;

  @override
  Widget build(BuildContext context) {
    final fromUser = message.fromUser;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: fromUser
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.82,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              gradient: fromUser ? LinearGradient(colors: colors) : null,
              color: fromUser ? null : AppColors.card.withValues(alpha: 0.85),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(fromUser ? 4 : 18),
                bottomRight: Radius.circular(fromUser ? 18 : 4),
              ),
              border: fromUser ? null : Border.all(color: AppColors.stroke),
            ),
            child: Text(
              message.text,
              style: TextStyle(
                color: fromUser ? Colors.white : AppColors.text,
                fontSize: 15,
                height: 1.45,
                fontWeight: fromUser ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (message.chips.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final chip in message.chips)
                  ActionChip(label: Text(chip), onPressed: () => onChip(chip)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: AppColors.card.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.stroke),
        ),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  Opacity(
                    opacity:
                        0.3 +
                        0.7 *
                            ((1 - ((_c.value * 3 - i).abs() % 3) / 3).clamp(
                              0,
                              1,
                            )),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: AppColors.muted,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  if (i < 2) const SizedBox(width: 5),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
