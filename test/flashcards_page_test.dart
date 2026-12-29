import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/flashcards_menu_tile.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/flashcards/deck_page.dart';
import 'package:saber/pages/flashcards/flashcard_dialog.dart';
import 'package:saber/pages/flashcards/flashcards_page.dart';
import 'package:saber/pages/flashcards/review_page.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  final store = FlashcardStore.instance;
  var now = DateTime(2026, 12, 29, 10);
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('flashcards_page_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    store.resetForTest();
    now = DateTime(2026, 12, 29, 10);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> settle(WidgetTester tester) async {
    // Longer than opening a page takes
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Finder menuIn(Finder parent) =>
      find.descendant(of: parent, matching: find.byIcon(Icons.more_vert));

  /// Gives the URIs of the notes that were opened.
  Future<List<Uri>> pump(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => page),
        GoRoute(
          path: RoutePaths.edit,
          builder: (_, state) {
            opened.add(state.uri);
            return const Scaffold(body: Text('editor'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp.router(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
    return opened;
  }

  Flashcard card(
    String id, {
    String? note,
    int? page,
    String? batch,
    CardSchedule schedule = const CardSchedule(),
  }) => Flashcard(
    id: id,
    front: 'front $id',
    back: 'back $id',
    created: now,
    notePath: note,
    pageIndex: page,
    batch: batch,
    schedule: schedule,
  );

  Future<String> addDeck(
    WidgetTester tester,
    String name,
    List<Flashcard> cards,
  ) async {
    final deck = await tester.runAsync(
      () => store.updateByName(name, (deck) => deck.copyWith(cards: cards)),
    );
    return deck!.id;
  }

  group('review', () {
    testWidgets('shows the answer on tap, and the next intervals', (
      tester,
    ) async {
      final id = await addDeck(tester, 'Deck', [card('a'), card('b')]);
      await pump(tester, ReviewPage(deckId: id, now: () => now));
      expect(find.text('front a'), findsOneWidget);
      expect(find.text('back a'), findsNothing);
      expect(find.text(t.flashcards.answers.good), findsNothing);

      await tap(tester, find.text('front a'));
      expect(find.text('back a'), findsOneWidget);
      for (final (label, interval) in [
        (t.flashcards.answers.again, t.flashcards.minutes(n: 1)),
        (t.flashcards.answers.hard, t.flashcards.minutes(n: 6)),
        (t.flashcards.answers.good, t.flashcards.minutes(n: 10)),
        (t.flashcards.answers.easy, t.flashcards.days(n: 4)),
      ]) {
        expect(find.text(label), findsOneWidget);
        expect(find.text(interval), findsOneWidget);
      }
      expect(
        tester.getSize(find.byType(FilledButton).first).height,
        greaterThanOrEqualTo(56),
      );

      await tap(tester, find.text(t.flashcards.answers.easy));
      expect(find.text('front b'), findsOneWidget);
      expect(find.text('back b'), findsNothing);
      expect(store.find(id)!.find('a')!.schedule.interval, 4);
    });

    testWidgets('undoes the last answer, also from the summary', (
      tester,
    ) async {
      final id = await addDeck(tester, 'Deck', [card('a')]);
      await pump(tester, ReviewPage(deckId: id, now: () => now));
      final undo = find.widgetWithIcon(IconButton, Icons.undo);
      expect(tester.widget<IconButton>(undo).onPressed, isNull);

      await tap(tester, find.text('front a'));
      await tap(tester, find.text(t.flashcards.answers.easy));
      expect(find.text(t.flashcards.finished), findsOneWidget);
      expect(find.text(t.flashcards.finishedCount(n: 1)), findsOneWidget);
      expect(find.text('${t.flashcards.answers.easy}: 1'), findsOneWidget);

      await tap(tester, undo);
      expect(find.text('back a'), findsOneWidget);
      expect(store.find(id)!.find('a')!.schedule.phase, CardPhase.fresh);
      expect(store.find(id)!.newCount, 0);
      expect(tester.widget<IconButton>(undo).onPressed, isNull);

      await tap(tester, find.text(t.flashcards.answers.again));
      // The only card is shown again without waiting
      expect(find.text('front a'), findsOneWidget);
      expect(find.text('back a'), findsNothing);
    });

    testWidgets('two quick taps answer only one card', (tester) async {
      final id = await addDeck(tester, 'Deck', [card('a'), card('b')]);
      await pump(tester, ReviewPage(deckId: id, now: () => now));
      await tap(tester, find.text('front a'));
      final button = find.text(t.flashcards.answers.easy);
      await tester.tap(button);
      await tester.tap(button);
      await settle(tester);
      expect(find.text('front b'), findsOneWidget);
      expect(store.find(id)!.find('b')!.schedule.phase, CardPhase.fresh);
      expect(store.find(id)!.newCount, 1);
    });

    testWidgets('stays on the card if the answer can not be saved', (
      tester,
    ) async {
      final id = await addDeck(tester, 'Deck', [card('a')]);
      await pump(tester, ReviewPage(deckId: id, now: () => now));
      await tap(tester, find.text('front a'));
      store.debugBeforeRename = () =>
          throw const FileSystemException('disk full');
      await tap(tester, find.text(t.flashcards.answers.easy));
      expect(find.text(t.flashcards.saveFailed), findsOneWidget);
      expect(find.text('back a'), findsOneWidget);
      expect(store.find(id)!.find('a')!.schedule.phase, CardPhase.fresh);
    });

    testWidgets('opens the note at its page, if it still exists', (
      tester,
    ) async {
      final note = File('${dir.path}/Fizik/Hafta 3.sbn2')
        ..createSync(recursive: true);
      final id = await addDeck(tester, 'Deck', [
        card('a', note: '/Fizik/Hafta 3', page: 4),
      ]);
      final opened = await pump(tester, ReviewPage(deckId: id, now: () => now));
      await tap(tester, find.text('front a'));
      note.renameSync('${dir.path}/Fizik/x.sbn2');
      await tap(tester, find.text(t.flashcards.openNote));
      expect(opened, isEmpty);
      expect(find.text(t.flashcards.noteNotFound), findsOneWidget);

      File('${dir.path}/Fizik/x.sbn2').renameSync(note.path);
      await tap(tester, find.text(t.flashcards.openNote));
      expect(opened.last.queryParameters, {
        'path': '/Fizik/Hafta 3',
        'page': '4',
      });
      expect(find.text('editor'), findsOneWidget);
    });

    for (final locale in const [AppLocale.en, AppLocale.tr])
      testWidgets('long cards fit a narrow screen in ${locale.name}', (
        tester,
      ) async {
        await tester.runAsync(() => LocaleSettings.setLocale(locale));
        addTearDown(() => LocaleSettings.setLocale(.en));
        final long = card('a').copyWith(front: 'x ' * 900, back: 'y ' * 900);
        final id = await addDeck(tester, 'Deck', [long]);
        await pump(
          tester,
          ReviewPage(deckId: id, now: () => now),
          size: const Size(360, 640),
        );
        await tap(tester, find.text(t.flashcards.showAnswer));
        expect(tester.takeException(), isNull);
        expect(find.text(t.flashcards.answers.easy), findsOneWidget);
      });
  });

  group('the list of decks', () {
    testWidgets('shows the due cards and damaged files', (tester) async {
      final today = studyDayOf(now);
      await addDeck(tester, 'Biyoloji', [
        for (var i = 0; i < 25; i++) card('$i'),
        card(
          'r',
          schedule: CardSchedule(phase: .review, dueDay: today, interval: 1),
        ),
      ]);
      await addDeck(tester, 'Kimya', [
        card(
          'l',
          schedule: CardSchedule(
            phase: .review,
            dueDay: today + 2,
            interval: 3,
          ),
        ),
      ]);
      File('${dir.path}/.saber_flashcards/broken.json').writeAsStringSync('{');
      store.resetForTest();

      await pump(tester, FlashcardsPage(now: () => now));
      expect(find.textContaining(t.flashcards.dueToday(n: 21)), findsOneWidget);
      expect(find.textContaining(t.flashcards.doneToday), findsOneWidget);
      expect(find.text(t.flashcards.study), findsOneWidget);
      expect(find.text('broken.json'), findsOneWidget);
      expect(find.text(t.flashcards.damagedDeck), findsOneWidget);

      await tap(tester, find.text(t.flashcards.study));
      expect(find.text('front r'), findsOneWidget);
    });

    testWidgets('creates a deck, and a card in it', (tester) async {
      await pump(tester, FlashcardsPage(now: () => now));
      expect(find.text(t.flashcards.noDecks), findsOneWidget);
      await tap(tester, find.text(t.flashcards.newDeck));
      await tap(tester, find.text(t.flashcards.save));
      expect(find.text(t.flashcards.deckNameEmpty), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Tarih');
      await tap(tester, find.text(t.flashcards.save));
      expect(find.byType(DeckPage), findsOneWidget);

      await tap(tester, find.text(t.flashcards.addCard));
      await tester.enterText(find.byType(TextFormField).at(0), ' 1453? ');
      await tester.enterText(find.byType(TextFormField).at(1), 'Fetih');
      await tap(tester, find.text(t.flashcards.save));
      expect(store.decks.single.cards.single.front, '1453?');
      expect(find.text('Fetih'), findsOneWidget);
    });
  });

  group('a deck', () {
    testWidgets('edits and deletes cards, with undo', (tester) async {
      final id = await addDeck(tester, 'Deck', [card('a'), card('b')]);
      await pump(tester, DeckPage(deckId: id, now: () => now));
      await tap(tester, find.text('front a'));
      await tester.enterText(find.byType(TextFormField).first, 'edited');
      await tap(tester, find.text(t.flashcards.save));
      expect(find.text('edited'), findsOneWidget);
      expect(store.find(id)!.cards.first.id, 'a');

      await tap(tester, menuIn(find.widgetWithText(ListTile, 'edited')));
      await tap(tester, find.text(t.flashcards.deleteCard));
      expect(find.text('edited'), findsNothing);
      await tap(tester, find.text(t.flashcards.undo));
      expect(store.find(id)!.cards.map((card) => card.id), ['a', 'b']);
    });

    testWidgets('removes the cards Claude added together', (tester) async {
      final id = await addDeck(tester, 'Deck', [
        card('mine'),
        card('x1', batch: 'x'),
        card('y1', batch: 'y'),
        card('x2', batch: 'x'),
      ]);
      await pump(tester, DeckPage(deckId: id, now: () => now));
      expect(find.text(t.flashcards.fromClaude), findsNWidgets(4));
      await tap(tester, find.text(t.flashcards.claudeBatches).first);
      await tap(tester, find.text(t.flashcards.removeBatch).first);
      expect(find.text(t.flashcards.confirmRemoveBatch(n: 2)), findsOneWidget);
      await tap(tester, find.text(t.flashcards.removeBatch).last);
      expect(store.find(id)!.cards.map((card) => card.id), ['mine', 'y1']);
    });

    testWidgets('is deleted after a confirmation', (tester) async {
      final id = await addDeck(tester, 'Deck', [card('a')]);
      await pump(tester, FlashcardsPage(now: () => now));
      await tap(tester, find.text('Deck'));
      await tap(tester, menuIn(find.byType(AppBar)));
      await tap(tester, find.text(t.flashcards.deleteDeck));
      await tap(tester, find.text(t.common.cancel));
      expect(store.find(id), isNotNull);
      await tap(tester, menuIn(find.byType(AppBar)));
      await tap(tester, find.text(t.flashcards.deleteDeck));
      await tap(tester, find.text(t.flashcards.deleteDeck).last);
      expect(store.decks, isEmpty);
      expect(find.byType(DeckPage), findsNothing);
      expect(find.text(t.flashcards.noDecks), findsOneWidget);
    });
  });

  testWidgets('a card made from a note remembers the page', (tester) async {
    late BuildContext context;
    await pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    for (final (index, deckName) in ['Yeni deste', null].indexed) {
      showAddFlashcardDialog(context, notePath: '/Fizik', pageIndex: 6);
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).at(0), 'q$index');
      await tester.enterText(find.byType(TextFormField).at(1), 'a$index');
      // The second card goes to the same deck without asking again
      if (deckName != null) {
        await tester.enterText(find.byType(TextFormField).at(2), deckName);
      }
      await tap(tester, find.text(t.flashcards.save));
      expect(find.byType(FlashcardDialog), findsNothing);
    }
    final deck = store.decks.single;
    expect(deck.cards.map((card) => card.front), ['q0', 'q1']);
    expect(deck.cards.map((card) => card.notePath), ['/Fizik', '/Fizik']);
    expect(deck.cards.map((card) => card.pageIndex), [6, 6]);
  });

  testWidgets('the menu counts due cards without reading files again', (
    tester,
  ) async {
    final id = await addDeck(tester, 'Deck', [card('a'), card('b')]);
    store.resetForTest();
    var taps = 0;
    Widget menu() => Scaffold(
      body: FlashcardsMenuTile(onTap: () => taps++, now: () => now),
    );
    await pump(tester, menu());
    expect(find.text('2'), findsOneWidget);

    await tester.runAsync(
      () => store.update(id, (deck) => answerCard(deck, 'a', .easy, now)),
    );
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    // The next morning
    now = now.add(const Duration(days: 4));
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    expect(store.debugLoads, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tap(tester, find.text(t.flashcards.title));
    expect(taps, 1);
  });
}
