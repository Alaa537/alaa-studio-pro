import 'package:material_ui/material_ui.dart';

import 'player_models.dart';

/// Player settings screen (gestures on/off, double-tap amount, auto
/// PiP, resume, subtitle style) with a reset-to-defaults action.
///
/// The owning player passes its current [settings] and receives every
/// change through [onChanged] (it applies + persists them), so changes
/// take effect immediately behind this screen.
class PlayerSettingsScreen extends StatefulWidget {
  const PlayerSettingsScreen({
    super.key,
    required this.settings,
    required this.onChanged,
  });

  final PlayerSettings settings;
  final ValueChanged<PlayerSettings> onChanged;

  @override
  State<PlayerSettingsScreen> createState() => _PlayerSettingsScreenState();
}

class _PlayerSettingsScreenState extends State<PlayerSettingsScreen> {
  late PlayerSettings _s = widget.settings;

  void _update(PlayerSettings next) {
    setState(() => _s = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات المشغل')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _title(context, 'الإيماءات'),
          SwitchListTile(
            title: const Text('سحب أفقي للتقديم والتأخير'),
            subtitle: const Text('اسحب يمين أو شمال على الفيديو للتنقل'),
            value: _s.horizontalSeekGesture,
            onChanged: (v) => _update(_s.copyWith(horizontalSeekGesture: v)),
          ),
          SwitchListTile(
            title: const Text('قرص للتكبير والتحريك'),
            subtitle: const Text('قرّب صباعين للتكبير، ودبل تاب للرجوع'),
            value: _s.pinchZoomGesture,
            onChanged: (v) => _update(_s.copyWith(pinchZoomGesture: v)),
          ),
          SwitchListTile(
            title: const Text('دبل تاب للتقديم والتأخير'),
            subtitle: const Text('دبل تاب على الطرفين للتنقل السريع'),
            value: _s.doubleTapSeekGesture,
            onChanged: (v) => _update(_s.copyWith(doubleTapSeekGesture: v)),
          ),
          if (_s.doubleTapSeekGesture)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final sec in kDoubleTapSeekOptions)
                    ChoiceChip(
                      label: Text('$sec ثواني'),
                      selected: _s.doubleTapSeconds == sec,
                      onSelected: (_) =>
                          _update(_s.copyWith(doubleTapSeconds: sec)),
                    ),
                ],
              ),
            ),
          SwitchListTile(
            title: const Text('ضغط مطوّل لسرعة 2x'),
            subtitle: const Text('طول ما انت دايس، التشغيل يبقى أسرع'),
            value: _s.longPressBoostGesture,
            onChanged: (v) => _update(_s.copyWith(longPressBoostGesture: v)),
          ),
          SwitchListTile(
            title: const Text('سحب عمودي للصوت والسطوع'),
            subtitle: const Text('النص اليمين للصوت، والشمال للسطوع'),
            value: _s.verticalLevelGesture,
            onChanged: (v) => _update(_s.copyWith(verticalLevelGesture: v)),
          ),
          const Divider(height: 32),
          _title(context, 'التشغيل'),
          SwitchListTile(
            title: const Text('نافذة مصغرة تلقائيًا'),
            subtitle: const Text(
              'لما تخرج من التطبيق والفيديو شغال، يكمّل في نافذة صغيرة',
            ),
            value: _s.autoPip,
            onChanged: (v) => _update(_s.copyWith(autoPip: v)),
          ),
          SwitchListTile(
            title: const Text('تذكّر موضع التشغيل'),
            subtitle: const Text('كمّل كل ملف من حيث وقفت آخر مرة'),
            value: _s.resumePosition,
            onChanged: (v) => _update(_s.copyWith(resumePosition: v)),
          ),
          const Divider(height: 32),
          _title(context, 'الترجمة'),
          ListTile(
            title: const Text('حجم خط الترجمة'),
            subtitle: Slider(
              value: _s.captionFontSize,
              min: 12,
              max: 32,
              divisions: 10,
              label: '${_s.captionFontSize.round()}',
              onChanged: (v) => _update(_s.copyWith(captionFontSize: v)),
            ),
            trailing: Text('${_s.captionFontSize.round()}'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < kCaptionColorLabels.length; i++)
                  ChoiceChip(
                    label: Text(kCaptionColorLabels[i]),
                    selected: _s.captionColorIndex == i,
                    onSelected: (_) =>
                        _update(_s.copyWith(captionColorIndex: i)),
                  ),
              ],
            ),
          ),
          ListTile(
            title: const Text('خلفية الترجمة'),
            subtitle: Slider(
              value: _s.captionBackgroundOpacity,
              min: 0,
              max: 1,
              divisions: 10,
              label: '${(_s.captionBackgroundOpacity * 100).round()}٪',
              onChanged: (v) =>
                  _update(_s.copyWith(captionBackgroundOpacity: v)),
            ),
            trailing: Text('${(_s.captionBackgroundOpacity * 100).round()}٪'),
          ),
          SwitchListTile(
            title: const Text('الترجمة أعلى الشاشة'),
            value: _s.captionAtTop,
            onChanged: (v) => _update(_s.copyWith(captionAtTop: v)),
          ),
          const Divider(height: 32),
          OutlinedButton.icon(
            onPressed: () => _update(PlayerSettings.defaults),
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('إعادة الإعدادات الافتراضية'),
          ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
