import 'package:collection/collection.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/flashcards/flashcard_dialog.dart';
import 'package:saber/pages/flashcards/flashcards_page.dart';
import 'package:saber/pages/flashcards/review_page.dart';

enum _DeckAction { rename, delete }

enum _CardAction { edit, openNote, delete }

/// The cards of a deck, which can be added, edited and deleted here.
class DeckPage extends StatefulWidget {
  const new({super.key, required this.deckId, this.now = DateTime.now});

  final String deckId;
  final DateTime Function() now;

  @override
  State<DeckPage> createState() => _DeckPageState();
}

class _DeckPageState extends State<DeckPage> {
  static final log = Logger('DeckPage');

  final store = FlashcardStore.instance;

  Future<bool> _run(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (e, st) {
      log.severe('Failed to change a deck: ${e.runtimeType}', null, st);
      if (mounted) showFlashcardMessage(context, t.flashcards.saveFailed);
      return false;
    }
  }

  void _editCard(FlashcardDeck deck, [Flashcard? card]) =>
      showDialog<FlashcardDeck>(
        context: context,
        barrierDismissible: false,
        builder: (context) => FlashcardDialog(deck: deck, card: card),
      );

  Future<void> _deleteCard(Flashcard card) async {
    var index = 0;
    final deleted = await _run(
      () => store.update(widget.deckId, (deck) {
        index = deck.cards.indexWhere((other) => other.id == card.id);
        if (index == -1) return deck;
        return deck.copyWith(cards: [...deck.cards]..removeAt(index));
      }),
    );
    if (!deleted || index == -1 || !mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(t.flashcards.cardDeleted),
          action: SnackBarAction(
            label: t.flashcards.undo,
            onPressed: () => _run(
              () => store.update(
                widget.deckId,
                (deck) => deck.find(card.id) != null
                    ? deck
                    : deck.copyWith(
                        cards: [...deck.cards]
                          ..insert(index.clamp(0, deck.cards.length), card),
                      ),
              ),
            ),
          ),
        ),
      );
  }

  Future<void> _removeBatch(String batch, int count) async {
    final confirmed = await confirmFlashcardDeletion(
      context,
      title: t.flashcards.removeBatch,
      message: t.flashcards.confirmRemoveBatch(n: count),
    );
    if (!confirmed) return;
    await _run(
      () => store.update(
        widget.deckId,
        (deck) => deck.copyWith(
          cards: [
            for (final card in deck.cards)
              if (card.batch != batch) card,
          ],
        ),
      ),
    );
  }

  Future<void> _onDeckAction(FlashcardDeck deck, _DeckAction action) async {
    switch (action) {
      case .rename:
        await showDialog<FlashcardDeck>(
          context: context,
          builder: (context) => DeckNameDialog(deck: deck),
        );
      case .delete:
        final confirmed = await confirmFlashcardDeletion(
          context,
          title: t.flashcards.deleteDeck,
          message: t.flashcards.confirmDeleteDeck(
            name: deck.name,
            n: deck.cards.length,
          ),
        );
        if (!confirmed || !mounted) return;
        final navigator = Navigator.of(context);
        if (await _run(() => store.delete(deck.id)) && mounted) navigator.pop();
    }
  }

  Widget _buildHeader(FlashcardDeck deck) {
    final due = countDue(deck, widget.now());
    final batches = groupBy(
      deck.cards.where((card) => card.isFromClaude),
      (card) => card.batch!,
    );
    return Column(
      children: [
        ListTile(
          title: Text(describeDue(due)),
          subtitle: Text(
            '${t.flashcards.dueDetails(fresh: due.fresh, learning: due.learning, review: due.review)}\n'
            '${t.flashcards.newLimit(n: newCardsPerDay)}',
          ),
          trailing: FilledButton.icon(
            onPressed: due.total == 0
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          ReviewPage(deckId: deck.id, now: widget.now),
                    ),
                  ),
            icon: const Icon(Icons.play_arrow),
            label: Text(t.flashcards.study),
          ),
        ),
        if (batches.isNotEmpty)
          ExpansionTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(t.flashcards.claudeBatches),
            children: [
              for (final MapEntry(key: batch, value: cards) in batches.entries)
                ListTile(
                  title: Text(
                    t.flashcards.batch(
                      date: MaterialLocalizations.of(context)
                          .formatShortDate(cards.first.created),
                      n: cards.length,
                    ),
                  ),
                  subtitle: Text(
                    cards.first.front,
                    maxLines: 1,
                    overflow: .ellipsis,
                  ),
                  trailing: TextButton(
                    onPressed: () => _removeBatch(batch, cards.length),
                    child: Text(t.flashcards.removeBatch),
                  ),
                ),
            ],
          ),
        const Divider(),
        if (deck.cards.isEmpty)
          Padding(
            padding: const .all(32),
            child: Text(t.flashcards.noCards, textAlign: .center),
          ),
      ],
    );
  }

  Widget _buildCard(FlashcardDeck deck, Flashcard card) => ListTile(
    title: Text(card.front, maxLines: 2, overflow: .ellipsis),
    subtitle: Column(
      crossAxisAlignment: .start,
      children: [
        Text(card.back, maxLines: 2, overflow: .ellipsis),
        if (card.isFromClaude)
          Text(
            t.flashcards.fromClaude,
            style: TextTheme.of(context).labelSmall
                ?.copyWith(color: ColorScheme.of(context).primary),
          ),
      ],
    ),
    trailing: PopupMenuButton<_CardAction>(
      onSelected: (action) => switch (action) {
        .edit => _editCard(deck, card),
        .openNote => openNoteOfCard(context, card),
        .delete => _deleteCard(card),
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: .edit, child: Text(t.flashcards.editCard)),
        if (card.notePath != null)
          PopupMenuItem(value: .openNote, child: Text(t.flashcards.openNote)),
        PopupMenuItem(value: .delete, child: Text(t.flashcards.deleteCard)),
      ],
    ),
    onTap: () => _editCard(deck, card),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final deck = store.find(widget.deckId);
      // Deleted, and about to be closed
      if (deck == null) return Scaffold(appBar: AppBar());
      return Scaffold(
        appBar: AppBar(
          title: Text(deck.name),
          actions: [
            PopupMenuButton<_DeckAction>(
              onSelected: (action) => _onDeckAction(deck, action),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: .rename,
                  child: Text(t.flashcards.renameDeck),
                ),
                PopupMenuItem(
                  value: .delete,
                  child: Text(t.flashcards.deleteDeck),
                ),
              ],
            ),
          ],
        ),
        floatingActionButton:
            deck.cards.length >= FlashcardLimits.maxCardsPerDeck
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _editCard(deck),
                icon: const Icon(Icons.add),
                label: Text(t.flashcards.addCard),
              ),
        body: ListView.builder(
          padding: const .only(bottom: 96),
          itemCount: deck.cards.length + 1,
          itemBuilder: (context, index) => index == 0
              ? _buildHeader(deck)
              : _buildCard(deck, deck.cards[index - 1]),
        ),
      );
    },
  );
}
