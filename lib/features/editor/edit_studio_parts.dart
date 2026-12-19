part of 'edit_studio_screen.dart';

/// أزرار التشغيل وشريط الأدوات واختيار اللوحة.
extension _EditStudioParts on _EditStudioScreenState {
  Widget _transport(AppPalette palette, EditProject project) {
    return AnimatedBuilder(
      animation: _engine,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'رجوع 5 ثوانٍ',
            icon: const Icon(Icons.replay_5_rounded),
            onPressed: () =>
                unawaited(_engine.seekOutput(_engine.outputSec - 5)),
          ),
          IconButton.filled(
            tooltip: _engine.isPlaying ? 'إيقاف' : 'تشغيل',
            icon: Icon(
              _engine.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
            ),
            onPressed: () => unawaited(_engine.toggle()),
          ),
          IconButton(
            tooltip: 'تقديم 5 ثوانٍ',
            icon: const Icon(Icons.forward_5_rounded),
            onPressed: () =>
                unawaited(_engine.seekOutput(_engine.outputSec + 5)),
          ),
          const SizedBox(width: 8),
          Text(
            '${formatPrecise(_engine.outputSec)} / '
            '${formatPrecise(project.outputDurationSec)}',
            style: TextStyle(color: palette.muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(AppPalette palette) {
    return SizedBox(
      height: 64,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final tool in _EditTool.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                avatar: Icon(tool.icon, size: 18),
                label: Text(tool.label),
                selected: _tool == tool,
                onSelected: (_) => _refresh(() => _tool = tool),
              ),
            ),
        ],
      ),
    );
  }

  Widget _panel(EditProject project) {
    void coalesceEnd() => _history?.breakCoalescing();
    return switch (_tool) {
      _EditTool.clip => EditClipActionsPanel(
        project: project,
        selectedClip: _selectedClip,
        playheadSec: _engine.outputSec,
        onChanged: _onChanged,
        onSelectClip: (id) => _refresh(() => _selectedClipId = id),
      ),
      _EditTool.speed => EditSpeedPanel(
        project: project,
        selectedClip: _selectedClip,
        onChanged: _onChanged,
        onCoalesceEnd: coalesceEnd,
      ),
      _EditTool.audio => EditAudioPanel(
        project: project,
        selectedClip: _selectedClip,
        onChanged: _onChanged,
        onCoalesceEnd: coalesceEnd,
      ),
      _EditTool.color => EditColorPanel(
        project: project,
        onChanged: _onChanged,
        onCoalesceEnd: coalesceEnd,
      ),
      _EditTool.transform => EditTransformPanel(
        project: project,
        onChanged: _onChanged,
        onCoalesceEnd: coalesceEnd,
      ),
      _EditTool.elements => EditElementsPanel(
        project: project,
        playheadSec: _engine.outputSec,
        selectedElementId: _selectedElementId,
        onChanged: _onChanged,
        onSelectElement: (id) =>
            _refresh(() => _selectedElementId = id),
        onCoalesceEnd: coalesceEnd,
      ),
      _EditTool.music => EditMusicPanel(
        project: project,
        onChanged: _onChanged,
        onCoalesceEnd: coalesceEnd,
      ),
      _EditTool.templates => EditTemplatesPanel(
        project: project,
        onChanged: _onChanged,
      ),
      _EditTool.captions => EditCaptionsPanel(
        project: project,
        onChanged: _onChanged,
      ),
    };
  }
}
