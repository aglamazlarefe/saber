import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_canvas_painter.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/page.dart';
import 'package:sbn/has_size.dart';
import 'package:sbn/tool_id.dart';

Stroke makeStroke() {
  final stroke = Stroke(
    color: Stroke.defaultColor,
    pressureEnabled: false,
    options: StrokeOptions(size: 3, isComplete: false),
    pageIndex: 0,
    page: const HasSize(Size(1000, 1400)),
    toolId: ToolId.ballpointPen,
  );
  stroke.addPoint(const Offset(10, 10));
  stroke.addPoint(const Offset(20, 12));
  return stroke;
}

CanvasPainter finishedLayer({
  required EditorPage page,
  required List<Stroke> strokes,
  bool liveStrokeInProgress = false,
}) => CanvasPainter(
  strokes: strokes,
  strokesSnapshot: List.of(strokes),
  laserStrokes: const [],
  liveStrokeInProgress: liveStrokeInProgress,
  currentSelection: null,
  primaryColor: Colors.blue,
  page: page,
  currentScale: 1,
);

CanvasLivePainter liveLayer({
  required EditorPage page,
  Stroke? currentStroke,
}) => CanvasLivePainter(
  currentStroke: currentStroke,
  currentSelection: null,
  primaryColor: Colors.blue,
  page: page,
  showPageIndicator: false,
  pageIndex: 0,
  totalPages: 1,
  currentScale: 1,
  defaultTextStyle: const TextStyle(),
);

void main() {
  group('finished layer', () {
    test('a pen move does not repaint it', () {
      final page = EditorPage(size: const Size(1000, 1400));
      final strokes = <Stroke>[makeStroke()];
      final before = finishedLayer(
        page: page,
        strokes: strokes,
        liveStrokeInProgress: true,
      );
      // Same list, same strokes, still drawing: only the live layer changes
      final after = finishedLayer(
        page: page,
        strokes: strokes,
        liveStrokeInProgress: true,
      );
      expect(after.shouldRepaint(before), isFalse);
    });

    test('a finished stroke appears in it at pen-up', () {
      final page = EditorPage(size: const Size(1000, 1400));
      final strokes = <Stroke>[];
      final before = finishedLayer(
        page: page,
        strokes: strokes,
        liveStrokeInProgress: true,
      );
      strokes.add(makeStroke());
      final after = finishedLayer(page: page, strokes: strokes);
      expect(after.shouldRepaint(before), isTrue);
    });

    test('an undo that removes a stroke repaints it', () {
      final page = EditorPage(size: const Size(1000, 1400));
      final strokes = <Stroke>[makeStroke()];
      final before = finishedLayer(page: page, strokes: strokes);
      strokes.clear();
      final after = finishedLayer(page: page, strokes: strokes);
      expect(after.shouldRepaint(before), isTrue);
    });
  });

  group('live layer', () {
    test('repaints while a stroke is being written', () {
      final page = EditorPage(size: const Size(1000, 1400));
      final stroke = makeStroke();
      expect(
        liveLayer(
          page: page,
          currentStroke: stroke,
        ).shouldRepaint(liveLayer(page: page, currentStroke: stroke)),
        isTrue,
      );
    });

    test('stops repainting once no stroke is in progress', () {
      final page = EditorPage(size: const Size(1000, 1400));
      expect(
        liveLayer(page: page).shouldRepaint(liveLayer(page: page)),
        isFalse,
      );
    });
  });

  group('redraw notifiers', () {
    test('redrawLiveStroke notifies only the live listenable', () {
      final page = EditorPage(size: const Size(1000, 1400));
      var pageCalls = 0;
      var liveCalls = 0;
      page.addListener(() => pageCalls++);
      page.liveStrokeListenable.addListener(() => liveCalls++);

      page.redrawLiveStroke();
      expect(pageCalls, 0);
      expect(liveCalls, 1);

      page.redrawStrokes();
      expect(pageCalls, 1);
      expect(liveCalls, 1);
      page.dispose();
    });
  });
}
