import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../core/catalog.dart';
import '../../core/widgets.dart';
import 'bigapp_widgets.dart';

/// «ما الجديد» — shown once after each update, never on a fresh install.
///
/// COORDINATOR WIRING: after onboarding completes / on entering the main
/// shell, call
/// `maybeShowWhatsNew(context, onboardingDone:
/// AppState.instance.onboardingDone.value)` once (post-frame). Pass
/// [currentVersion] from wherever the version is bumped — there is no
/// package_info dependency, so [kBigAppVersion] must be updated with
/// pubspec.yaml on every release, exactly like the developer screen's
/// hard-coded version today.
const String kBigAppVersion = '5.0.0';
const String kWhatsNewPrefsKey = 'bigapp.whats_new_seen_version';

class WhatsNewItem {
  const WhatsNewItem({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;
}

/// v5 highlights (this part's features; coordinator may extend the list
/// with the other teams' v5 features before release).
const List<WhatsNewItem> kWhatsNewV5 = [
  WhatsNewItem(
    icon: Icons.play_circle_rounded,
    title: 'مشغل محترف',
    body: 'إيماءات تقديم وزوم، A-B loop وعلامات، ترجمة SRT/VTT بتنسيق، قائمة تشغيل، وPiP تلقائي عند الخروج.',
  ),
  WhatsNewItem(
    icon: Icons.content_cut_rounded,
    title: 'استوديو تعديل داخل المشغل',
    body: 'قص وتقسيم وسرعة وعكس وألوان ونصوص عربية وموسيقى على تايم لاين، بمسودة محفوظة وتصدير في الخلفية.',
  ),
  WhatsNewItem(
    icon: Icons.document_scanner_rounded,
    title: 'ماسح مستندات وأدوات PDF ذكية',
    body: 'امسح الورق لـPDF، وغطِّ البيانات الحساسة فعليًا، واحذف الصفحات الفاضية، واملأ النماذج.',
  ),
  WhatsNewItem(
    icon: Icons.drafts_rounded,
    title: 'كمّل شغلك',
    body: 'كل مسوداتك — تعليقات PDF وتعديل فيديو ومسح مستندات — في مكان واحد، تكمل من حيث وقفت.',
  ),
  WhatsNewItem(
    icon: Icons.insights_rounded,
    title: 'إحصائياتي',
    body: 'شوف المساحة اللي وفّرتها وعدد ملفاتك وأكتر أداة بتستخدمها، كله على جهازك.',
  ),
  WhatsNewItem(
    icon: Icons.folder_special_rounded,
    title: 'مجموعات ووسوم',
    body: 'نظّم مكتبتك في مجموعات ملونة، علّم المفضلة، وأعد تسمية ملفات كتير دفعة واحدة.',
  ),
  WhatsNewItem(
    icon: Icons.cleaning_services_rounded,
    title: 'تنظيف ذكي',
    body: 'اقتراحات لتوفير مساحة من النواتج القديمة والمؤقتات، ومفيش حذف من غير تأكيدك.',
  ),
  WhatsNewItem(
    icon: Icons.dark_mode_rounded,
    title: 'أسود AMOLED و6 ألوان',
    body: 'وضع أسود حقيقي يوفّر البطارية، ولونين جداد لثيم التطبيق.',
  ),
  WhatsNewItem(
    icon: Icons.touch_app_rounded,
    title: 'اختصارات سريعة',
    body: 'اضغط مطولًا على أيقونة التطبيق عشان توصل للماسح وضغط الفيديو وفتح PDF على طول.',
  ),
];

/// Compares dotted versions («5.0.0», «v5.1», «4.1.0+5»): negative when
/// [a] < [b], 0 when equal, positive when [a] > [b]. Build metadata and
/// a leading v are ignored; missing parts count as 0. Pure, unit-tested.
int compareVersions(String a, String b) {
  List<int> parts(String v) {
    final clean = v.trim().toLowerCase().replaceFirst(RegExp(r'^v'), '');
    final core = clean.split('+').first.split('-').first;
    return [
      for (final part in core.split('.'))
        int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
    ];
  }

  final pa = parts(a);
  final pb = parts(b);
  final length = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < length; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// Pure gate: show when the saved version is older than [current].
/// A null saved version means either a fresh install (onboarding not
/// done → don't show, just mark) or an upgrade from a build that never
/// stored it (onboarding done → show once).
bool shouldShowWhatsNew({
  required String? savedVersion,
  required String currentVersion,
  required bool onboardingDone,
}) {
  if (savedVersion == null || savedVersion.isEmpty) return onboardingDone;
  return compareVersions(savedVersion, currentVersion) < 0;
}

/// Shows the sheet if due and marks [currentVersion] as seen either way
/// (so a fresh install is not greeted with it after onboarding).
/// Returns true when the sheet was shown.
Future<bool> maybeShowWhatsNew(
  BuildContext context, {
  String currentVersion = kBigAppVersion,
  required bool onboardingDone,
  List<WhatsNewItem> items = kWhatsNewV5,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString(kWhatsNewPrefsKey);
  final show = shouldShowWhatsNew(
    savedVersion: saved,
    currentVersion: currentVersion,
    onboardingDone: onboardingDone,
  );
  if (!show) {
    if (saved == null) await prefs.setString(kWhatsNewPrefsKey, currentVersion);
    return false;
  }
  if (!context.mounted) return false;
  await showWhatsNewSheet(context, version: currentVersion, items: items);
  await prefs.setString(kWhatsNewPrefsKey, currentVersion);
  return true;
}

/// The sheet itself (also reusable from Settings → «ما الجديد»).
Future<void> showWhatsNewSheet(
  BuildContext context, {
  String version = kBigAppVersion,
  List<WhatsNewItem> items = kWhatsNewV5,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIcon(
                  icon: Icons.auto_awesome_rounded,
                  colors: studioGradient(StudioTab.home),
                  size: 52,
                  iconSize: 26,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ما الجديد في الإصدار $version',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                      Text(
                        'لمسات تخلي التطبيق أكبر وأسرع في إيدك',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 430),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final (i, item) in items.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: BigAppEntrance(
                          index: i,
                          child: BigAppTile(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GradientIcon(
                                  icon: item.icon,
                                  colors: studioGradient(StudioTab.home),
                                  size: 44,
                                  iconSize: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: Theme.of(
                                          ctx,
                                        ).textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.body,
                                        style: Theme.of(ctx).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'يلا بينا',
              icon: Icons.rocket_launch_rounded,
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    ),
  );
}
