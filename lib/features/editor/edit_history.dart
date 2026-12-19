/// تراجع/إعادة غير محدود بلقطات المشروع الكاملة.
///
/// المشروع صغير (JSON) فاللقطات رخيصة، ولا حاجة لأوامر عكسية معقدة.
/// [push] مع نفس [coalesceKey] متتاليًا (سحب منزلق مثلًا) يستبدل آخر
/// لقطة بدل تكديس عشرات الخطوات لحركة واحدة.
library;

import 'edit_project_doc.dart';

class EditHistory {
  EditHistory(EditProject initial) : _current = initial;

  EditProject _current;
  final List<EditProject> _undo = [];
  final List<EditProject> _redo = [];
  String? _lastCoalesceKey;

  EditProject get current => _current;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoDepth => _undo.length;
  int get redoDepth => _redo.length;

  /// يسجّل حالة جديدة. [coalesceKey] يدمج التعديلات المتتالية من نفس
  /// التحكم (منزلق/سحب) في خطوة تراجع واحدة.
  void push(EditProject next, {String? coalesceKey}) {
    if (identical(next, _current)) return;
    final coalesce =
        coalesceKey != null && coalesceKey == _lastCoalesceKey;
    if (!coalesce) _undo.add(_current);
    _current = next;
    _redo.clear();
    _lastCoalesceKey = coalesceKey;
  }

  /// ينهي سلسلة الدمج الحالية (عند رفع الإصبع عن المنزلق مثلًا).
  void breakCoalescing() => _lastCoalesceKey = null;

  EditProject? undo() {
    if (_undo.isEmpty) return null;
    _redo.add(_current);
    _current = _undo.removeLast();
    _lastCoalesceKey = null;
    return _current;
  }

  EditProject? redo() {
    if (_redo.isEmpty) return null;
    _undo.add(_current);
    _current = _redo.removeLast();
    _lastCoalesceKey = null;
    return _current;
  }

  /// يستبدل الحاضر دون خطوة تراجع (تحميل مشروع محفوظ/بيانات مصدر محدثة).
  void reset(EditProject project) {
    _current = project;
    _undo.clear();
    _redo.clear();
    _lastCoalesceKey = null;
  }
}
