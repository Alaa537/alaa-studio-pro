import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/app_state.dart';
import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/player/pro_player.dart';
import '../../../core/tool_scaffold.dart';
import '../video_service.dart';
import 'video_job_runner.dart';

/// Accent pair shared by all video/audio tools.
List<Color> get videoColors => studioGradient(StudioTab.video);

/// Slider with an Arabic label and a value readout that wraps instead of
/// overflowing at large font scales.
class LabeledSlider extends StatelessWidget {
  const LabeledSlider({
    super.key,
    required this.label,
    required this.valueText,
    required this.slider,
  });

  final String label;
  final String valueText;
  final Widget slider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.titleSmall),
            Text(
              valueText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: videoColors.last,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        slider,
      ],
    );
  }
}

/// A titled group of choice chips (wraps on narrow screens / big fonts).
class ChipsGroup<T> extends StatelessWidget {
  const ChipsGroup({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.iconOf,
  });

  final String title;
  final List<T> options;
  final T selected;
  final String Function(T option) labelOf;
  final ValueChanged<T> onSelected;
  final IconData? Function(T option)? iconOf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              ChoiceChip(
                avatar: iconOf?.call(option) == null
                    ? null
                    : Icon(iconOf!(option), size: 18),
                label: Text(labelOf(option)),
                selected: option == selected,
                onSelected: (_) => onSelected(option),
              ),
          ],
        ),
      ],
    );
  }
}

/// Gold inline warning (e.g. «الفيديو ده بدون صوت»).
class WarningText extends StatelessWidget {
  const WarningText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: AppColors.gold, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Compact ProPlayer preview + one info line for the picked file.
/// Renders nothing until a file is picked.
class MediaPreview extends StatelessWidget {
  const MediaPreview({super.key, required this.file, this.isAudio = false});

  final PickedFile? file;
  final bool isAudio;

  @override
  Widget build(BuildContext context) {
    final f = file;
    if (f == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return MediaProbe(
      path: f.path,
      builder: (context, info) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProPlayer(
            f.path,
            key: ValueKey(f.path),
            compact: true,
            isAudio: isAudio,
          ),
          const SizedBox(height: 10),
          Text(
            info == null
                ? 'الحجم: ${formatBytes(f.sizeBytes)}'
                : '${isAudio ? '' : '${info.resolutionLabel} • '}'
                      '${formatDuration(info.duration)} • '
                      '${formatBytes(f.sizeBytes)}'
                      '${isAudio
                          ? ''
                          : info.hasAudio
                          ? ' • فيه صوت'
                          : ' • بدون صوت'}',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// Applies preset values to a tool's persisted settings exactly once,
/// winning over the saved copy [ToolScaffold] loads asynchronously
/// (which would otherwise override the preset). Used by the WhatsApp /
/// Reels presets. Call [dispose] from the owning State.
class PresetApplier {
  ToolSettingsController? _settings;
  Map<String, Object?> _values = const {};
  bool _applying = false;
  bool _done = false;
  Timer? _timer;

  void apply(ToolSettingsController settings, Map<String, Object?> values) {
    if (_done || _settings != null) return;
    _settings = settings;
    _values = values;
    settings.addListener(_onSettingsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _setValues());
    // Stop watching after the saved-settings load has certainly landed;
    // later changes are the user's own.
    _timer = Timer(const Duration(seconds: 2), dispose);
  }

  void _onSettingsChanged() {
    if (_applying || _done) return;
    // The async load just overwrote the preset: re-apply once.
    if (_values.entries.any((e) => _settings!.values[e.key] != e.value)) {
      _setValues();
    }
    dispose();
  }

  void _setValues() {
    final settings = _settings;
    if (settings == null || _done) return;
    _applying = true;
    for (final entry in _values.entries) {
      settings.set(entry.key, entry.value);
    }
    _applying = false;
  }

  void dispose() {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    _settings?.removeListener(_onSettingsChanged);
    _settings = null;
  }
}

/// Probes [file] for a run callback, turning probe failure into an
/// Arabic snack. Returns null when probing failed (caller aborts).
Future<MediaInfo?> probeForRun(BuildContext context, PickedFile file) async {
  try {
    return await MediaProbeCache.probe(file.path);
  } catch (e) {
    if (context.mounted) showError(context, e, 'قراءة بيانات الملف');
    return null;
  }
}

/// Validates that [info] has an audio track; shows an Arabic snack and
/// returns false when it does not.
bool requireAudio(BuildContext context, MediaInfo info, String message) {
  if (info.hasAudio) return true;
  showSnack(context, message, error: true);
  return false;
}
