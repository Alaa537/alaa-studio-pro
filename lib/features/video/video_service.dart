import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';

import '../../core/app_state.dart';
import 'ffmpeg_args.dart';

/// Probed facts about a media file (from FFprobe).
class MediaInfo {
  const MediaInfo({
    required this.path,
    required this.durationSec,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.hasAudio,
    required this.hasVideo,
    this.videoCodec,
    this.audioCodec,
  });

  final String path;
  final double durationSec;
  final int width;
  final int height;
  final int sizeBytes;
  final bool hasAudio;
  final bool hasVideo;
  final String? videoCodec;
  final String? audioCodec;

  Duration get duration => Duration(milliseconds: (durationSec * 1000).round());

  String get resolutionLabel =>
      (width > 0 && height > 0) ? '$width×$height' : 'غير معروف';
}

/// Arabic, user-facing failure from a video operation.
class VideoException implements Exception {
  const VideoException(this.message, {this.details});
  final String message;

  /// Raw FFmpeg log tail, for debugging only (never shown to the user).
  final String? details;

  @override
  String toString() => message;
}

/// The user cancelled the running operation.
class VideoCancelledException extends VideoException {
  const VideoCancelledException() : super('تم إلغاء العملية');
}

/// Thin wrapper around FFmpegKit: probing, running argument lists with
/// progress + cancellation, and registering outputs in the library.
class VideoService {
  VideoService._();

  /// Reads duration / resolution / streams of [path] with FFprobe.
  static Future<MediaInfo> probe(String path) async {
    final session = await FFprobeKit.getMediaInformation(path);
    final info = session.getMediaInformation();
    if (info == null) {
      throw const VideoException(
        'مش قادر أقرأ بيانات الملف ده. ممكن يكون تالف أو بصيغة غير مدعومة.',
      );
    }

    var width = 0;
    var height = 0;
    var hasAudio = false;
    var hasVideo = false;
    String? videoCodec;
    String? audioCodec;
    for (final stream in info.getStreams()) {
      switch (stream.getType()) {
        case 'video':
          // Skip attached pictures (album art) posing as video streams.
          if (!hasVideo) {
            hasVideo = true;
            videoCodec = stream.getCodec();
            width = stream.getWidth() ?? 0;
            height = stream.getHeight() ?? 0;
          }
        case 'audio':
          hasAudio = true;
          audioCodec ??= stream.getCodec();
      }
    }

    var sizeBytes = int.tryParse(info.getSize() ?? '') ?? 0;
    if (sizeBytes <= 0) {
      try {
        sizeBytes = await File(path).length();
      } catch (_) {
        sizeBytes = 0;
      }
    }

    return MediaInfo(
      path: path,
      durationSec: double.tryParse(info.getDuration() ?? '') ?? 0,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      hasAudio: hasAudio,
      hasVideo: hasVideo,
      videoCodec: videoCodec,
      audioCodec: audioCodec,
    );
  }

  /// Runs [args] (built by [FfmpegArgs] with [kOutputPlaceholder] as the
  /// output path) and returns the produced file.
  ///
  /// The output file is created via [OutputDirs.newFile] from
  /// [kind]/[prefix]/[ext], the placeholder in [args] is replaced with its
  /// path, and on success the file is registered in the library through
  /// [AppState.registerOutput]. Partial outputs are deleted on failure or
  /// cancellation.
  ///
  /// [expectedDurationSec] is the expected output length used to turn
  /// FFmpeg statistics into a 0–1 [onProgress] value; omit it for an
  /// indeterminate progress bar. [onSession] receives the session id so the
  /// UI can cancel via [cancel].
  static Future<File> run({
    required List<String> args,
    required String kind,
    required String prefix,
    required String ext,
    double? expectedDurationSec,
    void Function(double progress)? onProgress,
    void Function(int sessionId)? onSession,
  }) async {
    if (!args.contains(kOutputPlaceholder)) {
      throw ArgumentError(
        'args لازم تحتوي على $kOutputPlaceholder مكان مسار الإخراج',
      );
    }
    final output = await OutputDirs.newFile(kind, prefix, ext);
    final realArgs = [
      for (final a in args) a == kOutputPlaceholder ? output.path : a,
    ];

    final completer = Completer<File>();

    Future<void> deletePartial() async {
      try {
        if (await output.exists()) await output.delete();
      } catch (_) {
        // Best effort: a leftover partial file is harmless.
      }
    }

    try {
      final session = await FFmpegKit.executeWithArgumentsAsync(
        realArgs,
        (session) async {
          if (completer.isCompleted) return;
          try {
            final rc = await session.getReturnCode();
            if (ReturnCode.isSuccess(rc)) {
              final ok = await output.exists() && await output.length() > 0;
              if (!ok) {
                await deletePartial();
                completer.completeError(
                  const VideoException(
                    'العملية خلصت بس مفيش ملف ناتج. جرّب ملف تاني.',
                  ),
                );
                return;
              }
              onProgress?.call(1);
              await AppState.instance.registerOutput(output, kind);
              completer.complete(output);
            } else if (ReturnCode.isCancel(rc)) {
              await deletePartial();
              completer.completeError(const VideoCancelledException());
            } else {
              String? log;
              try {
                log = await session.getOutput();
              } catch (_) {
                log = null;
              }
              debugPrint('[ffmpeg $prefix] rc=${rc?.getValue()}\n$log');
              await deletePartial();
              completer.completeError(
                VideoException(
                  'معالجة الفيديو فشلت. ممكن الصيغة غير مدعومة أو '
                  'المساحة مش كفاية، جرّب تاني.',
                  details: log,
                ),
              );
            }
          } catch (e) {
            if (!completer.isCompleted) {
              await deletePartial();
              completer.completeError(
                e is VideoException
                    ? e
                    : VideoException(
                        'حصلت مشكلة غير متوقعة أثناء المعالجة.',
                        details: '$e',
                      ),
              );
            }
          }
        },
        null, // log callback: not needed, output fetched on failure
        (statistics) {
          if (onProgress == null ||
              expectedDurationSec == null ||
              expectedDurationSec <= 0) {
            return;
          }
          final doneSec = statistics.getTime() / 1000.0;
          onProgress((doneSec / expectedDurationSec).clamp(0.0, 0.99));
        },
      );
      final id = session.getSessionId();
      if (id != null) onSession?.call(id);
    } catch (e) {
      await deletePartial();
      if (!completer.isCompleted) {
        completer.completeError(
          VideoException(
            'مش قادر أبدأ معالجة الفيديو على الجهاز ده.',
            details: '$e',
          ),
        );
      }
    }

    return completer.future;
  }

  /// Cancels one running session, or every session when [sessionId] is null.
  static Future<void> cancel(int? sessionId) => FFmpegKit.cancel(sessionId);
}
