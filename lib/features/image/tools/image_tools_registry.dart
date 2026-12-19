import 'package:material_ui/material_ui.dart';

import '../../../core/file_service.dart';
import 'batch_tools.dart';
import 'collage_tool.dart';
import 'color_tools.dart';
import 'crop_tool.dart';
import 'draw_tool.dart';
import 'enhance_tools.dart';
import 'filters_tool.dart';
import 'frame_resize_tools.dart';
import 'grid_tool.dart';
import 'image_job.dart';
import 'meme_tool.dart';
import 'palette_tool.dart';
import 'target_size_tool.dart';
import 'text_tool.dart';
import 'watermark_tool.dart';

/// The 22 image tool ids, in catalog order. Ids are frozen (catalog,
/// favorites, assistant and settings storage all key off them).
const List<String> kImageToolIds = [
  'img_filters',
  'img_crop',
  'img_text',
  'img_draw',
  'img_frame',
  'img_resize',
  'img_collage',
  'img_social_pad',
  'img_color_picker',
  'img_batch',
  'img_palette',
  'img_rounded',
  'img_convert',
  'img_target_size',
  'img_selective',
  'img_censor',
  'img_effects',
  'img_meme',
  'img_grid_split',
  'img_watermark',
  'img_auto',
  'img_mirror',
];

bool isImageToolId(String id) => kImageToolIds.contains(id);

/// Builds the ToolScaffold screen for image tool [id], or null when [id]
/// is not an image tool. [initialFiles] seeds the picker with the studio
/// session image; [onCommit] adopts single-image results back into the
/// session; [preset] applies a home-screen template (email-small opens
/// img_target_size — see ImageToolPreset).
Widget? buildImageTool(
  String id, {
  List<PickedFile> initialFiles = const [],
  ImageSessionCommit? onCommit,
  ImageToolPreset? preset,
}) {
  return switch (id) {
    'img_filters' => FiltersTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_crop' => CropTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_text' => TextTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_draw' => DrawTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_frame' => FrameTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_resize' => ResizeTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_collage' => CollageTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_social_pad' => SocialPadTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_color_picker' => ColorPickerTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_batch' => BatchTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_palette' => PaletteTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_rounded' => RoundedTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_convert' => ConvertTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_target_size' => TargetSizeTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
      preset: preset,
    ),
    'img_selective' => SelectiveColorTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_censor' => CensorTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_effects' => EffectsTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_meme' => MemeTool(initialFiles: initialFiles, onCommit: onCommit),
    'img_grid_split' => GridSplitTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_watermark' => WatermarkTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_auto' => AutoEnhanceTool(
      initialFiles: initialFiles,
      onCommit: onCommit,
    ),
    'img_mirror' => MirrorTool(initialFiles: initialFiles, onCommit: onCommit),
    _ => null,
  };
}
