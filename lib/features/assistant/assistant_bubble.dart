import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import 'assistant_brain.dart';

typedef AssistantNavigate = void Function(AssistantReply reply);

/// Draggable floating AI bubble, visible across the main screens.
class AssistantBubble extends StatefulWidget {
  const AssistantBubble({
    super.key,
    required this.currentTab,
    required this.onNavigate,
  });
  final StudioTab currentTab;
  final AssistantNavigate onNavigate;

  @override
  State<AssistantBubble> createState() => _AssistantBubbleState();
}

class _AssistantBubbleState extends State<AssistantBubble>
    with SingleTickerProviderStateMixin {
  Offset _pos = const Offset(18, 520);
  bool _placed = false;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (!_placed) {
      _pos = Offset(size.width - 82, size.height - 210);
      _placed = true;
    }
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return Positioned(
      left: _pos.dx.clamp(8, size.width - 72),
      top: _pos.dy.clamp(70, size.height - 170),
      child: GestureDetector(
        onPanUpdate: (d) => setState(() => _pos += d.delta),
        onTap: () {
          AppState.instance.tap();
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => AssistantSheet(
              currentTab: widget.currentTab,
              onNavigate: widget.onNavigate,
            ),
          );
        },
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final glow = 0.35 + 0.25 * _pulse.value;
            return Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: colors,
                ),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24, width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: colors.first.withValues(alpha: glow),
                    blurRadius: 22,
                    spreadRadius: 2,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: child,
            );
          },
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 26),
              Text(
                'AI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message {
  const _Message(this.text, {required this.fromUser, this.chips = const []});
  final String text;
  final bool fromUser;
  final List<String> chips;
}

/// Chat sheet for the offline assistant. Public so screenshot tests can
/// render it directly.
class AssistantSheet extends StatefulWidget {
  const AssistantSheet({
    super.key,
    required this.currentTab,
    required this.onNavigate,
    this.seedMessages,
  });
  final StudioTab currentTab;
  final AssistantNavigate onNavigate;

  /// Test/screenshot hook: pre-filled conversation.
  final List<({String text, bool fromUser})>? seedMessages;

  @override
  State<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<AssistantSheet> {
  final _brain = const AssistantBrain();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Message> _messages = [];
  bool _typing = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.seedMessages != null) {
      for (final m in widget.seedMessages!) {
        _messages.add(_Message(m.text, fromUser: m.fromUser));
      }
    } else {
      _messages.add(
        _Message(
          'أهلًا! أنا مساعدك الذكي داخل التطبيق ✨ بقدر أفهمك بالعربي وأوصّلك لأي أداة. عاوز تعمل إيه؟',
          fromUser: false,
          chips: AssistantBrain.chipsForTab(widget.currentTab),
        ),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send(String raw) {
    final text = raw.trim();
    if (text.isEmpty || _typing) return;
    _input.clear();
    setState(() {
      _messages.add(_Message(text, fromUser: true));
      _typing = true;
    });
    _scrollToEnd();
    _timer = Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      final reply = _brain.respond(text);
      setState(() {
        _typing = false;
        _messages.add(
          _Message(reply.text, fromUser: false, chips: reply.chips),
        );
      });
      _scrollToEnd();
      if (reply.toolId != null || reply.route != null) {
        _timer = Timer(const Duration(milliseconds: 1100), () {
          if (!mounted) return;
          Navigator.pop(context);
          widget.onNavigate(reply);
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.stroke,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: colors),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'المساعد الذكي',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'يعمل بدون إنترنت • يعرف كل أدوات التطبيق',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                itemCount: _messages.length + (_typing ? 1 : 0),
                itemBuilder: (context, i) {
                  if (_typing && i == _messages.length) {
                    return const _TypingBubble();
                  }
                  final m = _messages[i];
                  return _ChatBubble(message: m, colors: colors, onChip: _send);
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: const InputDecoration(
                          hintText: 'اكتب طلبك… مثال: عاوز أقص فيديو',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: colors),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        tooltip: 'إرسال',
                        icon: const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => _send(_input.text),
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
              color: fromUser ? null : AppColors.card,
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
                color: Colors.white,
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
          color: AppColors.card,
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
