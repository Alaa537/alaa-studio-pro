import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import '../ffmpeg_args.dart';
import '../video_compress_tool.dart';
import 'aspect_watermark_tools.dart';
import 'audio_mix_tool.dart';
import 'audio_tools.dart';
import 'fade_volume_tools.dart';
import 'filter_tools.dart';
import 'frame_gif_tools.dart';
import 'merge_tools.dart';
import 'playback_tools.dart';
import 'simple_video_tools.dart';
import 'trim_tools.dart';

/// Ready-made presets the home screen / assistant can open directly.
///
/// Integration for the coordinator: pass one of these names as
/// `VideoScreen(preset: VideoPreset.whatsapp, presetNonce: n)` (bump the
/// nonce to re-open), or build the page with [videoPresetPage]. The
/// preset opens the matching tool with its settings pre-applied; the
/// user can still change everything before running.
abstract final class VideoPreset {
  /// «للواتساب»: compress to 720p with stronger compression (CRF 28)
  /// so the file sends fast and stays under WhatsApp limits.
  static const String whatsapp = 'whatsapp';

  /// «ريلز/تيك توك 9:16 بخلفية ضبابية»: aspect tool preset to
  /// vertical 9:16 with blurred-pad fill (no cropping).
  static const String reelsBlur9x16 = 'reels_blur_9x16';

  static const List<String> all = [whatsapp, reelsBlur9x16];
}

/// Builds the tool page for a catalog [toolId] (all 30 video/audio
/// tools), optionally pre-loading [initialFile]. Returns null for
/// unknown ids.
Widget? videoToolPage(String toolId, {PickedFile? initialFile}) {
  return switch (toolId) {
    'vid_trim' => VideoTrimTool(initialFile: initialFile),
    'vid_merge' => VideoMergeTool(initialFile: initialFile),
    'vid_audio' => VideoAudioTool(initialFile: initialFile),
    'vid_extract_audio' ||
    'vid_mute' ||
    'vid_reverse' ||
    'vid_boomerang' ||
    'vid_loudnorm' ||
    'vid_waveform' => SimpleVideoTool(toolId: toolId, initialFile: initialFile),
    'vid_speed' => VideoSpeedTool(initialFile: initialFile),
    'vid_compress' => VideoCompressTool(initialFile: initialFile),
    'vid_rotate' => VideoRotateTool(initialFile: initialFile),
    'vid_frame' => VideoFrameTool(initialFile: initialFile),
    'vid_gif' => VideoGifTool(initialFile: initialFile),
    'vid_aspect' => VideoAspectTool(initialFile: initialFile),
    'vid_fade' => VideoFadeTool(initialFile: initialFile),
    'vid_volume' => VideoVolumeTool(initialFile: initialFile),
    'vid_watermark' => VideoWatermarkTool(initialFile: initialFile),
    'vid_crop' => VideoCropTool(initialFile: initialFile),
    'vid_fps' => VideoFpsTool(initialFile: initialFile),
    'vid_enhance' => VideoEnhanceTool(initialFile: initialFile),
    'vid_loop' => VideoLoopTool(initialFile: initialFile),
    'aud_trim' => AudioTrimTool(initialFile: initialFile),
    'aud_merge' => AudioMergeTool(initialFile: initialFile),
    'aud_convert' => AudioConvertTool(initialFile: initialFile),
    'aud_silence' => AudioSilenceTool(initialFile: initialFile),
    'vid_contact_sheet' => VideoContactSheetTool(initialFile: initialFile),
    'vid_cinema' => VideoCinemaTool(initialFile: initialFile),
    'vid_convert' => VideoConvertTool(initialFile: initialFile),
    'aud_denoise' => AudioDenoiseTool(initialFile: initialFile),
    _ => null,
  };
}

/// Builds the page for a [VideoPreset] name, or null when unknown.
Widget? videoPresetPage(String preset, {PickedFile? initialFile}) {
  return switch (preset) {
    VideoPreset.whatsapp => VideoCompressTool(
      initialFile: initialFile,
      presetHeight: 720,
      presetCrf: 28,
      presetLabel: 'قالب واتساب جاهز: 720p بضغط أقوى لحجم أصغر وإرسال أسرع.',
    ),
    VideoPreset.reelsBlur9x16 => VideoAspectTool(
      initialFile: initialFile,
      presetSize: AspectPreset.vertical9x16,
      presetMode: AspectMode.padBlur,
    ),
    _ => null,
  };
}
