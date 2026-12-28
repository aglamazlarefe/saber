import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_exporter.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/select.dart';
import 'package:sbn/has_size.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

const _page = HasSize(EditorPage.defaultSize);
const _green = Color(0xFFA5D6A7);

/// A horizontal tape covering x: 200..600, y: 280..320.
TapeStroke _tape() => TapeStroke(
  color: _green,
  pageIndex: 0,
  page: _page,
  start: const Offset(200, 300),
  end: const Offset(600, 300),
  thickness: 40,
);

/// A horizontal line at [y], from [x1] to [x2].
Stroke _ink({
  double x1 = 300,
  double x2 = 500,
  double y = 300,
  ToolId toolId = .ballpointPen,
}) {
  final stroke = Stroke(
    color: Colors.black,
    pressureEnabled: false,
    options: StrokeOptions(size: 5, isComplete: true),
    pageIndex: 0,
    page: _page,
    toolId: toolId,
  );
  for (var x = x1; x <= x2; x += 10) stroke.addPoint(Offset(x, y));
  return stroke;
}

EditorCoreInfo _note(List<EditorPage> pages) =>
    EditorCoreInfo(filePath: '/tape')..pages = pages;

Future<EditorCoreInfo> _load(List<int> bson) =>
    EditorCoreInfo.loadFromFileContents(
      bsonBytes: Uint8List.fromList(bson),
      path: '/tape',
      onlyFirstPage: false,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();
  setUpAll(FileManager.init);

  setUp(() {
    stows.eraserWholeStrokes.value = true;
    stows.eraserOnlyHighlighter.value = false;
  });

  test('ToolId indices are stable and tape is above everything', () {
    expect(ToolId.values.map((toolId) => toolId.id), [
      'Highlighter',
      'fountainPen',
      'ballpointPen',
      'Pencil',
      'ShapePen',
      'Eraser',
      'Select',
      'TextEditingTool',
      'LaserPointer',
      'brushPen',
      'feltTipPen',
      'tape',
    ]);
    for (final toolId in ToolId.values) {
      if (toolId == .tape) continue;
      expect(ToolId.tape.id.compareTo(toolId.id), greaterThan(0));
    }

    final page = EditorPage()
      ..insertStroke(_tape())
      ..insertStroke(_ink())
      ..insertStroke(_ink(toolId: .highlighter))
      ..insertStroke(_ink(toolId: .fountainPen));
    expect(page.strokes.last, isA<TapeStroke>());
  });

  group('File format', () {
    test('a note without new data is written as before', () {
      final ink = _ink();
      final note = _note([
        EditorPage(strokes: [ink]),
        EditorPage(),
      ]);
      final (bson, _) = note.saveToBinary(currentPageIndex: 0);

      final expected = BsonCodec.serialize({
        'v': 19,
        'ni': 0,
        'b': null,
        'p': note.backgroundPattern.name,
        'l': note.lineHeight,
        'lt': note.lineThickness,
        'z': [
          {
            'w': 1000.0,
            'h': 1400.0,
            's': [ink.toJson()],
          },
          {'w': 1000.0, 'h': 1400.0},
        ],
        'c': 0,
      });
      expect(bson, expected.byteList);
    });

    test('tapes are saved apart from the ink, and loaded covered', () async {
      final tape = _tape()..revealed = true;
      final note = _note([
        EditorPage(),
        EditorPage(strokes: [_ink(), tape]),
      ]);
      final (json, _) = note.toJson();
      final pageJson = (json['z'] as List)[1] as Map;
      expect(pageJson['s'], hasLength(1));
      expect(pageJson['tp'], hasLength(1));

      final (bson, _) = note.saveToBinary(currentPageIndex: 0);
      final loaded = await _load(bson);
      expect(loaded.readOnly, isFalse);
      expect(loaded.pages[1].strokes, hasLength(2));
      expect(loaded.pages[1].strokes.last, isA<TapeStroke>());
      final loadedTape = loaded.pages[1].tapes.single;
      expect(loadedTape.toJson(), tape.toJson());
      expect(loadedTape.pageIndex, 1);
      expect(loadedTape.revealed, isFalse);
    });

    test('a page with only a tape has no ink key and is not empty', () {
      final page = EditorPage(strokes: [_tape()]);
      final (json, _) = _note([page]).toJson();
      expect((json['z'] as List).single, isNot(contains('s')));
      expect(page.isEmpty, isFalse);
    });

    test('odd values still open', () async {
      for (final odd in [
        'nonsense',
        5,
        {'x': 1},
        [
          'nonsense',
          {'x1': 1},
          {'x1': 'a', 'y1': 1, 'x2': 2, 'y2': 3},
          {'x1': 0, 'y1': 0, 'x2': 0, 'y2': 0},
        ],
      ]) {
        final (json, _) = _note([
          EditorPage(strokes: [_ink()]),
        ]).toJson();
        ((json['z'] as List).single as Map)['tp'] = odd;
        final loaded = await _load(BsonCodec.serialize(json).byteList);
        expect(loaded.readOnly, isFalse);
        expect(loaded.pages.first.strokes, hasLength(1));
      }

      final tape = TapeStroke.parseList([
        {'x1': 0, 'y1': 0, 'x2': 100, 'y2': 0, 'w': 1e9, 'c': 'red', 'new': 1},
      ], page: _page).single;
      expect(tape.thickness, TapeStroke.maxThickness);
      expect(tape.color, TapeStroke.defaultColor);
    });
  });

  test('a diagonal tape contains the points along it', () {
    final tape = TapeStroke(
      color: const Color(0x10A5D6A7),
      pageIndex: 0,
      page: _page,
      start: const Offset(100, 100),
      end: const Offset(400, 400),
      thickness: 40,
    );
    expect(tape.color.a, 1);
    expect(tape.contains(const Offset(250, 250)), isTrue);
    expect(tape.contains(const Offset(250, 270)), isTrue);
    expect(tape.contains(const Offset(250, 300)), isFalse);
    expect(tape.contains(const Offset(420, 420)), isFalse);

    tape.shift(const Offset(0, 500));
    expect(tape.contains(const Offset(250, 250)), isFalse);
    expect(tape.contains(const Offset(250, 750)), isTrue);
  });

  group('Eraser', () {
    for (final wholeStrokes in [true, false]) {
      test('removes the tape but not what it hides '
          '(whole strokes: $wholeStrokes)', () {
        stows.eraserWholeStrokes.value = wholeStrokes;
        final ink = _ink();
        final tape = _tape();
        final strokes = <Stroke>[ink, tape];

        final eraser = Eraser(size: 10)
          ..erase(const Offset(400, 100), const Offset(400, 200), strokes);
        expect(strokes, [ink, tape]);
        eraser
          ..erase(const Offset(400, 200), const Offset(400, 300), strokes)
          ..erase(const Offset(400, 300), const Offset(400, 500), strokes);
        expect(strokes, [ink]);

        final change = eraser.finish();
        expect(
          switch (change) {
            HistoricDelete(:final strokes) => strokes,
            HistoricReplace(:final removed) => removed,
            _ => null,
          },
          [tape],
        );

        // the next drag can erase the ink
        eraser.erase(const Offset(400, 200), const Offset(400, 400), strokes);
        expect(strokes, isNot(contains(ink)));
      });
    }

    test('the highlighter-only eraser leaves covered content alone', () {
      stows.eraserOnlyHighlighter.value = true;
      final highlighter = _ink(toolId: .highlighter);
      final tape = _tape();
      final strokes = <Stroke>[highlighter, tape];
      final eraser = Eraser(size: 10)
        ..erase(const Offset(400, 290), const Offset(400, 310), strokes);
      expect(strokes, [highlighter, tape]);

      tape.revealed = true;
      eraser.erase(const Offset(400, 290), const Offset(400, 310), strokes);
      expect(strokes, [tape]);
      eraser.finish();
    });
  });

  group('Lasso', () {
    List<Stroke> select(List<Stroke> strokes) {
      final select = Select.currentSelect
        ..onDragStart(const Offset(100, 200), 0)
        ..onDragUpdate(const Offset(700, 200))
        ..onDragUpdate(const Offset(700, 500))
        ..onDragUpdate(const Offset(100, 500))
        ..onDragEnd(strokes, const []);
      addTearDown(select.unselect);
      return select.selectResult.strokes;
    }

    test('does not take along hidden ink with a tape alone', () {
      final ink = _ink();
      final tape = _tape();
      expect(select([ink, tape]), [tape]);

      tape.revealed = true;
      expect(select([ink, tape]), [ink, tape]);
    });

    test('takes everything if there is also visible ink', () {
      final strokes = [_ink(), _ink(y: 450), _tape()];
      expect(select(strokes), strokes);
    });
  });

  testWidgets('exports are covered, above ink added later', (tester) async {
    final page = EditorPage(strokes: [_tape()..revealed = true])
      // not sorted, like duplicated strokes
      ..strokes.add(_ink())
      ..strokes.add(_ink(toolId: .highlighter));

    final color = await tester.runAsync(() async {
      final image = await EditorExporter.screenshotPage(
        coreInfo: _note([page]),
        pageIndex: 0,
        rasterizeAllStrokes: true,
        pixelRatio: 1,
      );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final offset = (300 * image.width + 400) * 4;
      image.dispose();
      return Color.fromARGB(
        bytes!.getUint8(offset + 3),
        bytes.getUint8(offset),
        bytes.getUint8(offset + 1),
        bytes.getUint8(offset + 2),
      );
    });
    expect(color, _green);
  });
}
