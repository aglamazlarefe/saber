import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_flashcards.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  final store = FlashcardStore.instance;
  late Directory dir;
  late McpFlashcardCreator creator;
  late List<McpCreatedCards> created;
  var access = const McpAccess(folders: ['/Allowed']);
  var isAllowed = true;
  var now = DateTime(2026, 12, 29, 10);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mcp_flashcards_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    store.resetForTest();
    access = const McpAccess(folders: ['/Allowed']);
    isAllowed = true;
    now = DateTime(2026, 12, 29, 10);
    created = [];
    creator = McpFlashcardCreator(
      access: () => access,
      listNotes: () async => {
        '/Allowed/note': now,
        '/Hidden/note': now,
        '${TrashManager.rootPath}/note': now,
      },
      isAllowed: () => isAllowed,
      onCreated: created.add,
      now: () => now,
    );
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Map> request(String method, [Map<String, Object?>? params]) async {
    final endpoint = McpEndpoint(
      port: 8766,
      tokenProvider: () => 'token',
      tools: [creator.tool],
    );
    final response = await endpoint.handle(
      McpRequest(
        method: 'POST',
        path: '/mcp',
        headers: const {
          'host': '127.0.0.1:8766',
          'content-type': 'application/json',
          'authorization': 'Bearer token',
        },
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': method,
          'params': ?params,
        }),
      ),
    );
    return jsonDecode(response.body!) as Map;
  }

  /// The JSON result of the tool, or the message if it was refused.
  Future<Object> call(Map<String, Object?> args) async {
    final reply = await request('tools/call', {
      'name': 'create_flashcards',
      'arguments': args,
    });
    if (reply['error'] case final Map error) return error['message'] as String;
    final result = reply['result'] as Map;
    final text = ((result['content'] as List).single as Map)['text'] as String;
    return result['isError'] == true ? text : jsonDecode(text) as Map;
  }

  Map<String, Object?> card(int i, {String? note, Object? page}) => {
    'front': 'soru $i',
    'back': 'cevap $i',
    'note_path': ?note,
    'page': ?page,
  };

  Future<Map> create(List<Object?> cards, {String deck = 'Fizik'}) async {
    final result = await call({'deck': deck, 'cards': cards});
    expect(result, isA<Map>(), reason: '$result');
    return result as Map;
  }

  test('adds cards that are marked and belong together', () async {
    final result = await create([
      card(1, note: '/Allowed/note.sbn2', page: 3),
      card(2),
    ]);
    expect(result, {'deck': 'Fizik', 'added': 2, 'skippedDuplicates': 0});
    await create([card(3)], deck: ' fizik ');

    final deck = store.decks.single;
    expect(deck.name, 'Fizik');
    expect(deck.cards.every((card) => card.isFromClaude), isTrue);
    expect(deck.cards[0].batch, deck.cards[1].batch);
    expect(deck.cards[2].batch, isNot(deck.cards[0].batch));
    expect(deck.cards[0].notePath, '/Allowed/note');
    expect(deck.cards[0].pageIndex, 2);
    expect(deck.cards[1].notePath, isNull);
    expect(created, [
      (deckName: 'Fizik', count: 2),
      (deckName: 'Fizik', count: 1),
    ]);
  });

  test('skips exact duplicates and never changes existing cards', () async {
    final own = Flashcard(
      id: 'own',
      front: 'soru 1',
      back: 'cevap 1',
      created: now,
    );
    await store.updateByName('Fizik', (deck) => deck.copyWith(cards: [own]));
    final before = jsonEncode(own.toJson());

    final result = await create([
      card(1),
      card(2),
      card(2),
      {'front': 'soru 1', 'back': 'başka cevap'},
    ]);
    expect(result['added'], 2);
    expect(result['skippedDuplicates'], 2);
    expect(jsonEncode(store.decks.single.cards.first.toJson()), before);

    final again = await create([card(1), card(2)]);
    expect(again['added'], 0);
    expect(store.decks.single.cards, hasLength(3));
    expect(created, hasLength(1));
  });

  test('hidden, trashed and missing notes give the same answer', () async {
    final result = await create([
      card(1, note: '/Hidden/note'),
      card(2, note: '${TrashManager.rootPath}/note'),
      card(3, note: '/Allowed/missing'),
      card(4, note: '/Allowed/../Hidden/note'),
      card(5, note: '/Allowed/note'),
    ]);
    expect(result['added'], 1);
    expect(result['rejected'], [
      for (var i = 1; i <= 4; i++) {'card': i, 'reason': 'Note not found.'},
    ]);
    expect(store.decks.single.cards.single.front, 'soru 5');
  });

  test('checks the size of everything', () async {
    const max = FlashcardLimits.maxTextChars;
    final result = await create([
      {'front': 'a' * max, 'back': 'b' * max},
      {'front': 'a' * (max + 1), 'back': 'b'},
      {'front': 'a', 'back': 'b' * (max + 1)},
      {'front': ' \u0000 ', 'back': 'b'},
      {'front': 'a'},
      'text',
      card(1, page: 1),
      card(1, note: '/Allowed/note', page: 0),
      card(1, note: '/Allowed/note', page: '2'),
    ]);
    expect(result['added'], 1);
    expect((result['rejected'] as List).map((item) => (item as Map)['card']), [
      for (var i = 2; i <= 9; i++) i,
    ]);

    for (final args in <Map<String, Object?>>[
      {'deck': 'D', 'cards': <Object>[]},
      {
        'deck': 'D',
        'cards': [for (var i = 0; i < 101; i++) card(i)],
      },
      {
        'deck': ' ',
        'cards': [card(1)],
      },
      {
        'deck': 'd' * 101,
        'cards': [card(1)],
      },
      {'deck': 'D'},
    ]) {
      expect(await call(args), isA<String>(), reason: '${args['deck']}');
    }
    expect(store.decks, hasLength(1));
  });

  test('removes control characters', () async {
    await create([
      {'front': 'a\u0000\u001B[31m\r\nb\u0007', 'back': ' x\u007F '},
    ], deck: 'De\u0000ck\nname');
    final deck = store.decks.single;
    expect(deck.name, 'Deck name');
    expect(deck.cards.single.front, 'a[31m\nb');
    expect(deck.cards.single.back, 'x');
  });

  test('limits the cards per hour', () async {
    for (var i = 0; i < 10; i++) {
      await create([for (var j = 0; j < 100; j++) card(i * 100 + j)]);
    }
    expect(
      await call({
        'deck': 'Fizik',
        'cards': [card(5000)],
      }),
      contains('Too many'),
    );
    now = now.add(const Duration(hours: 1, minutes: 1));
    expect((await create([card(5000)]))['added'], 1);
  });

  test('limits the cards per deck', () async {
    await store.updateByName(
      'Fizik',
      (deck) => deck.copyWith(
        cards: [
          for (var i = 1; i < FlashcardLimits.maxCardsPerDeck; i++)
            Flashcard(id: '$i', front: 'x$i', back: 'y', created: now),
        ],
      ),
    );
    expect(
      await call({
        'deck': 'Fizik',
        'cards': [card(1), card(2)],
      }),
      contains('full'),
    );
    expect((await create([card(1)]))['added'], 1);
  });

  test('does not exist while it is turned off', () async {
    Future<List> tools() async =>
        ((await request('tools/list'))['result'] as Map)['tools'] as List;
    final tool = (await tools()).single as Map;
    expect(tool['name'], 'create_flashcards');
    expect((tool['annotations'] as Map?)?['readOnlyHint'], isNot(true));

    isAllowed = false;
    expect(await tools(), isEmpty);
    expect(
      await call({
        'deck': 'D',
        'cards': [card(1)],
      }),
      isA<String>(),
    );
    expect(store.decks, isEmpty);
  });

  test(
    'turning it off or hiding the folder applies to a waiting call',
    () async {
      for (final change in [
        () => isAllowed = false,
        () => access = const McpAccess(),
      ]) {
        isAllowed = true;
        access = const McpAccess(folders: ['/Allowed']);
        final args = {
          'deck': 'D',
          'cards': [card(1, note: '/Allowed/note')],
        };
        final busy = store.updateByName('Busy', (deck) {
          change();
          return deck;
        });
        await expectLater(creator.create(args), throwsA(isA<McpToolError>()));
        await busy;
        expect(store.findByName('D'), isNull);
      }
    },
  );

  testWidgets('the message waits until the app is visible', (tester) async {
    final messages = <McpCreatedCards>[];
    final notice = McpCreatedCardsNotice()..showMessage = messages.add;
    void setState(AppLifecycleState state) =>
        binding.handleAppLifecycleStateChanged(state);
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      setState(state);
    }
    notice
      ..add((deckName: 'A', count: 2))
      ..add((deckName: 'A', count: 3));
    expect(messages, isEmpty);
    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      setState(state);
    }
    expect(messages, [(deckName: 'A', count: 5)]);
    notice.add((deckName: 'B', count: 1));
    expect(messages, hasLength(2));
  });
}
