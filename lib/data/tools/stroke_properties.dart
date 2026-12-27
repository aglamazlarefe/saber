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

/// Streamline for new strokes of the writing pens.
///
/// The default streamline (0.5) makes the ink trail the nib by about half a
/// stroke width when writing quickly. Only new strokes use this value: strokes
/// without an `sl` key still load with the default.
const handwritingStreamline = 0.15;

extension HandwritingStrokeOptions on StrokeOptions {
  /// Returns the options of a new stroke drawn with [toolId].
  ///
  /// Writing pens get [handwritingStreamline]; pencil, highlighter and shape
  /// pen share the pen code path, so they keep their own streamline. The brush
  /// also gets tapered ends, in proportion to its size.
  StrokeOptions forNewStroke(ToolId toolId) {
    final isBrush = toolId == ToolId.brushPen;
    return copyWith(
      streamline: switch (toolId) {
        .fountainPen ||
        .ballpointPen ||
        .brushPen ||
        .feltTipPen => handwritingStreamline,
        _ => null,
      },
      // copies, so that straightening a stroke doesn't change the pen
      start: StrokeEndOptions.start(
        cap: start.cap,
        taperEnabled: isBrush || start.taperEnabled,
        customTaper: isBrush ? size * 1.5 : start.customTaper,
        easing: start.easing,
      ),
      end: StrokeEndOptions.end(
        cap: end.cap,
        taperEnabled: isBrush || end.taperEnabled,
        customTaper: isBrush ? size * 3 : end.customTaper,
        easing: end.easing,
      ),
    );
  }
}
