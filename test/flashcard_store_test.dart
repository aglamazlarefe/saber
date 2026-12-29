import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/flavor_config.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  final store = FlashcardStore.instance;
  final now = DateTime(2026, 12, 29, 10);
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('flashcard_store_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    store.resetForTest();
  });
  tearDown(() => dir.delete(recursive: true));

  File file(String id) => File('${dir.path}/${deckFilePath(id)}');

  void writeRaw(String id, String contents) => file(id)
    ..createSync(recursive: true)
    ..writeAsStringSync(contents);

  Flashcard card(String front) => Flashcard(
    id: newFlashcardId(),
    front: front,
    back: 'back of $front',
    created: now,
    notePath: '/Fizik/Hafta 3',
    pageIndex: 2,
    batch: 'b1',
  );

  FlashcardDeck Function(FlashcardDeck) adding(String front) =>
      (deck) => deck.copyWith(cards: [...deck.cards, card(front)]);

  Future<void> restart() {
    store.resetForTest();
    return store.load();
  }

  test('decks survive a restart', () async {
    final deck = (await store.create(' Işık '))!;
    expect(deck.name, 'Işık');
    await store.update(deck.id, adding('ğüşİ\n"soru"'));
    final saved = await store.update(
      deck.id,
      (deck) => answerCard(deck, deck.cards.single.id, .good, now),
    );

    await restart();
    final loaded = store.find(deck.id)!;
    expect(loaded.toJson(), saved.toJson());
    expect(loaded.cards.single.pageIndex, 2);
    expect(loaded.cards.single.isFromClaude, isTrue);
    expect(loaded.cards.single.schedule.step, 1);
    expect(loaded.newCount, 1);
    expect(store.problems, isEmpty);
  });

  test('names are unique, ignoring case and Turkish i', () async {
    await store.create('Işık');
    expect(await store.create('IŞIK '), isNull);
    final same = await store.updateByName('ışık', adding('a'));
    expect(same.name, 'Işık');
    expect(store.decks, hasLength(1));
    await store.updateByName('Yeni', adding('a'));
    expect(store.decks, hasLength(2));
  });

  test('unknown fields are kept', () async {
    writeRaw(
      'a',
      jsonEncode({
        'version': 1,
        'name': 'Deck',
        'color': 'red',
        'cards': [
          {
            'id': 'x',
            'front': 'f',
            'back': 'b',
            'tags': ['t'],
          },
        ],
      }),
    );
    await store.load();
    await store.update(
      'a',
      (deck) => answerCard(deck, 'x', .easy, now).copyWith(name: 'New'),
    );
    final json = jsonDecode(file('a').readAsStringSync()) as Map;
    expect(json['color'], 'red');
    expect(json['name'], 'New');
    final savedCard = (json['cards'] as List).single as Map;
    expect(savedCard['tags'], ['t']);
    expect(savedCard['interval'], 4);
  });

  test('damaged files are reported and left alone', () async {
    final damaged = {
      'cut': '{"version":1,"name":"De',
      'empty': '',
      'other': '[]',
      'types': '{"version":1,"name":"D","cards":[{"id":1}]}',
      'newer': '{"version":99,"name":"D","cards":[]}',
    };
    damaged.forEach(writeRaw);
    writeRaw('good', '{"version":1,"name":"Good","cards":[]}');

    await store.load();
    expect(store.decks.single.name, 'Good');
    expect(
      store.problems.map((problem) => problem.fileName),
      unorderedEquals([for (final id in damaged.keys) '$id.json']),
    );
    expect(
      store.problems.singleWhere((problem) => problem.isNewerVersion).fileName,
      'newer.json',
    );

    await store.updateByName('D', adding('a'));
    await expectLater(
      store.update('cut', (deck) => deck.copyWith(name: 'x')),
      throwsA(isA<DeckMissingException>()),
    );
    damaged.forEach(
      (id, contents) => expect(file(id).readAsStringSync(), contents),
    );
  });

  test('a crash while saving keeps the old deck', () async {
    final deck = (await store.create('Deck'))!;
    await store.update(deck.id, adding('a'));
    store.debugBeforeRename = () => throw const FileSystemException('crash');
    await expectLater(
      store.update(deck.id, adding('b')),
      throwsA(isA<FileSystemException>()),
    );
    // Not shown either, as it isn't saved
    expect(store.find(deck.id)!.cards, hasLength(1));
    final temp = File('${file(deck.id).path}.tmp');
    expect(temp.existsSync(), isTrue);

    temp.writeAsStringSync('{"vers');
    await restart();
    expect(store.problems, isEmpty);
    expect(store.decks.single.cards.single.front, 'a');
    await store.update(deck.id, adding('c'));
    await restart();
    expect(store.decks.single.cards, hasLength(2));
    expect(temp.existsSync(), isFalse);
  });

  test('concurrent changes are all saved', () async {
    final deck = (await store.create('Deck'))!;
    await Future.wait([
      for (var i = 0; i < 30; i++) store.update(deck.id, adding('$i')),
      for (var i = 0; i < 10; i++) store.updateByName('Other', adding('$i')),
    ]);
    await restart();
    expect(store.decks, hasLength(2));
    expect(store.findByName('Deck')!.cards.map((card) => card.front), [
      for (var i = 0; i < 30; i++) '$i',
    ]);
    expect(store.findByName('Other')!.cards, hasLength(10));
  });

  test('a failed change does not block the next one', () async {
    final deck = (await store.create('Deck'))!;
    await expectLater(
      store.update(deck.id, (_) => throw StateError('test')),
      throwsStateError,
    );
    expect((await store.update(deck.id, adding('a'))).cards, hasLength(1));
  });

  test('deleting a deck removes only its file', () async {
    final a = (await store.create('A'))!;
    final b = (await store.create('B'))!;
    await store.delete(a.id);
    expect(file(a.id).existsSync(), isFalse);
    expect(file(b.id).existsSync(), isTrue);
    expect(store.decks.single.name, 'B');
  });

  test('due cards are counted without reading the files again', () async {
    final deck = (await store.create('Deck'))!;
    await store.update(deck.id, adding('a'));
    expect(store.dueCount(now), 1);
    await store.update(
      deck.id,
      (deck) => answerCard(deck, deck.cards.single.id, .easy, now),
    );
    expect(store.dueCount(now), 0);
    expect(store.dueCount(now.add(const Duration(days: 4))), 1);
    await store.load();
    expect(store.debugLoads, 1);
  });

  test('another notes folder has its own decks', () async {
    await store.create('Deck');
    final other = await Directory.systemTemp.createTemp('flashcard_other');
    addTearDown(() => other.delete(recursive: true));
    FileManager.documentsDirectory = other.path;
    await store.load();
    expect(store.decks, isEmpty);
    FileManager.documentsDirectory = dir.path;
    await store.load();
    expect(store.decks, hasLength(1));
  });

  test('the folder is hidden and its name is reserved', () async {
    await store.create('Deck');
    // A note can't hide there
    File('${dir.path}/$flashcardsFolder/a.sbn2').writeAsBytesSync([1]);
    final children = (await FileManager.getChildrenOfDirectory('/'))!;
    expect(children.directories, isEmpty);
    expect(await NoteIndex.scan(), isEmpty);
    expect(TrashManager.isTrashPath('/$flashcardsFolder/a.json'), isTrue);
    expect(TrashManager.isReservedName(flashcardsFolder), isTrue);
    await FileManager.createFolder('/$flashcardsFolder ');
    expect(FileManager.validateFilename(flashcardsFolder), isNotNull);
    expect(await TrashManager.listItems(), isEmpty);
  });
}
