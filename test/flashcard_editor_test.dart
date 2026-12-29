import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/toolbar/editor_menu_button.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/flashcards/flashcard_dialog.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const path = '/flashcard-note';
  late Directory dir;

  setUpAll(() async {
    setupMockPathProvider();
    setupMockWindowManager();
    FlavorConfig.setup();
    dir = await Directory.systemTemp.createTemp('flashcard_editor_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
  });
  tearDownAll(() => dir.delete(recursive: true));
  tearDown(OpenNotes.instance.clearForTest);

  testWidgets('a card is added from the menu of an open note', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    FlashcardStore.instance.resetForTest();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Editor(path: path),
        ),
      ),
    );
    await settle();

    await tester.tap(find.byType(EditorMenuButton));
    await settle();
    await tester.tap(find.text(t.flashcards.addFromNote));
    await settle();
    final fields = find.descendant(
      of: find.byType(FlashcardDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'Soru');
    await tester.enterText(fields.at(1), 'Cevap');
    await tester.enterText(fields.at(2), 'Editör destesi');
    await tester.tap(find.text(t.flashcards.save));
    await settle();

    final deck = FlashcardStore.instance.findByName('Editör destesi')!;
    final card = deck.cards.single;
    expect(card.front, 'Soru');
    expect(card.notePath, path);
    expect(card.pageIndex, 0);
    expect(card.isFromClaude, isFalse);
    expect(find.text(t.flashcards.cardAdded(deck: deck.name)), findsOneWidget);

    tester.state<EditorState>(find.byType(Editor)).cancelAutosaveAndMarkSaved();
    await tester.pump(const Duration(seconds: 6));
  });
}
