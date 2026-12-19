/// شاشة استوديو التعديل غير الهدّام — نقطة الدخول العامة للفريق:
///
/// ```dart
/// Navigator.push(context, fadeThroughRoute(EditStudioScreen(path)));
/// ```
///
/// المشغل (ProPlayer) يستطيع إضافة زر «تعديل» يفتح هذه الشاشة بالمسار
/// نفسه؛ لا حاجة لأي ربط آخر. التعديلات تُحفظ تلقائيًا كمشروع JSON،
/// وعند الرجوع لنفس الفيديو يُعرض «كمّل التعديل؟».
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/widgets.dart';
import '../video/tools/timeline_logic.dart';
import '../video/video_service.dart';
import 'edit_export_ui.dart';
import 'edit_history.dart';
import 'edit_ops.dart';
import 'edit_panels_clip.dart';
import 'edit_panels_elements.dart';
import 'edit_panels_look.dart';
import 'edit_panels_media.dart';
import 'edit_preview.dart';
import 'edit_preview_engine.dart';
import 'edit_project_doc.dart';
import 'edit_store.dart';
import 'edit_timeline.dart';

part 'edit_studio_parts.dart';

enum _EditTool {
  clip('قص وتقسيم', Icons.content_cut_rounded),
  speed('سرعة', Icons.speed_rounded),
  audio('صوت', Icons.graphic_eq_rounded),
  color('ألوان', Icons.palette_outlined),
  transform('تحويل', Icons.crop_rotate_rounded),
  elements('عناصر', Icons.text_fields_rounded),
  music('موسيقى', Icons.library_music_rounded),
  templates('قوالب', Icons.grid_view_rounded),
  captions('ترجمة', Icons.subtitles_outlined);

  const _EditTool(this.label, this.icon);
  final String label;
  final IconData icon;
}


class EditStudioScreen extends StatefulWidget {
  const EditStudioScreen(this.path, {super.key});

  /// مسار الفيديو الأصلي — لا يُعدَّل أبدًا.
  final String path;

  @override
  State<EditStudioScreen> createState() => _EditStudioScreenState();
}

class _EditStudioScreenState extends State<EditStudioScreen>
    with WidgetsBindingObserver {
  final _engine = EditPreviewEngine();
  EditHistory? _history;
  String? _selectedClipId;
  String? _selectedElementId;
  _EditTool _tool = _EditTool.clip;
  bool _loading = true;
  String? _error;
  Timer? _saveTimer;

  EditProject? get _project => _history?.current;
  EditClip? get _selectedClip {
    final p = _project;
    if (p == null || p.clips.isEmpty) return null;
    for (final c in p.clips) {
      if (c.id == _selectedClipId) return c;
    }
    return p.clips.first;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      if (!await File(widget.path).exists()) {
        throw const VideoException('ملف الفيديو مش موجود');
      }
      final info = await VideoService.probe(widget.path);
      final now = DateTime.now().millisecondsSinceEpoch;
      var project = EditProject.fresh(
        sourcePath: widget.path,
        sourceDurationSec: info.durationSec,
        sourceWidth: info.width,
        sourceHeight: info.height,
        hasAudio: info.hasAudio,
        nowMs: now,
      );
      final saved = await EditProjectStore.loadFor(widget.path);
      if (!mounted) return;
      if (saved != null && !saved.isPristine) {
        final resume = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('كمّل التعديل؟'),
            content: const Text(
              'لقينا مشروع تعديل محفوظ للفيديو ده. تكمّل من حيث وقفت '
              'ولا تبدأ من جديد؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('ابدأ من جديد'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('كمّل من حيث وقفت'),
              ),
            ],
          ),
        );
        if (resume == true) {
          // تحديث حقائق المصدر مع إبقاء التعديلات كما هي.
          project = saved.copyWith(
            sourceDurationSec: info.durationSec,
            sourceWidth: info.width,
            sourceHeight: info.height,
            hasAudio: info.hasAudio,
          );
        } else {
          unawaited(EditProjectStore.clear(widget.path));
        }
      }
      if (!mounted) return;
      setState(() {
        _history = EditHistory(project);
        _selectedClipId = project.clips.firstOrNull?.id;
        _loading = false;
      });
      await _engine.init(widget.path, project);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e is VideoException
              ? e.message
              : 'مش قادر أفتح الفيديو ده للتعديل';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _saveNow();
      unawaited(_engine.pause());
    }
  }

  void _saveNow() {
    _saveTimer?.cancel();
    final p = _project;
    if (p != null) unawaited(EditProjectStore.save(p));
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _saveNow);
  }

  void _onChanged(EditProject next, {String? coalesceKey}) {
    final history = _history;
    if (history == null) return;
    final stamped = next.copyWith(
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    history.push(stamped, coalesceKey: coalesceKey);
    _engine.updateProject(stamped);
    _scheduleSave();
    setState(() {});
  }

  void _refresh(VoidCallback fn) => setState(fn);

  void _undo() {
    final p = _history?.undo();
    if (p == null) return;
    _engine.updateProject(p);
    _scheduleSave();
    setState(() {});
  }

  void _redo() {
    final p = _history?.redo();
    if (p == null) return;
    _engine.updateProject(p);
    _scheduleSave();
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveNow();
    _engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: const Text('استوديو التعديل'),
        actions: [
          IconButton(
            tooltip: 'تراجع',
            icon: const Icon(Icons.undo_rounded),
            onPressed: (_history?.canUndo ?? false) ? _undo : null,
          ),
          IconButton(
            tooltip: 'إعادة',
            icon: const Icon(Icons.redo_rounded),
            onPressed: (_history?.canRedo ?? false) ? _redo : null,
          ),
        ],
      ),
      body: LuxuryBackground(
        child: SafeArea(child: _body(palette)),
      ),
      bottomNavigationBar: _project == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: PrimaryButton(
                  label: 'تصدير الفيديو',
                  icon: Icons.ios_share_rounded,
                  onPressed: () {
                    unawaited(_engine.pause());
                    final p = _project;
                    if (p != null) {
                      unawaited(exportEditProject(context, p));
                    }
                  },
                ),
              ),
            ),
    );
  }

  Widget _body(AppPalette palette) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _project == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error ?? 'حصلت مشكلة',
            style: TextStyle(color: palette.error),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final project = _project!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape =
            constraints.maxWidth > constraints.maxHeight &&
            constraints.maxWidth > 700;
        final preview = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EditPreview(
              project: project,
              engine: _engine,
              selectedElementId: _selectedElementId,
              onElementTap: (e) =>
                  setState(() => _selectedElementId = e.id),
              onElementMoved: (e, x, y) => _onChanged(
                project.upsertElement(e.copyWith(x: x, y: y)),
                coalesceKey: 'el_move_${e.id}',
              ),
            ),
            _transport(palette, project),
          ],
        );
        final editor = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedBuilder(
              animation: _engine,
              builder: (context, _) => EditTimeline(
                project: project,
                playheadSec: _engine.outputSec,
                selectedClipId: _selectedClip?.id,
                onSelectClip: (id) =>
                    setState(() => _selectedClipId = id),
                onSeek: (sec) => unawaited(_engine.seekOutput(sec)),
                onTrimClip: (clip, start, end) => _onChanged(
                  project.trimClip(clip.id, start, end),
                  coalesceKey: 'trim_${clip.id}',
                ),
                onTrimEnd: () => _history?.breakCoalescing(),
                onMoveClip: (from, to) =>
                    _onChanged(project.moveClip(from, to)),
              ),
            ),
            _toolbar(palette),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _panel(project),
              ),
            ),
          ],
        );
        if (landscape) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: preview,
                ),
              ),
              Expanded(flex: 6, child: editor),
            ],
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.42,
                ),
                child: preview,
              ),
            ),
            Expanded(child: editor),
          ],
        );
      },
    );
  }
}
