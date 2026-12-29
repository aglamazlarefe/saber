import 'dart:math';

/// Limits for everything that adds cards.
abstract final class FlashcardLimits {
  static const maxTextChars = 2000;
  static const maxDeckNameChars = 100;
  static const maxCardsPerDeck = 5000;
}

enum CardPhase {
  /// Never answered.
  fresh,

  /// Shown again on the same day, until it is known.
  learning,

  /// Shown again after some days.
  review,
}

/// When a card is shown next. Only changed by flashcard_scheduler.dart.
class CardSchedule {
  const new({
    this.phase = .fresh,
    this.step = 0,
    this.dueAt = 0,
    this.dueDay = 0,
    this.interval = 0,
    this.ease = initialEase,
    this.lapses = 0,
  });

  factory fromJson(Map<String, Object?> json) {
    final ease = (json['ease'] as num? ?? initialEase).toDouble();
    return CardSchedule(
      phase: .values.byName(json['phase'] as String? ?? CardPhase.fresh.name),
      step: json['step'] as int? ?? 0,
      dueAt: json['dueAt'] as int? ?? 0,
      dueDay: json['dueDay'] as int? ?? 0,
      interval: json['interval'] as int? ?? 0,
      ease: ease.isFinite ? ease : initialEase,
      lapses: json['lapses'] as int? ?? 0,
    );
  }

  static const initialEase = 2.5;

  static const _keys = {
    'phase',
    'step',
    'dueAt',
    'dueDay',
    'interval',
    'ease',
    'lapses',
  };

  final CardPhase phase;

  /// How far a learning card has got.
  final int step;

  /// When a learning card is shown again, in milliseconds since the epoch.
  final int dueAt;

  /// The study day on which a review card is shown again.
  final int dueDay;

  /// The days between the last two reviews.
  final int interval;

  /// How fast the interval grows.
  final double ease;

  /// How often the card was forgotten.
  final int lapses;

  Map<String, Object?> toJson() => {
    'phase': phase.name,
    'step': step,
    'dueAt': dueAt,
    'dueDay': dueDay,
    'interval': interval,
    'ease': ease,
    'lapses': lapses,
  };
}

/// A question and its answer, both plain text.
class Flashcard {
  const new({
    required this.id,
    required this.front,
    required this.back,
    required this.created,
    this.notePath,
    this.pageIndex,
    this.batch,
    this.schedule = const CardSchedule(),
    this._extra = const {},
  });

  factory fromJson(Map<String, Object?> json) => Flashcard(
    id: json['id'] as String,
    front: json['front'] as String,
    back: json['back'] as String,
    created: .fromMillisecondsSinceEpoch(json['created'] as int? ?? 0),
    notePath: json['note'] as String?,
    pageIndex: json['page'] as int?,
    batch: json['batch'] as String?,
    schedule: .fromJson(json),
    extra: _unknown(json, const {..._keys, ...CardSchedule._keys}),
  );

  static const _keys = {
    'id',
    'front',
    'back',
    'created',
    'note',
    'page',
    'batch',
  };

  final String id;
  final String front;
  final String back;
  final DateTime created;

  /// The note this card was made from, e.g. `/Physics/Week 3`.
  final String? notePath;

  /// The page of the note, starting at 0.
  final int? pageIndex;

  /// Set if Claude made this card: the same for all cards added at once.
  final String? batch;

  final CardSchedule schedule;

  /// Fields from a newer version of the app, kept when saving.
  final Map<String, Object?> _extra;

  bool get isFromClaude => batch != null;

  Flashcard copyWith({String? front, String? back, CardSchedule? schedule}) =>
      Flashcard(
        id: id,
        front: front ?? this.front,
        back: back ?? this.back,
        created: created,
        notePath: notePath,
        pageIndex: pageIndex,
        batch: batch,
        schedule: schedule ?? this.schedule,
        extra: _extra,
      );

  Map<String, Object?> toJson() => {
    ..._extra,
    'id': id,
    'front': front,
    'back': back,
    'created': created.millisecondsSinceEpoch,
    'note': ?notePath,
    'page': ?pageIndex,
    'batch': ?batch,
    ...schedule.toJson(),
  };
}

/// Thrown for a deck that was saved by a newer version of the app.
class const NewerDeckException() implements Exception;

class FlashcardDeck {
  const new({
    required this.id,
    required this.name,
    this.cards = const [],
    this.newDay = 0,
    this.newCount = 0,
    this._extra = const {},
  });

  /// Throws if [json] isn't a deck.
  factory fromJson(String id, Object? json) {
    if (json is! Map<String, Object?>) throw const FormatException('No deck');
    final version = json['version'];
    if (version is int && version > currentVersion) {
      throw const NewerDeckException();
    }
    if (version != currentVersion) throw const FormatException('No version');
    return FlashcardDeck(
      id: id,
      name: json['name'] as String,
      cards: [
        for (final card in json['cards'] as List)
          Flashcard.fromJson(card as Map<String, Object?>),
      ],
      newDay: json['newDay'] as int? ?? 0,
      newCount: json['newCount'] as int? ?? 0,
      extra: _unknown(json, _keys),
    );
  }

  static const currentVersion = 1;
  static const _keys = {'version', 'name', 'newDay', 'newCount', 'cards'};

  /// Also the name of the file.
  final String id;
  final String name;
  final List<Flashcard> cards;

  /// The study day which [newCount] is about.
  final int newDay;

  /// How many new cards were started on [newDay].
  final int newCount;

  final Map<String, Object?> _extra;

  Flashcard? find(String cardId) {
    for (final card in cards) {
      if (card.id == cardId) return card;
    }
    return null;
  }

  FlashcardDeck copyWith({
    String? name,
    List<Flashcard>? cards,
    int? newDay,
    int? newCount,
  }) => FlashcardDeck(
    id: id,
    name: name ?? this.name,
    cards: cards ?? this.cards,
    newDay: newDay ?? this.newDay,
    newCount: newCount ?? this.newCount,
    extra: _extra,
  );

  FlashcardDeck withCard(Flashcard changed) => copyWith(
    cards: [
      for (final card in cards)
        if (card.id == changed.id) changed else card,
    ],
  );

  Map<String, Object?> toJson() => {
    ..._extra,
    'version': currentVersion,
    'name': name,
    'newDay': newDay,
    'newCount': newCount,
    'cards': [for (final card in cards) card.toJson()],
  };
}

Map<String, Object?> _unknown(Map<String, Object?> json, Set<String> known) => {
  for (final MapEntry(:key, :value) in json.entries)
    if (!known.contains(key)) key: value,
};

final _random = Random.secure();

/// A random ID for a deck, a card or a batch.
String newFlashcardId() {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return [for (var i = 0; i < 16; i++) chars[_random.nextInt(chars.length)]]
      .join();
}
