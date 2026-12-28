import 'package:flutter/gestures.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/pencil_shader.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/components/toolbar/editor_menu_button.dart';
import 'package:saber/components/toolbar/toolbar.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/editor/tape_tool.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/laser_pointer.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockPrinting();
  setupMockWindowManager();
  FlavorConfig.setup();

  setUpAll(PencilShader.init);

  setUp(() async {
    await FileManager.init();
    stows.eraserWholeStrokes.value = true;
    stows.eraserOnlyHighlighter.value = false;
    stows.editorFingerDrawing.value = true;
    stows.lastTapeThickness.value = 40;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Offset onScreen(EditorPage page, Offset position) =>
      page.renderBox!.localToGlobal(position);

  Future<void> setTool(WidgetTester tester, Tool tool) async {
    final toolbar = tester.widget<Toolbar>(find.byType(Toolbar));
    if (tool == Tool.textEditing) {
      toolbar.toggleTextEditing();
    } else {
      toolbar.setTool(tool);
    }
    await settle(tester);
  }

  /// Drags through [positions], which are in page coordinates.
  Future<void> drag(
    WidgetTester tester,
    EditorPage page,
    List<Offset> positions, {
    PointerDeviceKind kind = .stylus,
  }) async {
    final points = [for (final p in positions) onScreen(page, p)];
    final gesture = await tester.startGesture(points.first, kind: kind);
    for (var i = 1; i < points.length; i++) {
      for (var step = 1; step <= 4; step++) {
        await gesture.moveTo(Offset.lerp(points[i - 1], points[i], step / 4)!);
        await tester.pump(const Duration(milliseconds: 10));
      }
    }
    await gesture.up();
    await settle(tester);
  }

  /// Opens an empty note and draws a tape from (200, 300) to (600, 300).
  Future<(EditorState, EditorPage, TapeStroke)> pumpWithTape(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          localizationsDelegates: const [
            ...GlobalMaterialLocalizations.delegates,
            FlutterQuillLocalizations.delegate,
          ],
          home: Editor(),
        ),
      ),
    );
    await settle(tester);
    final state = tester.state<EditorState>(find.byType(Editor));
    addTearDown(state.cancelAutosaveAndMarkSaved);

    final page = state.coreInfo.pages.first;
    await setTool(tester, TapeTool.currentTape);
    // slightly crooked, so it snaps to horizontal
    await drag(tester, page, const [Offset(200, 300), Offset(600, 306)]);
    final tape = page.tapes.single;
    expect(tape.start.dx, closeTo(200, 1));
    expect(tape.end.dx, closeTo(600, 1));
    expect(tape.end.dy, tape.start.dy);
    expect(state.savingState.value, SavingState.waitingToSave);
    state.cancelAutosaveAndMarkSaved();
    return (state, page, tape);
  }

  testWidgets('a tap toggles the tape with any tool and any pointer', (
    tester,
  ) async {
    final (state, page, tape) = await pumpWithTape(tester);
    final lastChange = state.history.lastChange;

    for (final tool in [
      TapeTool.currentTape,
      Pen.currentPen,
      Eraser(),
      Select.currentSelect,
      LaserPointer.currentLaserPointer,
      Tool.textEditing,
    ]) {
      await setTool(tester, tool);
      for (final fingerDrawing in [true, false]) {
        stows.editorFingerDrawing.value = fingerDrawing;
        for (final kind in const [
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
        ]) {
          final revealed = tape.revealed;
          await tester.tapAt(
            onScreen(page, const Offset(400, 300)),
            kind: kind,
          );
          await settle(tester);

          final reason = '${tool.toolId}, $kind, $fingerDrawing';
          expect(tape.revealed, !revealed, reason: reason);
          expect(page.strokes, [tape], reason: reason);
          expect(page.laserStrokes, isEmpty, reason: reason);
          expect(page.textBoxes, isEmpty, reason: reason);
          expect(state.currentTool.toolId, tool.toolId, reason: reason);
        }
      }
    }

    expect(state.history.lastChange, same(lastChange));
    expect(state.savingState.value, SavingState.saved);
  });

  testWidgets('a pen stroke can start on a tape', (tester) async {
    final (state, page, tape) = await pumpWithTape(tester);
    await setTool(tester, Pen.currentPen);
    await drag(tester, page, const [
      Offset(400, 300),
      Offset(450, 400),
      Offset(400, 500),
    ]);

    expect(tape.revealed, isFalse);
    expect(page.strokes, hasLength(2));
    expect(page.strokes.last, tape);
    final ink = page.strokes.first.lowQualityPolygon;
    expect(
      ink.map((point) => point.dy).reduce((a, b) => a < b ? a : b),
      closeTo(300, 10),
      reason: 'The start of the stroke must not be lost',
    );
    state.cancelAutosaveAndMarkSaved();
  });

  testWidgets('holding the pen on a tape erases, and can be undone', (
    tester,
  ) async {
    final (state, page, tape) = await pumpWithTape(tester);
    await setTool(tester, Pen.currentPen);

    final start = onScreen(page, const Offset(400, 300));
    final gesture = await tester.startGesture(start, kind: .stylus);
    await tester.pump(
      EditorState.holdToEraseDelay + const Duration(milliseconds: 50),
    );
    expect(state.currentTool, isA<Eraser>());
    for (var i = 1; i <= 4; i++) {
      await gesture.moveTo(start + Offset(10.0 * i, 0));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await gesture.up();
    await settle(tester);

    expect(state.currentTool, isA<Pen>());
    expect(page.strokes, isEmpty);
    expect(tape.revealed, isFalse);

    state.undo();
    expect(page.strokes, [tape]);
    state.redo();
    expect(page.strokes, isEmpty);
    state.undo(); // erasing
    state.undo(); // drawing
    expect(page.strokes, isEmpty);
    state.redo();
    expect(page.strokes, [tape]);
    await settle(tester);
    state.cancelAutosaveAndMarkSaved();
  });

  testWidgets('a zoom that starts on a tape changes nothing', (tester) async {
    final (state, page, tape) = await pumpWithTape(tester);
    await setTool(tester, Pen.currentPen);

    final start = onScreen(page, const Offset(400, 300));
    final first = await tester.startGesture(start, pointer: 7);
    await tester.pump(const Duration(milliseconds: 5));
    final second = await tester.startGesture(
      start + const Offset(100, 150),
      pointer: 8,
    );
    for (var i = 1; i <= 4; i++) {
      await first.moveBy(const Offset(-10, 0));
      await second.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 5));
    }
    await first.up();
    await second.up();
    await settle(tester);

    expect(page.strokes, [tape], reason: 'The tape must not be undone');
    expect(tape.revealed, isFalse);
    // the zoom indicator hides after a while
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the lasso moves and deletes a tape', (tester) async {
    final (state, page, tape) = await pumpWithTape(tester);
    await setTool(tester, Select.currentSelect);
    await drag(tester, page, const [
      Offset(150, 250),
      Offset(650, 250),
      Offset(650, 350),
      Offset(150, 350),
    ]);
    expect(Select.currentSelect.selectResult.strokes, [tape]);

    final before = tape.start;
    await drag(tester, page, const [Offset(400, 300), Offset(400, 400)]);
    expect(tape.start.dx, closeTo(before.dx, 0.1));
    expect(tape.start.dy, closeTo(before.dy + 100, 0.1));
    expect(tape.revealed, isFalse);

    state.undo();
    expect(tape.start.dy, closeTo(before.dy, 0.1));
    state.redo();
    expect(tape.start.dy, closeTo(before.dy + 100, 0.1));
    await settle(tester);

    tester.widget<Toolbar>(find.byType(Toolbar)).deleteSelection();
    await settle(tester);
    expect(page.strokes, isEmpty);
    state.undo();
    expect(page.strokes, [tape]);
    await settle(tester);
    state.cancelAutosaveAndMarkSaved();
  });

  testWidgets('the menu covers and reveals all tapes', (tester) async {
    final (state, _, tape) = await pumpWithTape(tester);
    for (final (label, revealed) in [
      (t.editor.tape.revealAll, true),
      (t.editor.tape.coverAll, false),
    ]) {
      await tester.tap(find.byType(EditorMenuButton));
      await settle(tester);
      await tester.tap(find.text(label));
      await settle(tester);
      expect(tape.revealed, revealed);
    }
    expect(state.savingState.value, SavingState.saved);
  });
}
