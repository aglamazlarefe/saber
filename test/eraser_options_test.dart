import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  setUp(() async {
    await FileManager.init();
    stows.lastEraserSize.value = 10;
    stows.eraserWholeStrokes.value = true;
    stows.eraserOnlyHighlighter.value = false;
  });

  Future<EditorState> pumpEditor(WidgetTester tester, String path) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Editor(key: ValueKey(path), path: path),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state<EditorState>(find.byType(Editor));
    addTearDown(state.cancelAutosaveAndMarkSaved);
    return state;
  }

  /// Drags in a few large steps, like a fast swipe.
  Future<void> drag(WidgetTester tester, Offset from, Offset to) async {
    final gesture = await tester.startGesture(from, kind: .stylus);
    for (var i = 1; i <= 4; ++i) {
      await gesture.moveTo(Offset.lerp(from, to, i / 4)!);
      await tester.pump(const Duration(milliseconds: 10));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets('part of a stroke is erased and undone', (tester) async {
    final state = await pumpEditor(tester, '/partial-erase');
    List<Stroke> strokes() => state.coreInfo.pages.first.strokes;
    final center = tester.getCenter(find.byType(Editor));
    const right = Offset(100, 0);
    const down = Offset(0, 70);

    await drag(tester, center - right, center + right);
    final original = strokes().single;

    stows.eraserWholeStrokes.value = false;
    state.currentTool = Eraser();
    await drag(tester, center - down, center + down);
    expect(strokes(), hasLength(2));
    expect(strokes(), isNot(contains(original)));

    state.undo();
    await tester.pump();
    expect(strokes(), [original]);
    state.redo();
    await tester.pump();
    expect(strokes(), hasLength(2));
    state.undo();
    await tester.pump();

    // a fast swipe also erases whole strokes that it passes over
    stows.eraserWholeStrokes.value = true;
    await drag(tester, center - down * 1.1, center + down);
    expect(strokes(), isEmpty);
    state.cancelAutosaveAndMarkSaved();
  });

  testWidgets('only highlighter strokes are erased', (tester) async {
    final state = await pumpEditor(tester, '/erase-highlighter');
    List<Stroke> strokes() => state.coreInfo.pages.first.strokes;
    final center = tester.getCenter(find.byType(Editor));
    const right = Offset(100, 0);
    const down = Offset(0, 70);

    await drag(tester, center - right, center + right);
    state.currentTool = Highlighter.currentHighlighter;
    await drag(tester, center - right, center + right);
    expect(strokes(), hasLength(2));

    stows.eraserOnlyHighlighter.value = true;
    state.currentTool = Eraser();
    await drag(tester, center - down, center + down);
    expect(strokes().single.toolId, Pen.currentPen.toolId);

    state.clearStrokes();
    await tester.pump();
    expect(strokes(), isEmpty);
    state.undo();
    await tester.pump();
    expect(strokes(), hasLength(1));
    state.cancelAutosaveAndMarkSaved();
  });
}
