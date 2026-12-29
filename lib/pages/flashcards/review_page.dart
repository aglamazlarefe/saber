import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/flashcards/flashcard_dialog.dart';

/// Shows the due cards of a deck one by one. Each answer is saved at once.
class ReviewPage extends StatefulWidget {
  const new({super.key, required this.deckId, this.now = DateTime.now});

  final String deckId;
  final DateTime Function() now;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  static final log = Logger('ReviewPage');

  final store = FlashcardStore.instance;

  /// The card which is shown, or null at the end.
  String? cardId;
  var isRevealed = false;
  var isSaving = false;
  final counts = {for (final answer in CardAnswer.values) answer: 0};

  /// The last answer, with the deck from before it.
  ({FlashcardDeck before, String cardId, CardAnswer answer})? lastAnswer;

  @override
  void initState() {
    super.initState();
    _showNext();
    store.addListener(_onChange);
  }

  @override
  void dispose() {
    store.removeListener(_onChange);
    super.dispose();
  }

  void _showNext() {
    final deck = store.find(widget.deckId);
    cardId = deck == null ? null : nextCard(deck, widget.now())?.id;
    isRevealed = false;
  }

  /// E.g. Claude added cards, or removed ones can't be shown any more.
  void _onChange() {
    if (isSaving) return;
    setState(() {
      final id = cardId;
      if (id == null || store.find(widget.deckId)?.find(id) == null) {
        _showNext();
      }
    });
  }

  Future<void> _save(
    FlashcardDeck Function(FlashcardDeck deck) change,
    VoidCallback onSaved,
  ) async {
    // Two quick taps must not answer two cards
    if (isSaving) return;
    setState(() => isSaving = true);
    try {
      await store.update(widget.deckId, change);
      if (mounted) setState(onSaved);
    } catch (e, st) {
      log.severe('Failed to save an answer: ${e.runtimeType}', null, st);
      if (mounted) showFlashcardMessage(context, t.flashcards.saveFailed);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  Future<void> _answer(String cardId, CardAnswer answer) {
    late FlashcardDeck before;
    return _save(
      (deck) => answerCard(before = deck, cardId, answer, widget.now()),
      () {
        lastAnswer = (before: before, cardId: cardId, answer: answer);
        counts.update(answer, (count) => count + 1);
        _showNext();
      },
    );
  }

  Future<void> _undo() async {
    final last = lastAnswer;
    if (last == null) return;
    await _save((deck) => undoAnswer(deck, last.before, last.cardId), () {
      lastAnswer = null;
      counts.update(last.answer, (count) => count - 1);
      _showNext();
      // Unless it was deleted meanwhile
      if (store.find(widget.deckId)?.find(last.cardId) != null) {
        cardId = last.cardId;
        isRevealed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final deck = store.find(widget.deckId);
    final id = cardId;
    final card = id == null ? null : deck?.find(id);
    return Scaffold(
      appBar: AppBar(
        title: Text(deck?.name ?? t.flashcards.title),
        actions: [
          if (deck != null && card != null)
            Center(
              child: Padding(
                padding: const .symmetric(horizontal: 8),
                child: Text(
                  t.flashcards.dueToday(n: countDue(deck, widget.now()).total),
                ),
              ),
            ),
          IconButton(
            tooltip: t.flashcards.undoLast,
            icon: const Icon(Icons.undo),
            onPressed: lastAnswer == null || isSaving ? null : _undo,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: card == null ? _buildSummary() : _buildCard(card),
          ),
        ),
      ),
    );
  }

  void _reveal() => setState(() => isRevealed = true);

  static String _labelOf(CardAnswer answer) => switch (answer) {
    .again => t.flashcards.answers.again,
    .hard => t.flashcards.answers.hard,
    .good => t.flashcards.answers.good,
    .easy => t.flashcards.answers.easy,
  };

  String _intervalAfter(Flashcard card, CardAnswer answer) {
    final now = widget.now();
    final schedule = scheduleAfter(card.schedule, answer, now);
    if (schedule.phase == .review) {
      return t.flashcards.days(n: schedule.interval);
    }
    final wait = schedule.dueAt - now.millisecondsSinceEpoch;
    return t.flashcards.minutes(
      n: (wait / Duration.millisecondsPerMinute).round(),
    );
  }

  Widget _buildCard(Flashcard card) {
    final textTheme = TextTheme.of(context);
    return Column(
      children: [
        Expanded(
          child: InkWell(
            onTap: isRevealed ? null : _reveal,
            child: Center(
              child: SingleChildScrollView(
                // Starts at the top again for each card
                key: ValueKey(card.id),
                padding: const .all(24),
                child: Column(
                  spacing: 24,
                  children: [
                    Text(
                      card.front,
                      style: textTheme.headlineSmall,
                      textAlign: .center,
                    ),
                    if (isRevealed) ...[
                      const Divider(),
                      Text(
                        card.back,
                        style: textTheme.titleLarge,
                        textAlign: .center,
                      ),
                      if (card.notePath != null)
                        TextButton.icon(
                          onPressed: () => openNoteOfCard(context, card),
                          icon: const Icon(Icons.description_outlined),
                          label: Text(t.flashcards.openNote),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const .all(16),
          child: !isRevealed
              ? FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72),
                  ),
                  onPressed: _reveal,
                  child: Text(t.flashcards.showAnswer),
                )
              : Row(
                  spacing: 8,
                  children: [
                    for (final answer in CardAnswer.values)
                      Expanded(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(72),
                            padding: const .symmetric(horizontal: 4),
                          ),
                          onPressed: isSaving
                              ? null
                              : () => _answer(card.id, answer),
                          child: Column(
                            mainAxisSize: .min,
                            children: [
                              FittedBox(
                                child: Text(
                                  _labelOf(answer),
                                  style: textTheme.titleMedium,
                                ),
                              ),
                              FittedBox(
                                child: Text(_intervalAfter(card, answer)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildSummary() {
    final total = counts.values.reduce((a, b) => a + b);
    return SingleChildScrollView(
      padding: const .all(24),
      child: Column(
        spacing: 16,
        children: [
          const Icon(Icons.check_circle_outline, size: 64),
          Text(
            t.flashcards.finished,
            style: TextTheme.of(context).headlineSmall,
            textAlign: .center,
          ),
          if (total > 0) ...[
            Text(t.flashcards.finishedCount(n: total)),
            Text(
              [
                for (final MapEntry(:key, :value) in counts.entries)
                  if (value > 0) '${_labelOf(key)}: $value',
              ].join(' · '),
            ),
          ],
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.common.done),
          ),
        ],
      ),
    );
  }
}
