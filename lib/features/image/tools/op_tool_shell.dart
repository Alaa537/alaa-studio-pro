import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';
import '../../../core/file_service.dart';
import '../../../core/tool_scaffold.dart';
import 'image_job.dart';
import 'tool_widgets.dart';

/// Shell for the common single-image op tool: ToolScaffold + live
/// settings + advanced section (tool extras, then export format/quality)
/// + JobManager run + ResultScreen, via runSingleOpTool. Tools with
/// custom runners (composite, batch, crop…) build ToolScaffold directly.
class SingleOpToolShell extends StatelessWidget {
  const SingleOpToolShell({
    super.key,
    required this.toolId,
    required this.runLabel,
    required this.runIcon,
    required this.defaults,
    required this.settingsBuilder,
    required this.op,
    required this.argsFor,
    required this.prefix,
    required this.resultTitle,
    this.initialFiles = const [],
    this.onCommit,
    this.advancedExtraBuilder,
    this.stage = 'جارٍ معالجة الصورة…',
    this.fixedExt,
    this.commit = true,
  });

  final String toolId;
  final String runLabel;
  final IconData runIcon;
  final Map<String, Object?> defaults;
  final ToolSettingsBuilder settingsBuilder;
  final ToolSettingsBuilder? advancedExtraBuilder;
  final Uint8List Function(Map<String, Object?>) op;

  /// Full op arguments for the given image bytes + current settings.
  final Map<String, Object?> Function(
    Uint8List bytes,
    ToolSettingsController settings,
  )
  argsFor;
  final String prefix;
  final String resultTitle;
  final List<PickedFile> initialFiles;
  final ImageSessionCommit? onCommit;
  final String stage;

  /// Output extension when the format is not user-chosen (e.g. PNG for
  /// rounded corners); null means use the export format setting.
  final String? fixedExt;

  /// Whether the result becomes the studio session's current image.
  final bool commit;

  @override
  Widget build(BuildContext context) {
    final tool = toolById(toolId)!;
    return ToolScaffold(
      tool: tool,
      fileType: FileType.image,
      extensions: kImageExtensions,
      initialFiles: initialFiles,
      fileStepTitle: 'اختر الصورة',
      pickLabel: 'اضغط لاختيار صورة',
      runLabel: runLabel,
      runIcon: runIcon,
      defaultSettings: defaults,
      settingsBuilder: settingsBuilder,
      advancedBuilder: fixedExt != null && advancedExtraBuilder == null
          ? null
          : (context, s, files) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (advancedExtraBuilder != null) ...[
                  advancedExtraBuilder!(context, s, files),
                  const Divider(height: 28),
                ],
                if (fixedExt == null) ExportSettingsSection(settings: s),
              ],
            ),
      onRun: (files, s) => runSingleOpTool(
        context,
        toolId: toolId,
        title: tool.title,
        input: files.first,
        op: op,
        argsFor: (bytes) => argsFor(bytes, s),
        prefix: prefix,
        ext: fixedExt ?? readExport(s).format,
        resultTitle: resultTitle,
        onCommit: commit ? onCommit : null,
        stage: stage,
      ),
    );
  }
}
