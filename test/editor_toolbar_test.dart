import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/pencil_shader.dart';
import 'package:saber/components/theming/dynamic_material_app.dart';
import 'package:saber/components/toolbar/editor_menu_button.dart';
import 'package:saber/components/toolbar/tool_card.dart';
import 'package:saber/components/toolbar/tool_slots.dart';
import 'package:saber/components/toolbar/toolbar.dart';
import 'package:saber/data/editor/recent_colors.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/laser_pointer.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockPrinting();
  setupMockWindowManager();
  FlavorConfig.setup();

  setUp(() async {
    await Future.wait([FileManager.init(), PencilShader.init()]);
    stows.editorToolbarAlignment.value =
        stows.editorToolbarAlignment.defaultValue;
    stows.lastEraserSize.value = stows.lastEraserSize.defaultValue;
    stows.pinnedColors.value = [];
  });

  Future<EditorState> pumpEditor(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      TranslationProvider(child: MaterialApp(home: Editor())),
    );
    await tester.pumpAndSettle();
    final state = tester.state<EditorState>(find.byType(Editor));
    addTearDown(state.cancelAutosaveAndMarkSaved);
    return state;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder key(String key) => find.byKey(ValueKey(key));
  final card = find.byType(ToolCard);

  testWidgets('the tools are in a column on the left', (tester) async {
    expect(stows.editorToolbarAlignment.defaultValue, AxisDirection.left);
    await pumpEditor(tester);

    final centers = [
      for (final tooltip in [
        t.editor.toolbar.undo,
        t.editor.toolbar.redo,
        Pen.currentPen.name,
        t.editor.pens.pencil,
        t.editor.pens.highlighter,
        t.editor.toolbar.toggleEraser,
        t.editor.toolbar.select,
        t.editor.toolbar.text,
        t.editor.pens.shapePen,
        t.editor.toolbar.photo,
      ])
        tester.getCenter(find.byTooltip(tooltip)),
    ];
    expect(centers.map((center) => center.dx).toSet(), hasLength(1));
    expect(centers.first.dx, lessThan(60));
    for (var i = 1; i < centers.length; ++i) {
      expect(centers[i].dy, greaterThan(centers[i - 1].dy));
    }
  });

  testWidgets('a second tap opens the card', (tester) async {
    final state = await pumpEditor(tester);
    final pencil = find.byTooltip(t.editor.pens.pencil);

    await tap(tester, pencil);
    expect(state.currentTool.toolId, ToolId.pencil);
    expect(card, findsNothing);

    await tap(tester, pencil);
    expect(card, findsOneWidget);

    // tapping outside closes it
    await tester.tapAt(const Offset(1200, 700));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    expect(card, findsNothing);

    // so does starting to draw
    await tap(tester, pencil);
    final strokes = state.coreInfo.pages.first.strokes.length;
    await tester.timedDragFrom(
      const Offset(700, 400),
      const Offset(50, 0),
      const Duration(milliseconds: 100),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(state.coreInfo.pages.first.strokes, hasLength(strokes + 1));
    state.cancelAutosaveAndMarkSaved();
  });

  testWidgets('thickness and color slots change the pen', (tester) async {
    final state = await pumpEditor(tester);
    final pen = state.currentTool as Pen;
    expect(pen.options.size, 3);

    await tap(tester, key('thickness-2'));
    expect(pen.options.size, 10);
    expect(card, findsNothing);
    await tap(tester, key('thickness-2'));
    expect(card, findsOneWidget);
    await tester.tapAt(const Offset(1200, 700));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();

    await tap(tester, key('color-1'));
    final red = Colors.red.toARGB32();
    expect(pen.color.toARGB32(), red);
    expect(state.coreInfo.colors.colorOf(.ballpointPen).toARGB32(), red);
    expect(state.coreInfo.colors.recent.positioned, ['$red']);
    expect(card, findsNothing);
    // the dot stays where it was, so tapping it again opens the card
    await tap(tester, key('color-1'));
    expect(card, findsOneWidget);
    state.cancelAutosaveAndMarkSaved();
  });

  testWidgets('the eraser size is remembered', (tester) async {
    final state = await pumpEditor(tester);
    final eraser = find.byTooltip(t.editor.toolbar.toggleEraser);

    await tap(tester, eraser);
    expect((state.currentTool as Eraser).size, 10);

    await tap(tester, key('eraser-size-2'));
    expect(stows.lastEraserSize.value, 25);
    expect((state.currentTool as Eraser).size, 25);
    expect(Eraser().size, 25);
    expect(Eraser(size: 3).size, 3);

    // a second tap on the eraser opens its card instead of leaving it
    await tap(tester, eraser);
    expect(state.currentTool, isA<Eraser>());
    expect(card, findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('the lasso card has no dead buttons', (tester) async {
    await pumpEditor(tester);
    final lasso = find.byTooltip(t.editor.toolbar.select);
    await tap(tester, lasso);
    await tap(tester, lasso);
    expect(find.text(t.editor.selectionBar.hint), findsOneWidget);
    expect(find.byTooltip(t.editor.selectionBar.delete), findsNothing);
  });

  testWidgets('the menu holds the less used actions', (tester) async {
    final state = await pumpEditor(tester);
    await tap(tester, find.byType(EditorMenuButton));
    for (final label in [
      t.editor.pens.laserPointer,
      t.editor.toolbar.toggleFingerDrawing,
      t.editor.toolbar.export,
      t.editor.toolbar.fullscreen,
      t.editor.menu.pageOptions,
    ]) {
      expect(find.text(label), findsOneWidget);
    }

    await tap(tester, find.text(t.editor.pens.laserPointer));
    expect(state.currentTool, LaserPointer.currentLaserPointer);
  });

  testWidgets('the menu moves into the toolbar in fullscreen', (tester) async {
    await pumpEditor(tester);
    DynamicMaterialApp.setFullscreen(true, updateSystem: false);
    addTearDown(
      () => DynamicMaterialApp.setFullscreen(false, updateSystem: false),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Toolbar),
        matching: find.byType(EditorMenuButton),
      ),
      findsOneWidget,
    );
  });

  for (final size in const [Size(1280, 800), Size(800, 1280), Size(360, 740)]) {
    for (final alignment in AxisDirection.values) {
      testWidgets('nothing overflows at $size, ${alignment.name}', (
        tester,
      ) async {
        stows.editorToolbarAlignment.value = alignment;
        await pumpEditor(tester, size: size);

        // overflows fail the test by themselves
        for (final name in [
          'pen',
          'highlighter',
          'eraser',
          'select',
          'shape',
        ]) {
          final tool = key('tool-$name');
          await tap(tester, tool);
          if (card.evaluate().isEmpty) await tap(tester, tool);

          final rect = tester.getRect(card);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
          expect(rect.bottom, lessThanOrEqualTo(size.height));

          await tap(tester, tool);
          expect(card, findsNothing);
        }
      });
    }
  }

  group('colorSlots', () {
    List<int> argb(RecentColors recent, [Color? current]) => [
      for (final color in colorSlots(recent, current)) color.toARGB32(),
    ];
    final black = Colors.black.toARGB32();
    final red = Colors.red.toARGB32();
    final blue = Colors.blue.toARGB32();
    const green = Color(0xFF00AA00);

    test('black, red and blue at first', () {
      expect(argb(RecentColors()), [black, red, blue]);
    });

    test('recent and current colors take unused slots', () {
      final recent = RecentColors()..save(green);
      expect(argb(recent), [green.toARGB32(), red, blue]);
      recent.save(Colors.blue);
      expect(argb(recent, Colors.blue), [green.toARGB32(), red, blue]);

      const yellow = Color(0x64FFFF00);
      expect(argb(recent, yellow), [green.toARGB32(), 0xFFFFFF00, blue]);
    });
  });

  test('sizeSlots always shows the current size', () {
    expect(sizeSlots([3, 5, 10], 5), [3, 5, 10]);
    expect(sizeSlots([3, 5, 10], 8), [3, 5, 8]);
    expect(sizeSlots([3, 5, 10], 1), [1, 5, 10]);
  });
}
