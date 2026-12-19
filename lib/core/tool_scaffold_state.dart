part of 'tool_scaffold.dart';

class _ToolScaffoldState extends State<ToolScaffold> {
  late final ToolSettingsController _settings = ToolSettingsController(
    widget.tool.id,
    defaults: widget.defaultSettings,
  );
  late List<PickedFile> _files = List.of(widget.initialFiles);
  bool _busy = false;
  bool _advancedOpen = false;

  List<Color> get _colors => studioGradient(widget.tool.tab);
  bool get _canRun =>
      !_busy && (!widget.requireFile || _files.length >= widget.minFiles);

  @override
  void initState() {
    super.initState();
    _settings.load();
  }

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  Future<void> _pick({bool replace = false}) async {
    AppState.instance.tap();
    try {
      if (widget.allowMultiple) {
        final picked = await pickMany(
          type: widget.fileType,
          extensions: widget.extensions,
          title: widget.fileStepTitle,
        );
        if (picked.isEmpty || !mounted) return;
        setState(() {
          final known = _files.map((f) => f.path).toSet();
          _files = [..._files, ...picked.where((f) => !known.contains(f.path))];
        });
      } else {
        final picked = await pickOne(
          type: widget.fileType,
          extensions: widget.extensions,
          title: widget.fileStepTitle,
        );
        if (picked == null || !mounted) return;
        setState(() => _files = [picked]);
      }
    } catch (e) {
      if (mounted) showError(context, e, 'اختيار الملف');
    }
  }

  Future<void> _run() async {
    if (!_canRun) return;
    AppState.instance.tap();
    setState(() => _busy = true);
    try {
      await widget.onRun(List.unmodifiable(_files), _settings);
    } catch (e) {
      if (mounted) showError(context, e, widget.tool.title);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: LuxuryBackground(
        accent: _colors,
        child: SafeArea(
          child: Column(
            children: [
              _header(theme),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                  children: [
                    if (widget.requireFile) ...[
                      _stepTitle(theme, 1, widget.fileStepTitle),
                      const SizedBox(height: 10),
                      _fileCard(theme),
                      const SizedBox(height: 22),
                    ],
                    if (widget.settingsBuilder != null ||
                        widget.advancedBuilder != null) ...[
                      _stepTitle(
                        theme,
                        widget.requireFile ? 2 : 1,
                        widget.settingsTitle,
                        trailing: TextButton.icon(
                          onPressed: () async {
                            AppState.instance.tap();
                            await _settings.reset();
                            if (context.mounted) {
                              showSnack(context, 'رجعنا للإعدادات الافتراضية');
                            }
                          },
                          icon: const Icon(Icons.restart_alt_rounded, size: 18),
                          label: const Text('الافتراضي'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      GlassCard(
                        child: ListenableBuilder(
                          listenable: _settings,
                          builder: (context, _) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.settingsBuilder != null)
                                widget.settingsBuilder!(
                                  context,
                                  _settings,
                                  _files,
                                ),
                              if (widget.advancedBuilder != null) ...[
                                if (widget.settingsBuilder != null)
                                  const Divider(height: 28),
                                _advancedToggle(theme),
                                AnimatedCrossFade(
                                  duration: const Duration(milliseconds: 280),
                                  crossFadeState: _advancedOpen
                                      ? CrossFadeState.showSecond
                                      : CrossFadeState.showFirst,
                                  firstChild: const SizedBox(
                                    width: double.infinity,
                                  ),
                                  secondChild: Padding(
                                    padding: const EdgeInsets.only(top: 14),
                                    child: widget.advancedBuilder!(
                                      context,
                                      _settings,
                                      _files,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: PrimaryButton(
                  label: _canRun || _busy
                      ? widget.runLabel
                      : '${widget.runLabel} — اختر ملف الأول',
                  icon: widget.runIcon,
                  colors: _colors,
                  busy: _busy,
                  onPressed: _canRun ? _run : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 18, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'رجوع',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          GradientIcon(icon: widget.tool.icon, colors: _colors, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.tool.title,
                  style: theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  widget.tool.subtitle,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'شرح الأداة',
            onPressed: () => showToolHelp(context, widget.tool),
            icon: Icon(Icons.help_outline_rounded, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _stepTitle(ThemeData theme, int n, String title, {Widget? trailing}) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: _colors),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$n',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
        ?trailing,
      ],
    );
  }

  Widget _advancedToggle(ThemeData theme) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        AppState.instance.tap();
        setState(() => _advancedOpen = !_advancedOpen);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(Icons.tune_rounded, size: 20, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text('خيارات متقدمة', style: theme.textTheme.titleSmall),
            ),
            AnimatedRotation(
              turns: _advancedOpen ? 0.5 : 0,
              duration: const Duration(milliseconds: 280),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fileCard(ThemeData theme) {
    if (_files.isEmpty) {
      return GlassCard(
        onTap: _pick,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
        child: Column(
          children: [
            GradientIcon(
              icon: Icons.upload_file_rounded,
              colors: _colors,
              size: 62,
              iconSize: 30,
            ),
            const SizedBox(height: 12),
            Text(
              widget.pickLabel ??
                  (widget.allowMultiple
                      ? 'اضغط لاختيار الملفات'
                      : 'اضغط لاختيار ملف'),
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              widget.extensions != null
                  ? 'الصيغ المدعومة: ${widget.extensions!.join('، ')}'
                  : 'كل الشغل على جهازك بدون إنترنت 🔒',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _files.length; i++) ...[
            if (i > 0) const Divider(height: 18),
            _fileRow(theme, _files[i]),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (widget.allowMultiple)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('إضافة ملفات'),
                  ),
                )
              else
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pick(replace: true),
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: const Text('تغيير الملف'),
                  ),
                ),
              if (widget.allowMultiple && _files.length > 1) ...[
                const SizedBox(width: 10),
                Text(
                  '${_files.length} ملفات • ${formatBytes(_files.fold(0, (a, f) => a + f.sizeBytes))}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
          if (_files.length < widget.minFiles)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'محتاج ${widget.minFiles} ملفات على الأقل عشان تبدأ',
                style: TextStyle(color: AppColors.gold, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fileRow(ThemeData theme, PickedFile file) {
    final kind = kindForPath(file.path);
    final icon = switch (kind) {
      'pdf' => Icons.picture_as_pdf_rounded,
      'video' => Icons.movie_rounded,
      'audio' => Icons.audiotrack_rounded,
      'image' => Icons.image_rounded,
      _ => Icons.insert_drive_file_rounded,
    };
    return Row(
      children: [
        if (kind == 'image')
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(file.path),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  GradientIcon(icon: icon, colors: _colors, size: 48),
            ),
          )
        else
          GradientIcon(icon: icon, colors: _colors, size: 48, iconSize: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                file.name,
                style: theme.textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                formatBytes(file.sizeBytes),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'إزالة',
          visualDensity: VisualDensity.compact,
          onPressed: () => setState(
            () => _files = _files.where((f) => f.path != file.path).toList(),
          ),
          icon: Icon(Icons.close_rounded, color: AppColors.muted, size: 20),
        ),
      ],
    );
  }
}
