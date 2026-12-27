import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_circle_stroke.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/partial_eraser.dart';
import 'package:sbn/has_size.dart';
import 'package:sbn/tool_id.dart';

const _page = HasSize(Size(200, 200));

StrokeOptions _options() => StrokeOptions(
  size: 10,
  streamline: 0,
  simulatePressure: false,
  isComplete: true,
);

/// A stroke through [points], 10 units wide, with no streamline.
Stroke _stroke(
  List<Offset> points, {
  List<double>? pressures,
  ToolId toolId = ToolId.fountainPen,
}) {
  final stroke = Stroke(
    color: Stroke.defaultColor,
    pressureEnabled: true,
    options: _options(),
    pageIndex: 0,
    page: _page,
    toolId: toolId,
  );
  for (int i = 0; i < points.length; i++) {
    stroke.addPoint(points[i], pressures?[i]);
  }
  return stroke;
}

/// A horizontal line along y = 50 from x = 0 to x = 100.
Stroke _line() => _stroke([const Offset(0, 50), const Offset(100, 50)]);

List<double> _xs(Stroke stroke) => [
  for (final point in pointsOfStroke(stroke)) point.dx,
];

void _expectXs(Stroke stroke, List<double> expected) {
  final actual = _xs(stroke);
  expect(actual.length, expected.length, reason: 'Points: $actual');
  for (int i = 0; i < expected.length; i++) {
    expect(actual[i], closeTo(expected[i], 1e-6));
  }
}

/// Mirrors what the editor does for [HistoricReplace].
void _apply(HistoricReplace historic, List<Stroke> page) {
  for (final stroke in historic.toRemove) {
    page.remove(stroke);
  }
  for (final insertion in historic.insertions) {
    page.insertAll(insertion.index, insertion.strokes);
  }
}

void main() {
  test('Erasing away from a stroke leaves it untouched', () {
    final stroke = _line();
    final strokes = [stroke];
    final eraser = PartialEraser(5);

    expect(
      eraser.erase(const Offset(50, 80), const Offset(50, 80), strokes),
      false,
    );
    expect(strokes, [stroke]);
    expect(identical(strokes.single, stroke), true);
    expect(eraser.finish().removed, isEmpty);
  });

  test('Cutting in the middle leaves two pieces in place', () {
    final strokes = [_line()];
    final eraser = PartialEraser(5);

    expect(
      eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes),
      true,
    );
    expect(strokes.length, 2);
    _expectXs(strokes[0], [0, 25, 40]);
    _expectXs(strokes[1], [60, 75, 100]);
  });

  test('Cutting at an end leaves one piece that starts at the cut', () {
    final strokes = [_line()];
    final eraser = PartialEraser(5);

    eraser.erase(const Offset(0, 50), const Offset(0, 50), strokes);
    expect(strokes.length, 1);
    _expectXs(strokes.single, [10, 25, 50, 75, 100]);
    expect(strokes.single.options.start.taperEnabled, false);
    expect(strokes.single.options.end.taperEnabled, false);
  });

  test('Erasing everything removes the stroke', () {
    final strokes = [_line()];
    final eraser = PartialEraser(5);

    expect(
      eraser.erase(const Offset(-20, 50), const Offset(120, 50), strokes),
      true,
    );
    expect(strokes, isEmpty);
    final result = eraser.finish();
    expect(result.removed.length, 1);
    expect(result.added, isEmpty);
  });

  test('A fast swipe between two points leaves no gap', () {
    final strokes = [_line()];
    final eraser = PartialEraser(3);

    // The eraser jumps from x = 20 to x = 80 in one event.
    eraser.erase(const Offset(20, 50), const Offset(80, 50), strokes);
    expect(strokes.length, 2);
    _expectXs(strokes[0], [0, 12]);
    _expectXs(strokes[1], [88, 100]);
  });

  test('Several cuts in one drag report the original once', () {
    final original = _line();
    final strokes = [original];
    final eraser = PartialEraser(5);

    eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes);
    eraser.erase(const Offset(10, 50), const Offset(10, 50), strokes);

    expect(strokes.length, 2);
    _expectXs(strokes[0], [20, 25, 40]);
    _expectXs(strokes[1], [60, 75, 100]);

    final result = eraser.finish();
    expect(result.removed.length, 1);
    expect(identical(result.removed.single, original), true);
    expect(result.added.length, 2);
    expect(identical(result.added[0], strokes[0]), true);
    expect(identical(result.added[1], strokes[1]), true);
  });

  test('Pieces take the place of the original in drawing order', () {
    final before = _stroke([const Offset(0, 10), const Offset(100, 10)]);
    final cut = _line();
    final after = _stroke([const Offset(0, 90), const Offset(100, 90)]);
    final strokes = [before, cut, after];
    final eraser = PartialEraser(5);

    eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes);
    expect(strokes.length, 4);
    expect(identical(strokes.first, before), true);
    expect(identical(strokes.last, after), true);
  });

  test('Pressure is interpolated at the cut ends', () {
    final strokes = [
      _stroke([const Offset(0, 50), const Offset(100, 50)], pressures: [0, 1]),
    ];
    final eraser = PartialEraser(5);

    eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes);
    expect(strokes.length, 2);
    // Pressure goes from 0 at x = 0 to 1 at x = 100, linearly.
    for (final piece in strokes) {
      for (final point in pointsOfStroke(piece)) {
        expect(point.pressure, closeTo(point.dx / 100, 1e-6));
      }
    }
  });

  test('Points that are not erased keep their positions', () {
    final strokes = [_line()];
    final eraser = PartialEraser(5);

    eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes);
    final right = pointsOfStroke(strokes[1]);
    expect(right[1].dx, closeTo(75, 1e-6));
    expect(right[1].dy, closeTo(50, 1e-6));
    expect(right.last.dx, closeTo(100, 1e-6));
    expect(right.last.dy, closeTo(50, 1e-6));
  });

  test('Pieces do not share options with the original', () {
    final original = _line();
    final strokes = [original];
    final eraser = PartialEraser(5);

    eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes);
    for (final piece in strokes) {
      expect(identical(piece.options, original.options), false);
      expect(identical(piece.options.start, original.options.start), false);
      expect(identical(piece.options.end, original.options.end), false);
      expect(piece.color, original.color);
      expect(piece.pressureEnabled, original.pressureEnabled);
      expect(piece.toolId, original.toolId);
      expect(piece.pageIndex, original.pageIndex);
    }

    strokes.first.options.size = 99;
    strokes.first.options.end.taperEnabled = true;
    expect(original.options.size, 10);
    expect(original.options.end.taperEnabled, false);
  });

  test('The filter decides which strokes can be erased', () {
    final pen = _line();
    final highlighter = _stroke([
      const Offset(0, 50),
      const Offset(100, 50),
    ], toolId: ToolId.highlighter);
    final strokes = [pen, highlighter];
    final eraser = PartialEraser(
      5,
      filter: (stroke) => stroke.toolId == ToolId.highlighter,
    );

    eraser.erase(const Offset(50, 50), const Offset(50, 50), strokes);
    expect(strokes.length, 3);
    expect(identical(strokes.first, pen), true);
    expect(strokes.last.toolId, ToolId.highlighter);
    expect(eraser.finish().removed.single, highlighter);
  });

  test('Circles are erased whole when the eraser touches the outline', () {
    final circle = CircleStroke(
      color: Stroke.defaultColor,
      pressureEnabled: true,
      options: _options(),
      pageIndex: 0,
      page: _page,
      toolId: ToolId.shapePen,
      center: const Offset(50, 50),
      radius: 20,
    );

    final untouched = <Stroke>[circle];
    PartialEraser(5)
        .erase(const Offset(50, 50), const Offset(50, 50), untouched);
    expect(untouched, <Stroke>[circle]);

    final touched = <Stroke>[circle];
    final eraser = PartialEraser(5);
    expect(
      eraser.erase(const Offset(70, 50), const Offset(70, 50), touched),
      true,
    );
    expect(touched, isEmpty);
    expect(eraser.finish().removed.single, circle);
  });

  test('Undo and redo put the strokes back in their order', () {
    final first = _stroke([const Offset(0, 10), const Offset(100, 10)]);
    final cut = _line();
    final short = _stroke([const Offset(45, 90), const Offset(55, 90)]);
    final last = _stroke([const Offset(0, 120), const Offset(100, 120)]);
    final page = [first, cut, short, last];
    final eraser = PartialEraser(5);

    // A drag from (50, 50) down to (50, 90) cuts [cut] and erases [short].
    eraser.erase(const Offset(50, 50), const Offset(50, 90), page);
    final cutPieces = [page[1], page[2]];
    expect(page.length, 4);
    expect(identical(page.first, first), true);
    expect(identical(page.last, last), true);

    final historic = eraser.toHistoric();
    expect(historic.indices, [1, 2]);
    expect(historic.counts, [2, 0]);

    _apply(historic, page);
    expect(page.length, 4);
    expect(identical(page[0], first), true);
    expect(identical(page[1], cut), true);
    expect(identical(page[2], short), true);
    expect(identical(page[3], last), true);

    _apply(historic.reverse(), page);
    expect(page.length, 4);
    expect(identical(page[0], first), true);
    expect(identical(page[1], cutPieces[0]), true);
    expect(identical(page[2], cutPieces[1]), true);
    expect(identical(page[3], last), true);

    // Undo again after a redo.
    _apply(historic.reverse().reverse(), page);
    expect(identical(page[1], cut), true);
    expect(identical(page[2], short), true);
  });

  test('Pieces survive a save and load', () {
    final strokes = [_line()];
    PartialEraser(5).erase(const Offset(50, 50), const Offset(50, 50), strokes);
    final piece = strokes.first;

    final loaded = Stroke.fromJson(
      piece.toJson(),
      fileVersion: EditorCoreInfo.sbnVersion,
      pageIndex: 0,
      page: _page,
    );

    final before = pointsOfStroke(piece);
    final after = pointsOfStroke(loaded);
    expect(after.length, before.length);
    for (int i = 0; i < before.length; i++) {
      expect(after[i].dx, closeTo(before[i].dx, 1e-3));
      expect(after[i].dy, closeTo(before[i].dy, 1e-3));
      expect(after[i].pressure, closeTo(before[i].pressure!, 1e-3));
    }
    expect(loaded.options.start.taperEnabled, false);
    expect(loaded.options.end.taperEnabled, false);
  });
}
