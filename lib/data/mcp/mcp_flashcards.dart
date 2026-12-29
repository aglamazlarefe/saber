import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_markdown.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';

typedef McpCreatedCards = ({String deckName, int count});

/// Adds flashcards for the AI connection. It can't change or delete any.
class McpFlashcardCreator {
  new({
    required this.access,
    required this.listNotes,
    required this.isAllowed,
    this.onCreated,
    this._now = DateTime.now,
  });

  static final log = Logger('McpFlashcardCreator');

  static const maxCardsPerCall = 100;
  static const maxCardsPerHour = 1000;
  static const _maxPage = 100000;

  /// Read on each call, so changes in the app apply at once.
  final McpAccess Function() access;

  /// Note paths (without extension) to modified times.
  final Future<Map<String, DateTime>> Function() listNotes;

  /// Whether the user lets Claude add flashcards. Read on each call.
  final bool Function() isAllowed;

  final void Function(McpCreatedCards created)? onCreated;
  final DateTime Function() _now;

  /// When cards were added in the last hour.
  final _created = <({DateTime time, int count})>[];

  late final tool = McpToolDef(
    name: 'create_flashcards',
    description:
        'Add flashcards to a deck, which the user then reviews with spaced '
        'repetition. The deck is created if there is none with this name. It '
        'can\'t change or delete cards; exact duplicates in the deck are '
        'skipped. Put one fact on each card, with a short answer. Write in '
        'the language of the user. Limits: $maxCardsPerCall cards per call '
        'and $maxCardsPerHour per hour.',
    inputSchema: const {
      'type': 'object',
      'properties': {
        'deck': {
          'type': 'string',
          'minLength': 1,
          'maxLength': FlashcardLimits.maxDeckNameChars,
          'description': 'Name of the deck, e.g. Biology.',
        },
        'cards': {
          'type': 'array',
          'minItems': 1,
          'maxItems': maxCardsPerCall,
          'items': {
            'type': 'object',
            'properties': {
              'front': {
                'type': 'string',
                'minLength': 1,
                'maxLength': FlashcardLimits.maxTextChars,
                'description': 'The question, as plain text (no Markdown).',
              },
              'back': {
                'type': 'string',
                'minLength': 1,
                'maxLength': FlashcardLimits.maxTextChars,
                'description': 'The answer, as plain text (no Markdown).',
              },
              'note_path': {
                'type': 'string',
                'description':
                    'Path of the note this is from, so that the user can '
                    'open it from the card.',
              },
              'page': {
                'type': 'integer',
                'minimum': 1,
                'description': 'Page of the note, as in read_note.',
              },
            },
            'required': ['front', 'back'],
            'additionalProperties': false,
          },
        },
      },
      'required': ['deck', 'cards'],
      'additionalProperties': false,
    },
    readOnly: false,
    isEnabled: isAllowed,
    handler: create,
  );

  Future<Object?> create(Map<String, Object?> args) async {
    _checkAllowed();
    final deckName = _checkDeckName(args['deck']);
    final items = args['cards'];
    if (items is! List || items.isEmpty || items.length > maxCardsPerCall) {
      throw const McpToolError(
        '"cards" must hold 1 to $maxCardsPerCall items.',
      );
    }

    final notes = items.any((item) => item is Map && item['note_path'] != null)
        ? await listNotes()
        : const <String, DateTime>{};
    final batch = newFlashcardId();
    final cards = <Flashcard>[];
    final rejected = <Map<String, Object?>>[];
    for (final (index, item) in items.indexed) {
      try {
        cards.add(_parseCard(item, batch, notes));
      } on McpToolError catch (e) {
        rejected.add({'card': index + 1, 'reason': e.message});
      }
    }

    var added = const <Flashcard>[];
    FlashcardDeck? deck;
    if (cards.isNotEmpty) {
      try {
        deck = await FlashcardStore.instance.updateByName(deckName, (deck) {
          // The settings may have changed while this waited for its turn
          _checkAllowed();
          final access = this.access();
          if (cards.any(
            (card) => card.notePath != null && !access.allows(card.notePath!),
          )) {
            throw const McpToolError(_noteNotFound);
          }
          added = _withoutDuplicates(deck, cards);
          if (added.isEmpty) return deck;
          _checkRate(added.length);
          if (deck.cards.length + added.length >
              FlashcardLimits.maxCardsPerDeck) {
            throw const McpToolError(
              'This deck is full. Use another deck name.',
            );
          }
          return deck.copyWith(cards: [...deck.cards, ...added]);
        });
      } on McpToolError {
        rethrow;
      } catch (e) {
        log.warning('Failed to add flashcards: ${e.runtimeType}');
        throw const McpToolError('The flashcards could not be saved.');
      }
    }
    if (deck != null && added.isNotEmpty) {
      _created.add((time: _now(), count: added.length));
      log.info('Added ${added.length} flashcards');
      onCreated?.call((deckName: deck.name, count: added.length));
    }
    return {
      'deck': deck?.name ?? deckName,
      'added': added.length,
      'skippedDuplicates': cards.length - added.length,
      if (rejected.isNotEmpty) 'rejected': rejected,
    };
  }

  void _checkAllowed() {
    if (!isAllowed()) {
      throw const McpToolError('The user turned off creating flashcards.');
    }
  }

  void _checkRate(int count) {
    final hourAgo = _now().subtract(const Duration(hours: 1));
    _created.removeWhere((entry) => entry.time.isBefore(hourAgo));
    final recent = _created.fold(0, (sum, entry) => sum + entry.count);
    if (recent + count > maxCardsPerHour) {
      throw const McpToolError(
        'Too many new flashcards. At most $maxCardsPerHour can be added per '
        'hour. Try again later.',
      );
    }
  }

  static const _noteNotFound = 'Note not found.';

  static String _checkDeckName(Object? raw) {
    if (raw is! String) throw const McpToolError('"deck" is required.');
    final name = McpMarkdown.clean(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isEmpty) throw const McpToolError('"deck" is required.');
    if (name.length > FlashcardLimits.maxDeckNameChars) {
      throw const McpToolError(
        '"deck" is too long. Use at most ${FlashcardLimits.maxDeckNameChars} '
        'characters.',
      );
    }
    return name;
  }

  Flashcard _parseCard(
    Object? item,
    String batch,
    Map<String, DateTime> notes,
  ) {
    if (item is! Map) throw const McpToolError('A card must be an object.');
    String text(String key) {
      final raw = item[key];
      final text = raw is String ? McpMarkdown.clean(raw).trim() : '';
      if (text.isEmpty) throw McpToolError('"$key" is required.');
      if (text.length > FlashcardLimits.maxTextChars) {
        throw McpToolError(
          '"$key" is too long. Use at most ${FlashcardLimits.maxTextChars} '
          'characters.',
        );
      }
      return text;
    }

    final rawPath = item['note_path'];
    final rawPage = item['page'];
    String? notePath;
    if (rawPath != null) {
      // Hidden, trashed and missing notes can't be told apart
      final normalised = rawPath is String
          ? McpAccess.normalisePath(rawPath)
          : null;
      if (normalised != null) {
        notePath = McpAccess.stripNoteExtension(normalised);
      }
      if (notePath == null ||
          !access().allows(notePath) ||
          !notes.containsKey(notePath)) {
        throw const McpToolError(_noteNotFound);
      }
    }
    if (rawPage != null) {
      if (rawPage is! int || rawPage < 1 || rawPage > _maxPage) {
        throw const McpToolError('"page" must be an integer of 1 or more.');
      }
      if (notePath == null) {
        throw const McpToolError('"page" needs a "note_path".');
      }
    }
    return Flashcard(
      id: newFlashcardId(),
      front: text('front'),
      back: text('back'),
      created: _now(),
      notePath: notePath,
      pageIndex: rawPage is int ? rawPage - 1 : null,
      batch: batch,
    );
  }

  static List<Flashcard> _withoutDuplicates(
    FlashcardDeck deck,
    List<Flashcard> cards,
  ) {
    final known = {for (final card in deck.cards) (card.front, card.back)};
    return [
      for (final card in cards)
        if (known.add((card.front, card.back))) card,
    ];
  }
}

/// Tells the user about new cards once the app is visible, as Claude Code is
/// usually in front while it adds them.
class McpCreatedCardsNotice {
  /// Shows a message about new cards. Set by the app.
  void Function(McpCreatedCards created)? showMessage;

  final _waiting = <String, int>{};
  AppLifecycleListener? _lifecycleListener;

  void add(McpCreatedCards created) {
    _waiting.update(
      created.deckName,
      (count) => count + created.count,
      ifAbsent: () => created.count,
    );
    switch (WidgetsBinding.instance.lifecycleState) {
      case null || .resumed || .inactive:
        onAppShown();
      default:
        _lifecycleListener ??= AppLifecycleListener(onShow: onAppShown);
    }
  }

  @visibleForTesting
  void onAppShown() {
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    final waiting = {..._waiting};
    _waiting.clear();
    for (final MapEntry(:key, :value) in waiting.entries) {
      showMessage?.call((deckName: key, count: value));
    }
  }
}
