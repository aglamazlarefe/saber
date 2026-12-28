import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:sbn/tool_id.dart';

/// Draws a straight [TapeStroke] along the drag.
class TapeTool extends Tool {
  new _();

  static final currentTape = TapeTool._();

  @override
  ToolId get toolId => .tape;

  static const tapeIcon = FontAwesomeIcons.tape;

  static const colors = <Color>[
    TapeStroke.defaultColor,
    Color(0xFFA5D6A7),
    Color(0xFF90CAF9),
    Color(0xFFF48FB1),
    Color(0xFFB0BEC5),
  ];

  TapeStroke? _tape;

  void onDragStart(Offset position, EditorPage page, int pageIndex) {
    Pen.currentStroke = _tape = TapeStroke(
      color: Color(stows.lastTapeColor.value),
      pageIndex: pageIndex,
      page: page,
      start: position,
      end: position,
      thickness: stows.lastTapeThickness.value.clamp(
        TapeStroke.minThickness,
        TapeStroke.maxThickness,
      ),
    );
  }

  void onDragUpdate(Offset position) {
    final tape = _tape;
    if (tape == null) return;
    final (_, end) = Stroke.snapLine(
      PointVector.fromOffset(offset: tape.start),
      PointVector.fromOffset(offset: position),
    );
    tape.end = Offset(end.dx, end.dy);
  }

  /// Returns null if the drag was too short.
  TapeStroke? onDragEnd() {
    final tape = _tape;
    Pen.currentStroke = _tape = null;
    return tape == null || tape.isEmpty ? null : tape;
  }
}
