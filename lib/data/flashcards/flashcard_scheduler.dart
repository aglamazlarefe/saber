/// Decides when cards are shown, in the style of SM-2.
///
/// Pure functions: the time is always passed in, and only the calendar fields
/// of the local time count for days, so that a day with 23 or 25 hours is
/// still one day.
library;

import 'dart:math';

import 'package:saber/data/flashcards/flashcard.dart';

enum CardAnswer { again, hard, good, easy }

/// How many new cards of a deck are shown per day.
const newCardsPerDay = 20;

/// Studying after midnight still counts for the day before.
const studyDayStartHour = 4;

const maxIntervalDays = 365;
const _minEase = 1.3;
const _easyBonus = 1.3;
const _firstEasyInterval = 4;

/// Minutes until a learning card is shown again.
const _againMinutes = 1;
const _hardMinutes = 6;
const _goodMinutes = 10;

/// The number of the study day at the local time [now].
int studyDayOf(DateTime now) {
  final date = DateTime.utc(now.year, now.month, now.day);
  final day = date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  return now.hour < studyDayStartHour ? day - 1 : day;
}

/// The schedule of a card after it got [answer].
CardSchedule scheduleAfter(
  CardSchedule card,
  CardAnswer answer,
  DateTime now,
) => card.phase == .review
    ? _afterReview(card, answer, now)
    : _afterLearning(card, answer, now);

CardSchedule _afterLearning(
  CardSchedule card,
  CardAnswer answer,
  DateTime now,
) => switch (answer) {
  .again => _learn(card, now, step: 0, minutes: _againMinutes),
  .hard => _learn(card, now, step: card.step, minutes: _hardMinutes),
  .good when card.step == 0 => _learn(
    card,
    now,
    step: 1,
    minutes: _goodMinutes,
  ),
  .good => _review(card, now, interval: 1),
  .easy => _review(card, now, interval: _firstEasyInterval),
};

CardSchedule _afterReview(CardSchedule card, CardAnswer answer, DateTime now) {
  if (answer == .again) {
    return _learn(
      card,
      now,
      step: 1,
      minutes: _goodMinutes,
      ease: card.ease - 0.2,
      lapses: card.lapses + 1,
    );
  }

  final interval = max(1, card.interval);
  // Remembering a card for longer than planned counts as well
  final late = isDueDayPlausible(card, studyDayOf(now))
      ? max(0, studyDayOf(now) - card.dueDay)
      : 0;
  // Each better answer gives a longer interval
  final hard = max(interval + 1, (interval * 1.2).round());
  if (answer == .hard) {
    return _review(card, now, interval: hard, ease: card.ease - 0.15);
  }
  final good = max(hard + 1, ((interval + late / 2) * card.ease).round());
  if (answer == .good) return _review(card, now, interval: good);
  final easy = max(
    good + 1,
    ((interval + late) * card.ease * _easyBonus).round(),
  );
  return _review(card, now, interval: easy, ease: card.ease + 0.15);
}

CardSchedule _learn(
  CardSchedule card,
  DateTime now, {
  required int step,
  required int minutes,
  double? ease,
  int? lapses,
}) => CardSchedule(
  phase: .learning,
  step: step,
  dueAt: now.add(Duration(minutes: minutes)).millisecondsSinceEpoch,
  ease: max(_minEase, ease ?? card.ease),
  lapses: lapses ?? card.lapses,
);

CardSchedule _review(
  CardSchedule card,
  DateTime now, {
  required int interval,
  double? ease,
}) {
  final days = min(interval, maxIntervalDays);
  return CardSchedule(
    phase: .review,
    dueDay: studyDayOf(now) + days,
    interval: days,
    ease: max(_minEase, ease ?? card.ease),
    lapses: card.lapses,
  );
}

/// False if the card was answered while the clock was in the future, or else
/// it might not be shown again for years.
bool isDueDayPlausible(CardSchedule card, int today) =>
    card.dueDay - today <= card.interval;

bool _isReviewDue(CardSchedule card, int today) =>
    card.dueDay <= today || !isDueDayPlausible(card, today);

/// How many cards of a deck are waiting.
typedef DueCounts = ({int learning, int review, int fresh});

extension DueCountsTotal on DueCounts {
  int get total => learning + review + fresh;
}

int newCardsLeft(FlashcardDeck deck, DateTime now) =>
    deck.newDay == studyDayOf(now)
    ? max(0, newCardsPerDay - deck.newCount)
    : newCardsPerDay;

/// The cards to study on the study day of [now]. Cards which are being learned
/// are included even if some minutes are left, so this is stable all day.
DueCounts countDue(FlashcardDeck deck, DateTime now) {
  final today = studyDayOf(now);
  var learning = 0, review = 0, fresh = 0;
  for (final card in deck.cards) {
    switch (card.schedule.phase) {
      case .learning:
        learning++;
      case .review:
        if (_isReviewDue(card.schedule, today)) review++;
      case .fresh:
        fresh++;
    }
  }
  return (
    learning: learning,
    review: review,
    fresh: min(fresh, newCardsLeft(deck, now)),
  );
}

/// The card to show next, or null if the deck is done for today.
///
/// If only cards are left which should wait some more minutes, they are shown
/// right away rather than making the user wait.
Flashcard? nextCard(FlashcardDeck deck, DateTime now) {
  final today = studyDayOf(now);
  Flashcard? learning, review, fresh;
  for (final card in deck.cards) {
    final schedule = card.schedule;
    switch (schedule.phase) {
      case .learning:
        if (learning == null || schedule.dueAt < learning.schedule.dueAt) {
          learning = card;
        }
      case .review:
        if (_isReviewDue(schedule, today) &&
            (review == null || schedule.dueDay < review.schedule.dueDay)) {
          review = card;
        }
      case .fresh:
        fresh ??= card;
    }
  }
  if (newCardsLeft(deck, now) == 0) fresh = null;
  if (learning != null &&
      learning.schedule.dueAt <= now.millisecondsSinceEpoch) {
    return learning;
  }
  return review ?? fresh ?? learning;
}

/// [deck] after [card] got [answer]. Unchanged if the card was deleted.
FlashcardDeck answerCard(
  FlashcardDeck deck,
  String cardId,
  CardAnswer answer,
  DateTime now,
) {
  final card = deck.find(cardId);
  if (card == null) return deck;
  final changed = deck.withCard(
    card.copyWith(schedule: scheduleAfter(card.schedule, answer, now)),
  );
  if (card.schedule.phase != .fresh) return changed;
  final today = studyDayOf(now);
  return changed.copyWith(
    newDay: today,
    newCount: deck.newDay == today ? deck.newCount + 1 : 1,
  );
}

/// Takes back an answer: [before] is the deck from before it. Only the
/// schedule is restored, so that other changes since then are kept.
FlashcardDeck undoAnswer(
  FlashcardDeck deck,
  FlashcardDeck before,
  String cardId,
) {
  final card = deck.find(cardId);
  final old = before.find(cardId);
  if (card == null || old == null) return deck;
  return deck
      .withCard(card.copyWith(schedule: old.schedule))
      .copyWith(newDay: before.newDay, newCount: before.newCount);
}
