import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'timeline_logic.dart';

/// Generates and caches the small images the video tools need for their
/// UI: filmstrip thumbnails, waveform strips, single merge thumbnails and
/// filtered one-frame previews.
///
/// These are throwaway UI assets, so they are produced with FFmpegKit
/// directly into the temporary directory instead of going through
/// `VideoService.run` (which registers real outputs in the library).
/// Each asset is generated once per file version (path + size + mtime)
/// and then reused from cache; concurrent requests share one future.
/// Failures return null/empty — callers fall back to a plain strip.
class MediaThumbCache {
  MediaThumbCache._();

  static final _inflight = <String, Future<Object?>>{};

  static Future<Directory> _folderFor(String path) async {
    final file = File(path);
    var size = 0;
    var modifiedMs = 0;
    try {
      final stat = await file.stat();
      size = stat.size;
      modifiedMs = stat.modified.millisecondsSinceEpoch;
    } catch (_) {
      // Missing file: FFmpeg will fail below and the UI falls back.
    }
    final tmp = await getTemporaryDirectory();
    final dir = Directory(
      '${tmp.path}/alaa_studio_cache/timeline/'
      '${cacheKeyFor(path, size, modifiedMs)}',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<T> _once<T>(String key, Future<T> Function() make) {
    final existing = _inflight[key];
    if (existing != null) return existing.then((v) => v as T);
    final future = make();
    _inflight[key] = future.then<Object?>((v) => v);
    return future.whenComplete(() => _inflight.remove(key));
  }

  static Future<bool> _runFfmpeg(List<String> args) async {
    try {
      final session = await FFmpegKit.executeWithArguments(args);
      final rc = await session.getReturnCode();
      return ReturnCode.isSuccess(rc);
    } catch (e) {
      debugPrint('[thumb_cache] $e');
      return false;
    }
  }

  static Future<bool> _usable(File file) async {
    try {
      return await file.exists() && await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Filmstrip thumbnails spread over the whole video (empty on failure).
  static Future<List<File>> filmstrip(String path, double durationSec) {
    final count = frameCountFor(durationSec);
    if (count == 0) return Future.value(const []);
    return _once('strip|$path|$count', () async {
      final dir = await _folderFor(path);
      final files = [
        for (var i = 0; i < count; i++) File('${dir.path}/${frameFileName(i)}'),
      ];
      final cached = <File>[];
      for (final f in files) {
        if (await _usable(f)) cached.add(f);
      }
      if (cached.length == count) return cached;
      final ok = await _runFfmpeg(
        filmstripArgs(
          input: path,
          outputPattern: '${dir.path}/frame_%03d.jpg',
          durationSec: durationSec,
          count: count,
        ),
      );
      if (!ok) return cached;
      final produced = <File>[];
      for (final f in files) {
        if (await _usable(f)) produced.add(f);
      }
      return produced;
    });
  }

  /// One wide waveform image for an audio (or video-with-audio) file.
  static Future<File?> waveform(String path) {
    return _once('wave|$path', () async {
      final dir = await _folderFor(path);
      final out = File('${dir.path}/waveform.png');
      if (await _usable(out)) return out;
      final ok = await _runFfmpeg(
        waveformStripArgs(input: path, output: out.path),
      );
      return ok && await _usable(out) ? out : null;
    });
  }

  /// A single thumbnail near the start of a video (merge list rows).
  static Future<File?> singleThumb(String path) {
    return _once('thumb|$path', () async {
      final dir = await _folderFor(path);
      final out = File('${dir.path}/thumb.jpg');
      if (await _usable(out)) return out;
      var ok = await _runFfmpeg(
        previewFrameArgs(input: path, output: out.path, atSec: 0.5, width: 160),
      );
      if (!ok || !await _usable(out)) {
        ok = await _runFfmpeg(
          previewFrameArgs(input: path, output: out.path, atSec: 0, width: 160),
        );
      }
      return ok && await _usable(out) ? out : null;
    });
  }

  /// One frame at [atSec] with filter chain [vf] applied, for the
  /// cinema/enhance/crop previews. Cached per filter + moment.
  static Future<File?> filteredPreview(
    String path, {
    required double atSec,
    required String? vf,
  }) {
    final name = previewFileName(vf, atSec);
    return _once('preview|$path|$name', () async {
      final dir = await _folderFor(path);
      final out = File('${dir.path}/$name');
      if (await _usable(out)) return out;
      final ok = await _runFfmpeg(
        previewFrameArgs(input: path, output: out.path, atSec: atSec, vf: vf),
      );
      return ok && await _usable(out) ? out : null;
    });
  }
}
