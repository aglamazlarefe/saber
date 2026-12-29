import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_restorer.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/backup/restore_page.dart';

import '../utils/test_mock_channel_handlers.dart';
import 'backup_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  final store = FlashcardStore.instance;
  late BackupTestFolders folders;
  late BackupManager manager;

  setUp(() async {
    folders = BackupTestFolders()..writeNote('a.sbn2', [1]);
    await FileManager.init(
      documentsDirectory: folders.notes.path,
      shouldWatchRootDirectory: false,
    );
    store.resetForTest();
    manager = BackupManager(
      folder: folders.backups,
      remote: FakeRemoteStore(),
      quietPeriod: const Duration(milliseconds: 50),
    );
  });
  tearDown(() {
    debugAfterCopy = null;
    debugRunBackupsInIsolate = true;
    folders.delete();
  });

  Future<FlashcardDeck> addCard(String deckName, String front) =>
      store.updateByName(
        deckName,
        (deck) => deck.copyWith(
          cards: [
            ...deck.cards,
            Flashcard(
              id: newFlashcardId(),
              front: front,
              back: 'back',
              created: DateTime(2026),
            ),
          ],
        ),
      );

  String read(String id) =>
      File('${folders.notes.path}/${deckFilePath(id)}').readAsStringSync();

  List<String> deckFiles() => [
    for (final name in folders.noteFiles)
      if (deckIdOf(name) != null) name,
  ];

  Future<RestoreReport> restore() async {
    final contents = readBackup(folders.zipPath);
    final report = await BackupRestorer(manager)
        .restore(File(folders.zipPath), contents.notes, decks: contents.decks);
    return report!;
  }

  void deleteDecks() {
    Directory('${folders.notes.path}/$flashcardsFolder')
        .deleteSync(recursive: true);
    store.resetForTest();
  }

  const label = BackupRestorer.deckLabel;

  test('decks are in the backup, but are not counted as notes', () async {
    final deck = await addCard('Işık', 'soru');
    folders
      ..writeNote('${deckFilePath(deck.id)}.tmp', [1])
      ..writeNote('$flashcardsFolder/hidden.sbn2', [1])
      ..writeNote('folder/$flashcardsFolder/x.json', [1]);
    final result = await folders.createZip();
    expect(result.noteCount, 1);
    expect(result.isComplete, isTrue);
    expect(
      result.fingerprint,
      fingerprintNotes(folders.notes.path).fingerprint,
    );

    final contents = readBackup(folders.zipPath);
    expect(contents.notes.single.main, 'a.sbn2');
    expect(contents.decks.single.name, deckFilePath(deck.id));
  });

  test('a deleted deck is restored with its progress', () async {
    final deck = await addCard('Deck', 'a');
    final before = read(deck.id);
    await folders.createZip();
    deleteDecks();

    final report = await restore();
    expect(report.failed, isEmpty);
    expect(report.identical, ['a']);
    expect(report.restored, [label('Deck')]);
    expect(read(deck.id), before);
    expect(store.decks.single.cards.single.front, 'a');

    expect((await restore()).identical, ['a', label('Deck')]);
    expect(store.decks, hasLength(1));
  });

  test('a newer deck is kept, and the old one is added once', () async {
    final deck = await addCard('Deck', 'old');
    await folders.createZip();
    await addCard('Deck', 'new');
    final newer = read(deck.id);

    final report = await restore();
    expect(report.restored, isEmpty);
    expect(report.renamed.keys, [label('Deck')]);
    expect(read(deck.id), newer);
    expect(store.find(deck.id)!.cards, hasLength(2));
    expect(store.findByName('Deck (2)')!.cards.single.front, 'old');

    final files = deckFiles();
    expect(files, hasLength(2));
    final again = await restore();
    expect(again.identical, contains(label('Deck')));
    expect(deckFiles(), files);

    // Also after a restart
    store.resetForTest();
    await store.load();
    expect(store.decks.map((deck) => deck.name), ['Deck', 'Deck (2)']);
  });

  test('a deck with the same name but another ID gets a new name', () async {
    final deck = await addCard('Deck', 'old');
    await folders.createZip();
    deleteDecks();
    await addCard('Deck', 'new');

    await restore();
    expect(store.findByName('Deck')!.cards.single.front, 'new');
    expect(store.find(deck.id)!.name, 'Deck (2)');
  });

  test('a damaged deck is backed up and restored as it is', () async {
    folders.writeNote(deckFilePath('damaged'), utf8.encode('{"vers'));
    final result = await folders.createZip();
    expect(result.isComplete, isTrue);
    deleteDecks();

    await restore();
    expect(read('damaged'), '{"vers');
    expect(store.problems.single.fileName, 'damaged.json');

    // An intact deck is never replaced by a damaged one
    folders.writeNote(
      deckFilePath('damaged'),
      utf8.encode('{"version":1,"name":"Good","cards":[]}'),
    );
    store.resetForTest();
    await restore();
    expect(store.find('damaged')!.name, 'Good');
    expect(deckFiles(), hasLength(2));
  });

  test('a changed deck makes a new backup necessary', () async {
    await addCard('Deck', 'a');
    expect(await manager.backUp(folders.settings()), BackupRunResult.created);
    expect(await manager.backUp(folders.settings()), BackupRunResult.unchanged);
    await addCard('Deck', 'b');
    expect(await manager.backUp(folders.settings()), BackupRunResult.created);
  });

  test('a deck which keeps changing makes the backup incomplete', () async {
    final deck = await addCard('Deck', 'a');
    final name = deckFilePath(deck.id);
    var length = 100;
    debugAfterCopy = (copied) {
      if (copied == name) folders.writeNote(name, List.filled(++length, 1));
    };
    final result = await folders.createZip();
    expect(result.noteCount, 1);
    expect(result.failedNotes, [name]);
  });

  test('entries that only look like decks are ignored', () async {
    folders.writeForeignZip({
      'a.sbn2': [1],
      '$flashcardsFolder/evil.sbn2': [1],
      '$flashcardsFolder/sub/x.json': [1],
      '$flashcardsFolder/X Y.json': [1],
      'folder/$flashcardsFolder/x.json': [1],
    });
    final contents = readBackup(folders.zipPath);
    expect(contents.decks, isEmpty);
    expect(contents.notes.single.main, 'a.sbn2');
  });

  testWidgets('the restore page offers the decks', (tester) async {
    debugRunBackupsInIsolate = false;
    await tester.runAsync(() async {
      await addCard('Deck', 'a');
      await folders.createZip();
    });
    deleteDecks();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: RestorePage(
            manager: manager,
            zip: File(folders.zipPath),
            contents: readBackup(folders.zipPath),
          ),
        ),
      ),
    );
    expect(find.text(t.flashcards.title), findsOneWidget);
    // Only the deck
    await tester.tap(find.text(t.backup.restore.selectAll));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(
      find.textContaining(t.backup.restore.restored(n: 1)),
      findsOneWidget,
    );
    expect(store.decks.single.name, 'Deck');
  });
}
