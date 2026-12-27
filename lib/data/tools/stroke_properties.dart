import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:sbn/tool_id.dart';

extension StrokeOptionsExtension on StrokeOptions {
  static void setDefaults() {
    StrokeOptions.defaultSize = 10;
    StrokeOptions.defaultThinning = 0.5;
    StrokeOptions.defaultSmoothing = 0;
    StrokeOptions.defaultStreamline = 0.5;
    StrokeEndOptions.defaultTaperEnabled = false;
    StrokeEndOptions.defaultCap = true;
    StrokeOptions.defaultSimulatePressure = true;
  }
}

/// Streamline for new fountain and ballpoint strokes.
///
/// The default streamline (0.5) makes the ink trail the nib by about half a
/// stroke width when writing quickly. Only new strokes use this value: strokes
/// without an `sl` key still load with the default.
const handwritingStreamline = 0.15;

extension HandwritingStrokeOptions on StrokeOptions {
  /// Returns these options with [handwritingStreamline] for fountain and
  /// ballpoint pens. Pencil, highlighter and shape pen share the pen code
  /// path, so they keep their own streamline.
  StrokeOptions forNewStroke(ToolId toolId) =>
      toolId == ToolId.fountainPen || toolId == ToolId.ballpointPen
      ? copyWith(streamline: handwritingStreamline)
      : this;
}
