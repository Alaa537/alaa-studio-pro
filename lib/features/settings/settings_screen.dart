import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/theme.dart';
import '../../core/app_state.dart';
import '../../core/catalog.dart';
import '../../core/file_service.dart';
import '../../core/native_bridge.dart';
import '../../core/widgets.dart';
import '../onboarding/onboarding_screen.dart';

part 'settings_appearance_cards.dart';
part 'settings_system_cards.dart';

/// Settings (v4). [embedded] drops Scaffold/AppBar so the shell's
/// «المزيد» tab can stack it under the developer card.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _notificationsGranted;
  int? _tempBytes;
  bool _cleaning = false;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    try {
      final Object res = await NativeBridge.notificationPermissionStatus();
      if (mounted) {
        setState(
          () => _notificationsGranted =
              res == true || res == 'granted' || res == 'authorized',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _notificationsGranted = false);
    }
    final bytes = await _tempSize();
    if (mounted) setState(() => _tempBytes = bytes);
  }

  Future<int> _tempSize() async {
    try {
      final tmp = await getTemporaryDirectory();
      var total = 0;
      await for (final e in tmp.list(recursive: true)) {
        if (e is File) total += await e.length();
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _requestNotifications() async {
    var granted = false;
    try {
      final Object res = await NativeBridge.requestNotificationPermission();
      granted = res == true || res == 'granted' || res == 'authorized';
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    setState(() => _notificationsGranted = granted);
    showSnack(
      context,
      granted
          ? 'الإشعارات مفعّلة 🔔 هننبهك لما شغلك يخلص'
          : 'الإذن مش مفعّل. تقدر تفعّله من إعدادات التطبيق في النظام.',
      error: !granted,
    );
  }

  Future<void> _cleanTemp() async {
    final size = _tempBytes ?? 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تنظيف الملفات المؤقتة؟'),
        content: Text(
          'هيتم حذف ${formatBytes(size)} من الكاش المؤقت. '
          'ملفاتك في مكتبتي مش هتتأثر.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تنظيف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cleaning = true);
    try {
      await OutputDirs.clearCache();
      final bytes = await _tempSize();
      if (mounted) {
        setState(() => _tempBytes = bytes);
        showSnack(context, 'تم تنظيف الملفات المؤقتة 🧹');
      }
    } catch (e) {
      if (mounted) showError(context, e, 'التنظيف');
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _appearanceCard(context),
        const SizedBox(height: 16),
        _accentCard(context),
        const SizedBox(height: 16),
        _togglesCard(context),
        const SizedBox(height: 16),
        _backgroundCard(context),
        const SizedBox(height: 16),
        _maintenanceCard(context),
        const SizedBox(height: 16),
        _aboutCard(context),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: LuxuryBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
            children: [content],
          ),
        ),
      ),
    );
  }
}
