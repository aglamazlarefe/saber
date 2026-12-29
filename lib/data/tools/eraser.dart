import 'dart:math';
import 'dart:ui';

import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/partial_eraser.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:sbn/tool_id.dart';

double square(double x) => x * x;
double sqrDistanceBetween(Offset p1, Offset p2) =>
    square(p1.dx - p2.dx) + square(p1.dy - p2.dy);

class Eraser extends Tool {
  /// Null to follow the size chosen in the toolbar.
  final double? _size;
  double get size => _size ?? stows.lastEraserSize.value;
  double get sqrSize => square(size);

  List<Stroke> _erased = [];

  /// Set during a drag that only erases the parts of strokes it touches.
  PartialEraser? _partial;

  new({this._size});

  @override
  ToolId get toolId => .eraser;

  /// Set once a drag touches a tape. The rest of the drag only erases tapes,
  /// so that it can't erase what they hide.
  var _onlyTapes = false;

  bool _isErasable(Stroke stroke) => _onlyTapes
      ? stroke is TapeStroke
      : !stows.eraserOnlyHighlighter.value || stroke.toolId == .highlighter;

  /// Erases from [strokes] what is near the line from [from] to [to].
  ///
  /// Returns true if any stroke changed.
  bool erase(Offset from, Offset to, List<Stroke> strokes) {
    final tapes = strokes.whereType<TapeStroke>().where(
      (tape) => tape.isNear(from, to, size),
    );
    if (stows.eraserOnlyHighlighter.value) {
      if (tapes.any((tape) => !tape.revealed)) return false;
    } else if (tapes.isNotEmpty) {
      _onlyTapes = true;
    }

    if (_partial == null &&
        _erased.isEmpty &&
        !stows.eraserWholeStrokes.value) {
      _partial = PartialEraser(size, filter: _isErasable);
    }
    if (_partial case final partial?) {
      return partial.erase(from, to, strokes);
    }

    // Check along the way so that fast movements don't skip strokes
    final erasedBefore = _erased.length;
    final steps = max(1, ((to - from).distance / size).ceil());
    for (int i = 1; i <= steps; i++) {
      final position = Offset.lerp(from, to, i / steps)!;
      checkForOverlappingStrokes(
        position,
        strokes,
        filter: _isErasable,
      ).forEach(strokes.remove);
    }
    return _erased.length > erasedBefore;
  }

  /// Ends the drag, returning the change if anything was erased.
  Historic? finish() {
    _onlyTapes = false;
    final partial = _partial;
    _partial = null;
    if (partial != null) {
      final change = partial.toHistoric();
      return change.removed.isEmpty ? null : change;
    }

    final erased = onDragEnd();
    return erased.isEmpty ? null : HistoricDelete(strokes: erased, images: []);
  }

  /// Returns any [strokes] that are close to the given [eraserPos].
  List<Stroke> checkForOverlappingStrokes(
    Offset eraserPos,
    List<Stroke> strokes, {
    bool Function(Stroke stroke)? filter,
  }) {
    final List<Stroke> overlapping = [];
    final sqrSize = this.sqrSize;
    for (int i = 0; i < strokes.length; i++) {
      final stroke = strokes[i];
      if (filter != null && !filter(stroke)) continue;
      if (_shouldStrokeBeErased(eraserPos, stroke, sqrSize)) {
        overlapping.add(stroke);
        _erased.add(stroke);
      }
    }
    return overlapping;
  }

  /// Returns the strokes that have been erased during this drag.
  List<Stroke> onDragEnd() {
    final List<Stroke> erased = _erased;
    _erased = [];
    return erased;
  }

  static bool _shouldStrokeBeErased(
    Offset eraserPos,
    Stroke stroke,
    double sqrSize,
  ) {
    if (stroke is TapeStroke) {
      return square(stroke.distanceTo(eraserPos)) <= sqrSize;
    }

    if (stroke.length <= 3) {
      if (stroke.lowQualityPath.contains(eraserPos)) return true;
    }

    /// skip checking every few vertices for performance
    final int verticesToSkip = switch (stroke.lowQualityPolygon.length) {
      < 100 => 0,
      < 1000 => 1,
      _ => 2,
    };

    for (
      int i = 0;
      i < stroke.lowQualityPolygon.length;
      i += verticesToSkip + 1
    ) {
      final Offset strokeVertex = stroke.lowQualityPolygon[i];
      if (sqrDistanceBetween(strokeVertex, eraserPos) <= sqrSize) return true;
    }
    return false;
  }
}
