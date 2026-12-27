import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/components/canvas/text_box/text_box_controller.dart';
import 'package:saber/components/canvas/text_box/text_box_controls.dart';
import 'package:saber/components/canvas/text_box/text_box_layer.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  group('Editor text boxes', () {
    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      setupMockPathProvider();
      setupMockPrinting();
      setupMockWindowManager();

      FlavorConfig.setup();
      await FileManager.init();
      stows.lastTool.value = .fountainPen;
      TextBoxController.lastStyle = TextBoxController.defaultStyle;
    });

    final field = find.descendant(
      of: find.byType(TextBoxLayer),
      matching: find.byType(TextField),
    );

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; ++i) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<EditorState> openEditor(WidgetTester tester) async {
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
      return state;
    }

    Future<void> toggleTextTool(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.text_fields));
      await settle(tester);
    }

    Future<void> tapPage(
      WidgetTester tester,
      EditorState state,
      Offset position,
    ) async {
      await tester.tapAt(
        state.coreInfo.pages.first.renderBox!.localToGlobal(position),
      );
      await settle(tester);
    }

    testWidgets('tap, type, undo and redo', (tester) async {
      final state = await openEditor(tester);
      await toggleTextTool(tester);
      final page = state.coreInfo.pages.first;
      expect(page.quill.focusNode.hasFocus, isFalse);

      await tapPage(tester, state, const Offset(300, 250));
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);

      await tester.enterText(field, 'Mer');
      await tester.enterText(field, 'Merhaba');
      await settle(tester);
      expect(page.textBoxes.single.text, 'Merhaba');
      expect(state.coreInfo.pages, hasLength(2));
      // the text is in the note even while still typing
      final (json, _) = state.coreInfo.toJson();
      expect((json['z'] as List).first['tb'], hasLength(1));
      expect(
        tester
            .widget<SaveIndicator>(find.byType(SaveIndicator))
            .savingState
            .value,
        SavingState.waitingToSave,
      );

      await tapPage(tester, state, const Offset(100, 120));
      expect(field, findsNothing);
      expect(find.text('Merhaba'), findsOneWidget);

      state.undo();
      await settle(tester);
      expect(page.textBoxes, isEmpty);
      state.redo();
      await settle(tester);
      expect(page.textBoxes.single.text, 'Merhaba');

      state.cancelAutosaveAndMarkSaved();
    });

    testWidgets('a box left empty disappears', (tester) async {
      final state = await openEditor(tester);
      await toggleTextTool(tester);
      final page = state.coreInfo.pages.first;

      await tapPage(tester, state, const Offset(300, 250));
      expect(page.textBoxes, hasLength(1));
      await tapPage(tester, state, const Offset(100, 120));

      expect(page.textBoxes, isEmpty);
      expect(field, findsNothing);
      expect(state.history.canUndo, isFalse);
    });

    testWidgets('undo while typing, then switch tools', (tester) async {
      final state = await openEditor(tester);
      await toggleTextTool(tester);
      final page = state.coreInfo.pages.first;

      await tapPage(tester, state, const Offset(300, 250));
      await tester.enterText(field, 'abc');
      await settle(tester);
      state.undo();
      await settle(tester);
      expect(page.textBoxes, isEmpty);
      expect(field, findsNothing);

      await tapPage(tester, state, const Offset(300, 250));
      await tester.enterText(field, 'def');
      await toggleTextTool(tester);
      expect(field, findsNothing);
      expect(page.textBoxes.single.text, 'def');
      // outside the text tool, a tap doesn't edit
      await tapPage(tester, state, const Offset(320, 250));
      expect(field, findsNothing);

      state.cancelAutosaveAndMarkSaved();
    });

    testWidgets('move, restyle and delete', (tester) async {
      final state = await openEditor(tester);
      await toggleTextTool(tester);
      final page = state.coreInfo.pages.first;
      await tapPage(tester, state, const Offset(300, 250));
      await tester.enterText(field, 'abc');
      await settle(tester);

      final before = page.textBoxes.single.position;
      final origin = page.renderBox!.localToGlobal(Offset.zero);
      final scale =
          page.renderBox!.localToGlobal(const Offset(1, 0)).dx - origin.dx;
      await tester.drag(
        find.byKey(TextBoxControls.moveKey),
        const Offset(40, 40),
      );
      await settle(tester);
      final after = page.textBoxes.single.position;
      expect(after.dx, closeTo(before.dx + 40 / scale, 1));
      expect(after.dy, closeTo(before.dy + 40 / scale, 1));
      expect(page.renderBox!.localToGlobal(Offset.zero), origin);
      expect(page.strokes, isEmpty);

      await tester.tap(find.byKey(TextBoxControls.boldKey));
      await settle(tester);
      expect(page.textBoxes.single.bold, isTrue);
      expect(field, findsOneWidget);

      await tester.tap(find.byKey(TextBoxControls.deleteKey));
      await settle(tester);
      expect(page.textBoxes, isEmpty);

      state.undo(); // delete
      await settle(tester);
      expect(page.textBoxes.single.bold, isTrue);
      state.undo(); // bold
      await settle(tester);
      expect(page.textBoxes.single.bold, isFalse);
      state.undo(); // move
      await settle(tester);
      expect(page.textBoxes.single.position, before);

      state.clearPage(0);
      await settle(tester);
      expect(page.textBoxes, isEmpty);
      state.undo();
      await settle(tester);
      expect(state.coreInfo.pages.first.textBoxes.single.text, 'abc');

      state.cancelAutosaveAndMarkSaved();
    });

    testWidgets('text from older notes stays editable', (tester) async {
      final state = await openEditor(tester);
      final page = state.coreInfo.pages.first;
      page.quill.controller.replaceText(
        0,
        0,
        'Old text',
        const TextSelection.collapsed(offset: 8),
      );
      await settle(tester);
      await toggleTextTool(tester);
      expect(page.quill.focusNode.hasFocus, isTrue);

      await tapPage(tester, state, const Offset(300, 60));
      expect(page.textBoxes, isEmpty);
      expect(page.quill.focusNode.hasFocus, isTrue);

      await tapPage(tester, state, const Offset(500, 200));
      expect(page.textBoxes, hasLength(1));
      expect(page.quill.focusNode.hasFocus, isFalse);
      expect(page.quill.controller.document.toPlainText(), 'Old text\n');

      // Quill delays scrolling to its cursor with a timer
      await tester.pump(const Duration(seconds: 1));
      state.cancelAutosaveAndMarkSaved();
    });
  });
}
