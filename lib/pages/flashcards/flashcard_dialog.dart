import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

final _log = Logger('FlashcardDialog');

void showFlashcardMessage(BuildContext context, String message) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));

/// Opens the note that [card] was made from.
void openNoteOfCard(BuildContext context, Flashcard card) {
  final path = card.notePath;
  if (path == null) return;
  final exists = [
    Editor.extension,
    Editor.extensionOldJson,
  ].any((extension) => FileManager.doesFileExist('$path$extension'));
  if (!exists) {
    return showFlashcardMessage(context, t.flashcards.noteNotFound);
  }
  context.push(RoutePaths.editFilePath(path, pageIndex: card.pageIndex));
}

Future<bool> confirmFlashcardDeletion(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.common.cancel),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(true),
            isDestructiveAction: true,
            child: Text(title),
          ),
        ],
      ),
    ) ??
    false;

/// Asks for the front, the back and the deck of a new card about a note.
Future<void> showAddFlashcardDialog(
  BuildContext context, {
  required String notePath,
  required int pageIndex,
}) async {
  // The whiteboard can't be opened as a note
  final hasNote = notePath.isNotEmpty && !Editor.isReservedPath(notePath);
  final deck = await showDialog<FlashcardDeck>(
    context: context,
    // A tap next to the dialog shouldn't throw the text away
    barrierDismissible: false,
    builder: (context) => FlashcardDialog(
      notePath: hasNote ? notePath : null,
      pageIndex: hasNote ? pageIndex : null,
    ),
  );
  if (deck == null || !context.mounted) return;
  showFlashcardMessage(context, t.flashcards.cardAdded(deck: deck.name));
}

/// Adds a card, or edits [card] of [deck]. Gives the changed deck.
class FlashcardDialog extends StatefulWidget {
  const new({super.key, this.deck, this.card, this.notePath, this.pageIndex});

  /// The deck to use, or null to let the user choose one.
  final FlashcardDeck? deck;
  final Flashcard? card;
  final String? notePath;
  final int? pageIndex;

  @override
  State<FlashcardDialog> createState() => _FlashcardDialogState();
}

class _FlashcardDialogState extends State<FlashcardDialog> {
  /// Suggested again for the next card.
  static String? lastDeckId;

  /// The value of the menu item for a new deck.
  static const newDeck = '';

  final store = FlashcardStore.instance;
  final formKey = GlobalKey<FormState>();
  late final front = TextEditingController(text: widget.card?.front);
  late final back = TextEditingController(text: widget.card?.back);
  final deckName = TextEditingController();

  String? deckId;
  var isReady = false;
  var isSaving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    deckId = widget.deck?.id;
    if (store.isLoaded || widget.deck != null) {
      _chooseDeck();
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    front.dispose();
    back.dispose();
    deckName.dispose();
    super.dispose();
  }

  void _chooseDeck() {
    isReady = true;
    if (deckId != null) return;
    final last = lastDeckId;
    deckId = last != null && store.find(last) != null
        ? last
        : store.decks.firstOrNull?.id ?? newDeck;
  }

  Future<void> _load() async {
    try {
      await store.load();
      if (mounted) setState(_chooseDeck);
    } catch (e, st) {
      _log.severe('Failed to load the decks', e, st);
      if (mounted) setState(() => error = t.flashcards.loadFailed);
    }
  }

  FlashcardDeck _change(FlashcardDeck deck) {
    if (widget.card case final old?) {
      final card = deck.find(old.id);
      if (card == null) throw const DeckMissingException();
      return deck.withCard(
        card.copyWith(front: front.text.trim(), back: back.text.trim()),
      );
    }
    if (deck.cards.length >= FlashcardLimits.maxCardsPerDeck) {
      throw const _DeckFullException();
    }
    return deck.copyWith(
      cards: [
        ...deck.cards,
        Flashcard(
          id: newFlashcardId(),
          front: front.text.trim(),
          back: back.text.trim(),
          created: DateTime.now(),
          notePath: widget.notePath,
          pageIndex: widget.pageIndex,
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (isSaving || !formKey.currentState!.validate()) return;
    setState(() {
      isSaving = true;
      error = null;
    });
    try {
      final id = deckId!;
      final deck = id == newDeck
          ? await store.updateByName(deckName.text, _change)
          : await store.update(id, _change);
      if (widget.deck == null) lastDeckId = deck.id;
      if (mounted) Navigator.of(context).pop(deck);
    } on _DeckFullException {
      if (mounted) setState(() => error = t.flashcards.deckFull);
    } catch (e, st) {
      _log.severe('Failed to save a card: ${e.runtimeType}', null, st);
      if (mounted) setState(() => error = t.flashcards.saveFailed);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  static String? _validateText(String? text) =>
      text == null || text.trim().isEmpty ? t.flashcards.textEmpty : null;

  Widget _textField(
    TextEditingController controller,
    String label, {
    bool autofocus = false,
  }) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    decoration: InputDecoration(labelText: label, counterText: ''),
    maxLength: FlashcardLimits.maxTextChars,
    minLines: 1,
    maxLines: 5,
    keyboardType: .multiline,
    textCapitalization: .sentences,
    validator: _validateText,
  );

  @override
  Widget build(BuildContext context) {
    return AdaptiveAlertDialog(
      title: Text(
        widget.card == null ? t.flashcards.addFromNote : t.flashcards.editCard,
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: .min,
              spacing: 12,
              children: [
                _textField(front, t.flashcards.front, autofocus: true),
                _textField(back, t.flashcards.back),
                if (widget.deck == null && isReady) ...[
                  DropdownButtonFormField<String>(
                    initialValue: deckId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: t.flashcards.deck),
                    items: [
                      for (final deck in store.decks)
                        DropdownMenuItem(
                          value: deck.id,
                          child: Text(deck.name, overflow: .ellipsis),
                        ),
                      DropdownMenuItem(
                        value: newDeck,
                        child: Text(t.flashcards.newDeck),
                      ),
                    ],
                    onChanged: (id) => setState(() => deckId = id),
                  ),
                  if (deckId == newDeck)
                    TextFormField(
                      controller: deckName,
                      decoration: InputDecoration(
                        labelText: t.flashcards.deckName,
                        counterText: '',
                      ),
                      maxLength: FlashcardLimits.maxDeckNameChars,
                      validator: _validateDeckName,
                    ),
                ],
                if (error case final error?)
                  Text(
                    error,
                    style: TextStyle(color: ColorScheme.of(context).error),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.common.cancel),
        ),
        CupertinoDialogAction(
          onPressed: isReady && !isSaving ? _save : null,
          child: Text(t.flashcards.save),
        ),
      ],
    );
  }
}

class const _DeckFullException() implements Exception;

String? _validateDeckName(String? name, {String? exceptId}) {
  if (name == null || name.trim().isEmpty) return t.flashcards.deckNameEmpty;
  final existing = FlashcardStore.instance.findByName(name);
  return existing == null || existing.id == exceptId
      ? null
      : t.flashcards.deckNameTaken;
}

/// Creates a deck, or renames [deck].
class DeckNameDialog extends StatefulWidget {
  const new({super.key, this.deck});

  final FlashcardDeck? deck;

  @override
  State<DeckNameDialog> createState() => _DeckNameDialogState();
}

class _DeckNameDialogState extends State<DeckNameDialog> {
  final formKey = GlobalKey<FormState>();
  late final controller = TextEditingController(text: widget.deck?.name);
  var isSaving = false;
  String? error;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (isSaving || !formKey.currentState!.validate()) return;
    setState(() => isSaving = true);
    final name = controller.text.trim();
    try {
      final store = FlashcardStore.instance;
      final deck = widget.deck;
      final saved = deck == null
          ? await store.create(name)
          : await store.update(deck.id, (deck) => deck.copyWith(name: name));
      if (!mounted) return;
      if (saved != null) return Navigator.of(context).pop(saved);
      setState(() => error = t.flashcards.deckNameTaken);
    } catch (e, st) {
      _log.severe('Failed to save a deck: ${e.runtimeType}', null, st);
      if (mounted) setState(() => error = t.flashcards.saveFailed);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveAlertDialog(
      title: Text(
        widget.deck == null ? t.flashcards.newDeck : t.flashcards.renameDeck,
      ),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: t.flashcards.deckName,
            errorText: error,
            counterText: '',
          ),
          maxLength: FlashcardLimits.maxDeckNameChars,
          validator: (name) =>
              _validateDeckName(name, exceptId: widget.deck?.id),
          onFieldSubmitted: (_) => _save(),
        ),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.common.cancel),
        ),
        CupertinoDialogAction(
          onPressed: isSaving ? null : _save,
          child: Text(t.flashcards.save),
        ),
      ],
    );
  }
}
