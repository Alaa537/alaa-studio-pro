import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import 'assistant_brain.dart';

part 'assistant_bubbles.dart';

typedef AssistantNavigate = void Function(AssistantReply reply);

/// Opens the glass assistant chat sheet. The floating bubble is gone in
/// v4; entry points are [AssistantButton]s next to search fields.
Future<void> showAssistantSheet(
  BuildContext context, {
  required AssistantNavigate onNavigate,
  StudioTab currentTab = StudioTab.home,
}) {
  AppState.instance.tap();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        AssistantSheet(currentTab: currentTab, onNavigate: onNavigate),
  );
}

/// Gradient assistant button meant to sit beside a search field.
class AssistantButton extends StatelessWidget {
  const AssistantButton({
    super.key,
    required this.onNavigate,
    this.currentTab = StudioTab.home,
    this.size = 54,
  });
  final AssistantNavigate onNavigate;
  final StudioTab currentTab;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = kAccentThemes[AppState.instance.accentIndex.value].colors;
    return Tooltip(
      message: 'المساعد الذكي',
      child: _PressableAssistant(
        size: size,
        colors: colors,
        onTap: () => showAssistantSheet(
          context,
          onNavigate: onNavigate,
          currentTab: currentTab,
        ),
      ),
    );
  }
}

/// Variant for screens that only know how to open tools (e.g. ToolsScreen):
/// tool replies open the tool, route replies are ignored.
class ToolAssistantButton extends StatelessWidget {
  const ToolAssistantButton({
    super.key,
    required this.onOpenTool,
    this.currentTab = StudioTab.home,
    this.size = 54,
  });
  final ValueChanged<ToolDef> onOpenTool;
  final StudioTab currentTab;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AssistantButton(
      size: size,
      currentTab: currentTab,
      onNavigate: (reply) {
        final tool = reply.toolId == null ? null : toolById(reply.toolId!);
        if (tool != null) onOpenTool(tool);
      },
    );
  }
}

class _Message {
  const _Message(this.text, {required this.fromUser, this.chips = const []});
  final String text;
  final bool fromUser;
  final List<String> chips;
}

/// Glass chat sheet for the offline assistant. Replies from
/// [AssistantBrain] that carry a toolId/route navigate via [onNavigate]
/// after the reply has been shown briefly.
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
          'أهلًا! أنا مساعدك الذكي داخل التطبيق ✨ بقدر أفهمك بالعربي '
          'وأوصّلك لأي أداة. عاوز تعمل إيه؟',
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
    _timer = Timer(const Duration(milliseconds: 600), () {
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
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            height: MediaQuery.sizeOf(context).height * 0.78,
            decoration: BoxDecoration(
              color: AppColors.bg2.withValues(alpha: 0.78),
              border: Border(
                top: BorderSide(color: AppColors.stroke.withValues(alpha: 0.9)),
              ),
            ),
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
                          boxShadow: [
                            BoxShadow(
                              color: colors.first.withValues(alpha: 0.5),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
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
                      return _ChatBubble(
                        message: m,
                        colors: colors,
                        onChip: _send,
                      );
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
        ),
      ),
    );
  }
}
