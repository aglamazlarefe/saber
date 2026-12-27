import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    setupMockPathProvider();
    FlavorConfig.setup();
    await FileManager.init();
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

  testWidgets('every note opens with a ballpoint pen of size 3', (
    tester,
  ) async {
    var state = await pumpEditor(tester, '/default-pen-a');
    expect(state.currentTool.toolId, ToolId.ballpointPen);
    expect((state.currentTool as Pen).options.size, 3);

    (state.currentTool as Pen).options.size = 12;
    stows.lastBallpointPenOptions.notifyListeners();
    state.currentTool = Highlighter.currentHighlighter;
    state.cancelAutosaveAndMarkSaved();

    state = await pumpEditor(tester, '/default-pen-b');
    expect(state.currentTool, Pen.currentPen);
    expect(state.currentTool.toolId, ToolId.ballpointPen);
    expect((state.currentTool as Pen).options.size, 3);
  });

  testWidgets('holding the pen still erases until it is lifted', (
    tester,
  ) async {
    final state = await pumpEditor(tester, '/hold-to-erase');
    final pen = state.currentTool;
    final center = tester.getCenter(find.byType(Editor));

    Future<TestGesture> press(Offset position) =>
        tester.startGesture(position, kind: PointerDeviceKind.stylus);

    // drawing is unaffected by a pause after moving
    var gesture = await press(center);
    for (var i = 0; i < 10; ++i) {
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump(EditorState.holdToEraseDelay * 2);
    expect(state.currentTool, pen);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 20));
    expect(state.coreInfo.pages.first.strokes, hasLength(1));

    // hold still, then wipe across the stroke
    gesture = await press(center + const Offset(50, 60));
    await tester.pump(EditorState.holdToEraseDelay);
    expect(state.currentTool, isA<Eraser>());
    for (var i = 0; i < 12; ++i) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 20));
    expect(state.currentTool, pen);
    expect(state.coreInfo.pages.first.strokes, isEmpty);

    // one undo brings the stroke back, and the held dot was never added
    state.undo();
    await tester.pump();
    expect(state.coreInfo.pages.first.strokes, hasLength(1));
    state.cancelAutosaveAndMarkSaved();
  });
}
