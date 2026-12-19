/// الحفظ التلقائي لمشاريع التعديل: ملف JSON لكل فيديو مصدر داخل
/// مستندات التطبيق، حتى يجد المستخدم «كمّل التعديل؟» عند الرجوع.
/// الأصلي لا يُلمس أبدًا؛ حذف المشروع يحذف ملف الوصف فقط.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../video/tools/timeline_logic.dart';
import 'edit_project_doc.dart';

class EditProjectStore {
  EditProjectStore._();

  static Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/AlaaStudioPro/EditorProjects');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<File> _fileFor(String sourcePath) async {
    final file = File(sourcePath);
    var size = 0;
    var modifiedMs = 0;
    try {
      final stat = await file.stat();
      size = stat.size;
      modifiedMs = stat.modified.millisecondsSinceEpoch;
    } catch (_) {
      // ملف مفقود: المفتاح بالمسار وحده يكفي للبحث عن مشروع قديم.
    }
    final dir = await _dir();
    return File(
      '${dir.path}/${cacheKeyFor(sourcePath, size, modifiedMs)}.json',
    );
  }

  /// المشروع المحفوظ لهذا المصدر إن وُجد وكان صالحًا، وإلا null.
  static Future<EditProject?> loadFor(String sourcePath) async {
    try {
      final file = await _fileFor(sourcePath);
      if (!await file.exists()) return null;
      final project = EditProject.decode(await file.readAsString());
      // حماية: مشروع لملف آخر (تطابق مفتاح نادر) لا يُعرض.
      if (project.sourcePath != sourcePath) return null;
      return project;
    } catch (e) {
      debugPrint('[edit_store] load: $e');
      return null;
    }
  }

  static Future<void> save(EditProject project) async {
    try {
      final file = await _fileFor(project.sourcePath);
      // كتابة ذرية تقريبية: مؤقت ثم إعادة تسمية.
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(project.encode(), flush: true);
      await tmp.rename(file.path);
    } catch (e) {
      debugPrint('[edit_store] save: $e');
    }
  }

  static Future<void> clear(String sourcePath) async {
    try {
      final file = await _fileFor(sourcePath);
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('[edit_store] clear: $e');
    }
  }
}
