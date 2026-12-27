import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/pencil.dart';
import 'package:saber/data/tools/stroke_properties.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:sbn/tool_id.dart';

class Pen extends Tool {
  @protected
  @visibleForTesting
  new({
    required this.name,
    required this.sizeMin,
    required this.sizeMax,
    required this.sizeStep,
    required this.icon,
    required this.options,
    required this.pressureEnabled,
    required this.color,
    required this.toolId,
  });

  new fountainPen()
    : name = t.editor.pens.fountainPen,
      sizeMin = 1,
      sizeMax = 25,
      sizeStep = 1,
      icon = fountainPenIcon,
      options = stows.lastFountainPenOptions.value,
      pressureEnabled = true,
      color = Colors.black,
      toolId = .fountainPen;

  new ballpointPen()
    : name = t.editor.pens.ballpointPen,
      sizeMin = 1,
      sizeMax = 25,
      sizeStep = 1,
      icon = ballpointPenIcon,
      options = stows.lastBallpointPenOptions.value,
      pressureEnabled = false,
      color = Colors.black,
      toolId = .ballpointPen;

  new brushPen()
    : name = t.editor.pens.brushPen,
      sizeMin = 1,
      sizeMax = 25,
      sizeStep = 1,
      icon = brushPenIcon,
      options = stows.lastBrushPenOptions.value,
      pressureEnabled = true,
      color = Colors.black,
      toolId = .brushPen;

  new feltTipPen()
    : name = t.editor.pens.feltTipPen,
      sizeMin = 1,
      sizeMax = 25,
      sizeStep = 1,
      icon = feltTipPenIcon,
      options = stows.lastFeltTipPenOptions.value,
      pressureEnabled = false,
      color = Colors.black,
      toolId = .feltTipPen;

  final String name;
  final double sizeMin, sizeMax, sizeStep;
  late final int sizeStepsBetweenMinAndMax = ((sizeMax - sizeMin) / sizeStep)
      .round();
  final Object icon;

  @override
  final ToolId toolId;

  static const fountainPenIcon = FontAwesomeIcons.penFancy;
  static const ballpointPenIcon = FontAwesomeIcons.pen;

  static const brushPenIcon = FontAwesomeIcons.paintbrush;
  static const feltTipPenIcon = FontAwesomeIcons.marker;

  /// While true, every pen draws a straight line
  /// from where it touched down to where it was lifted.
  static var straightLine = false;

  /// The pencil's shader ignores opacity,
  /// and the highlighter's opacity is fixed.
  bool get supportsOpacity => toolId != .pencil && toolId != .highlighter;

  static Stroke? currentStroke;
  Offset _lineStart = .zero;
  Color color;
  bool pressureEnabled;
  StrokeOptions options;

  /// Selects the pen that every note is opened with.
  static void selectDefaultPen() {
    stows.lastBallpointPenOptions.value = ballpointPenOptions;
    currentPen = Pen.ballpointPen();
    straightLine = false;
  }

  static var _currentPen = Pen.ballpointPen();
  static Pen get currentPen => _currentPen;
  static set currentPen(Pen currentPen) {
    assert(
      currentPen is! Highlighter,
      'Use Highlighter.currentHighlighter instead',
    );
    assert(currentPen is! Pencil, 'Use Pencil.currentPencil instead');
    _currentPen = currentPen;
  }

  void onDragStart(
    Offset position,
    EditorPage page,
    int pageIndex,
    double? pressure,
  ) {
    currentStroke = Stroke(
      color: color,
      pressureEnabled: pressureEnabled,
      options: options.copyWith(isComplete: false).forNewStroke(toolId),
      pageIndex: pageIndex,
      page: page,
      toolId: toolId,
    );
    _lineStart = position;
    onDragUpdate(position, pressure);
  }

  void onDragUpdate(Offset position, double? pressure) {
    final stroke = currentStroke;
    if (stroke == null) return;

    if (straightLine) {
      // Keep just the two ends of the line. The canvas holds on to this
      // stroke while it's being drawn, so it can't be replaced.
      stroke.options.simulatePressure = false;
      while (!stroke.isEmpty) {
        stroke.popFirstPoint();
      }
      stroke.addPoint(_lineStart, pressure);
    }

    stroke.addPoint(position, pressure);
  }

  Stroke? onDragEnd() {
    final stroke = currentStroke;
    currentStroke = null;
    if (stroke == null) return null;

    stroke
      ..options.isComplete = true
      ..markPolygonNeedsUpdating();
    if (straightLine) stroke.convertToLine();
    return stroke;
  }

  /// The default stroke options.
  ///
  /// Note that these are different to the default options in [StrokeOptions]
  /// e.g. [StrokeOptions.defaultSize] for historical reasons
  /// (i.e. [StrokeOptions.toJson] does not include default values.)
  static final defaultOptions = StrokeOptions(size: 5);

  static StrokeOptions get fountainPenOptions => defaultOptions.copyWith();
  static StrokeOptions get ballpointPenOptions =>
      defaultOptions.copyWith(size: 3);
  static StrokeOptions get brushPenOptions =>
      defaultOptions.copyWith(size: 10, thinning: 0.9);
  static StrokeOptions get feltTipPenOptions =>
      defaultOptions.copyWith(thinning: 0);
  static StrokeOptions get shapePenOptions =>
      defaultOptions.copyWith(smoothing: 0, streamline: 0);
  static StrokeOptions get highlighterOptions =>
      defaultOptions.copyWith(size: 30);
  static StrokeOptions get pencilOptions => defaultOptions.copyWith(
    streamline: 0.1,
    start: StrokeEndOptions.start(taperEnabled: true, customTaper: 1),
    end: StrokeEndOptions.end(taperEnabled: true, customTaper: 1),
  );
}
