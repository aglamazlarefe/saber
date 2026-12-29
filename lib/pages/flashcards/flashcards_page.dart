import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/flashcards/deck_page.dart';
import 'package:saber/pages/flashcards/flashcard_dialog.dart';
import 'package:saber/pages/flashcards/review_page.dart';

/// What to study today in a deck.
String describeDue(DueCounts due) => due.total == 0
    ? t.flashcards.doneToday
    : t.flashcards.dueToday(n: due.total);

/// Lists the decks with the number of cards to study today.
class FlashcardsPage extends StatefulWidget {
  const new({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  State<FlashcardsPage> createState() => _FlashcardsPageState();
}

class _FlashcardsPageState extends State<FlashcardsPage> {
  static final log = Logger('FlashcardsPage');

  final store = FlashcardStore.instance;
  var hasFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await store.load();
    } catch (e, st) {
      log.severe('Failed to load the decks', e, st);
      if (mounted) setState(() => hasFailed = true);
    }
  }

  Future<void> _push(Widget page) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (context) => page));

  Future<void> _createDeck() async {
    final deck = await showDialog<FlashcardDeck>(
      context: context,
      builder: (context) => const DeckNameDialog(),
    );
    if (deck == null || !mounted) return;
    await _push(DeckPage(deckId: deck.id, now: widget.now));
  }

  Widget _buildDeck(FlashcardDeck deck) {
    final due = countDue(deck, widget.now());
    return ListTile(
      leading: const Icon(Icons.style_outlined),
      title: Text(deck.name, maxLines: 2, overflow: .ellipsis),
      subtitle: Text(
        deck.cards.isEmpty
            ? t.flashcards.cardCount(n: 0)
            : '${t.flashcards.cardCount(n: deck.cards.length)} · '
                  '${describeDue(due)}',
      ),
      trailing: due.total == 0
          ? null
          : FilledButton.tonal(
              onPressed: () =>
                  _push(ReviewPage(deckId: deck.id, now: widget.now)),
              child: Text(t.flashcards.study),
            ),
      onTap: () => _push(DeckPage(deckId: deck.id, now: widget.now)),
    );
  }

  Widget _buildProblem(DeckProblem problem) => ListTile(
    leading: Icon(Icons.warning_amber, color: ColorScheme.of(context).error),
    title: Text(problem.fileName),
    subtitle: Text(
      problem.isNewerVersion
          ? t.flashcards.newerDeck
          : t.flashcards.damagedDeck,
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final decks = store.decks;
      final problems = store.problems;
      return Scaffold(
        appBar: AppBar(title: Text(t.flashcards.title)),
        floatingActionButton: store.isLoaded
            ? FloatingActionButton.extended(
                onPressed: _createDeck,
                icon: const Icon(Icons.add),
                label: Text(t.flashcards.newDeck),
              )
            : null,
        body: !store.isLoaded
            ? hasFailed
                  ? Center(child: Text(t.flashcards.loadFailed))
                  : const SizedBox.shrink()
            : decks.isEmpty && problems.isEmpty
            ? Center(
                child: Padding(
                  padding: const .all(32),
                  child: Text(t.flashcards.noDecks, textAlign: .center),
                ),
              )
            : ListView(
                padding: const .only(bottom: 96),
                children: [
                  ...problems.map(_buildProblem),
                  ...decks.map(_buildDeck),
                ],
              ),
      );
    },
  );
}
