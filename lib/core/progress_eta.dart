part of 'progress_widgets.dart';

/// Estimates remaining time from progress samples using an exponentially
/// smoothed rate (EMA), so the estimate does not jump around.
///
/// Feed it every progress update; read [eta] / [visible] for display.
/// The estimate is only shown after 5% progress and 3 seconds, when it
/// starts meaning something.
class EtaTracker {
  EtaTracker({this.alpha = 0.3});

  /// EMA weight of the newest sample (0..1).
  final double alpha;

  double _progress = 0;
  double? _lastProgress;
  DateTime? _startedAt;
  DateTime? _lastAt;
  double? _ratePerSecond;

  double get progress => _progress;

  void reset() {
    _progress = 0;
    _lastProgress = null;
    _startedAt = null;
    _lastAt = null;
    _ratePerSecond = null;
  }

  void update(double progress, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final p = progress.clamp(0.0, 1.0);
    final last = _lastProgress;
    if (_startedAt == null || (last != null && p < last - 0.05)) {
      // First sample, or progress jumped backwards: a new job started.
      _startedAt = at;
      _ratePerSecond = null;
      _lastProgress = p;
      _lastAt = at;
      _progress = p;
      return;
    }
    final dt = at.difference(_lastAt!).inMilliseconds / 1000;
    if (dt >= 0.05) {
      final dp = p - last!;
      if (dp > 0) {
        final instant = dp / dt;
        final rate = _ratePerSecond;
        _ratePerSecond = rate == null
            ? instant
            : alpha * instant + (1 - alpha) * rate;
      } else if (dt >= 1 && _ratePerSecond != null) {
        // Stalled: let the estimate grow instead of freezing.
        _ratePerSecond = _ratePerSecond! * 0.85;
      }
      _lastProgress = p;
      _lastAt = at;
    }
    _progress = p;
  }

  Duration? get eta {
    final rate = _ratePerSecond;
    if (rate == null || rate <= 0) return null;
    if (_progress >= 1) return Duration.zero;
    final seconds = ((1 - _progress) / rate).round().clamp(0, 7200);
    return Duration(seconds: seconds);
  }

  bool get visible => visibleAt(DateTime.now());

  /// Same as [visible] for an explicit clock reading (tests, previews).
  bool visibleAt(DateTime now) {
    final started = _startedAt;
    if (started == null || _progress < 0.05 || _progress >= 1) {
      return false;
    }
    if (now.difference(started) < const Duration(seconds: 3)) {
      return false;
    }
    return eta != null;
  }
}

/// Arabic duration phrase: «ثوانٍ معدودة», «12 ثانية», «دقيقتين», …
String formatEta(Duration duration) {
  final seconds = duration.inSeconds;
  if (seconds < 5) return 'ثوانٍ معدودة';
  if (seconds < 60) return _arabicUnit(seconds, 'ثانية', 'ثانيتين', 'ثوانٍ');
  final minutes = (seconds / 60).round();
  if (minutes < 60) return _arabicUnit(minutes, 'دقيقة', 'دقيقتين', 'دقائق');
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  final hourPart = _arabicUnit(hours, 'ساعة', 'ساعتين', 'ساعات');
  if (rest == 0) return hourPart;
  return '$hourPart و${_arabicUnit(rest, 'دقيقة', 'دقيقتين', 'دقائق')}';
}

String _arabicUnit(int n, String one, String two, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n <= 10) return '$n $many';
  return '$n $one';
}

/// «باقي حوالي X» line driven by an [EtaTracker]. Appears only once the
/// estimate is trustworthy (after 5% and 3 seconds); pass a shared
/// [tracker] if the parent also needs the raw estimate.
class EtaText extends StatefulWidget {
  const EtaText({
    super.key,
    required this.progress,
    this.tracker,
    this.colors,
    this.style,
    this.showIcon = true,
  });

  /// 0..1.
  final double progress;
  final EtaTracker? tracker;
  final List<Color>? colors;
  final TextStyle? style;
  final bool showIcon;

  @override
  State<EtaText> createState() => _EtaTextState();
}

class _EtaTextState extends State<EtaText> {
  late final EtaTracker _ownTracker = EtaTracker();
  Timer? _ticker;

  EtaTracker get _tracker => widget.tracker ?? _ownTracker;

  @override
  void initState() {
    super.initState();
    _tracker.update(widget.progress);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.progress < 1) setState(() {});
    });
  }

  @override
  void didUpdateWidget(EtaText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress != oldWidget.progress) {
      _tracker.update(widget.progress);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final eta = _tracker.visible ? _tracker.eta : null;
    final style =
        widget.style ??
        TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: palette.muted,
        );
    return AnimatedSwitcher(
      duration: context.motion.fast,
      child: eta == null
          ? const SizedBox.shrink(key: ValueKey('eta-hidden'))
          : Row(
              key: const ValueKey('eta-shown'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.showIcon) ...[
                  Icon(
                    Icons.schedule_rounded,
                    size: 16,
                    color: _resolveColors(context, widget.colors).last,
                  ),
                  const SizedBox(width: 6),
                ],
                Text('باقي حوالي ${formatEta(eta)}', style: style),
              ],
            ),
    );
  }
}
