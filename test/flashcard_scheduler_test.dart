import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';

void main() {
  final now = DateTime(2026, 12, 29, 10);
  final today = studyDayOf(now);

  CardSchedule review({int interval = 10, int? dueDay, double ease = 2.5}) =>
      CardSchedule(
        phase: .review,
        interval: interval,
        dueDay: dueDay ?? today,
        ease: ease,
      );

  Flashcard card(String id, [CardSchedule schedule = const CardSchedule()]) =>
      Flashcard(
        id: id,
        front: 'f$id',
        back: 'b$id',
        created: now,
        schedule: schedule,
      );

  FlashcardDeck deck(List<Flashcard> cards) =>
      FlashcardDeck(id: 'deck', name: 'Deck', cards: cards);

  int minutesLeft(CardSchedule schedule) =>
      (schedule.dueAt - now.millisecondsSinceEpoch) ~/ 60000;

  group('a new card', () {
    CardSchedule after(CardAnswer answer) =>
        scheduleAfter(const CardSchedule(), answer, now);

    test('stays on the same day unless it is easy', () {
      for (final (answer, minutes, step) in const [
        (CardAnswer.again, 1, 0),
        (CardAnswer.hard, 6, 0),
        (CardAnswer.good, 10, 1),
      ]) {
        final schedule = after(answer);
        expect(schedule.phase, CardPhase.learning, reason: answer.name);
        expect(minutesLeft(schedule), minutes, reason: answer.name);
        expect(schedule.step, step, reason: answer.name);
      }
      final easy = after(.easy);
      expect(easy.phase, CardPhase.review);
      expect(easy.interval, 4);
      expect(easy.dueDay, today + 4);
    });

    test('is due tomorrow after two good answers', () {
      final schedule = scheduleAfter(after(.good), .good, now);
      expect(schedule.phase, CardPhase.review);
      expect(schedule.dueDay, today + 1);
    });

    test('starts over after "again"', () {
      final schedule = scheduleAfter(after(.good), .again, now);
      expect(schedule.step, 0);
      expect(minutesLeft(schedule), 1);
    });
  });

  group('a known card', () {
    test('comes back later the better it was known', () {
      final intervals = [
        for (final answer in CardAnswer.values.skip(1))
          scheduleAfter(review(), answer, now).interval,
      ];
      expect(intervals, [12, 25, 33]);
      expect(scheduleAfter(review(), .hard, now).ease, closeTo(2.35, 1e-9));
      expect(scheduleAfter(review(), .good, now).ease, 2.5);
      expect(scheduleAfter(review(), .easy, now).ease, closeTo(2.65, 1e-9));
    });

    test('is learned again when forgotten', () {
      final forgotten = scheduleAfter(review(), .again, now);
      expect(forgotten.phase, CardPhase.learning);
      expect(forgotten.lapses, 1);
      expect(forgotten.ease, closeTo(2.3, 1e-9));
      expect(minutesLeft(forgotten), 10);
      final relearned = scheduleAfter(forgotten, .good, now);
      expect(relearned.dueDay, today + 1);
      expect(relearned.lapses, 1);
    });

    test('gets a longer interval if it was remembered late', () {
      final late = review(dueDay: today - 10);
      expect(scheduleAfter(late, .good, now).interval, 38);
    });

    test('stays within the limits', () {
      var schedule = review(interval: 1, ease: 1.3);
      for (var i = 0; i < 10; i++) {
        schedule = scheduleAfter(schedule, .hard, now);
        expect(schedule.ease, greaterThanOrEqualTo(1.3));
      }
      for (var i = 0; i < 50; i++) {
        schedule = scheduleAfter(schedule, .easy, now);
      }
      expect(schedule.interval, maxIntervalDays);
      expect(schedule.dueDay, today + maxIntervalDays);
    });

    test('intervals always grow with the answer, even from one day', () {
      final intervals = [
        for (final answer in CardAnswer.values.skip(1))
          scheduleAfter(review(interval: 1, ease: 1.3), answer, now).interval,
      ];
      expect(intervals, [2, 3, 4]);
    });
  });

  group('study days', () {
    test('change at 04:00', () {
      expect(studyDayOf(DateTime(2026, 12, 30, 3, 59)), today);
      expect(studyDayOf(DateTime(2026, 12, 30, 4)), today + 1);
      expect(studyDayOf(DateTime(2027, 1, 1, 0, 30)), today + 2);
    });

    test('are counted by the calendar, also when the clocks change', () {
      // Europe changes the clocks on these days, so that a day has 23 or 25
      // hours. Whatever the time zone of this computer, each is one day.
      for (final start in [DateTime(2026, 3, 27), DateTime(2026, 10, 23)]) {
        final first = studyDayOf(start.copyWith(hour: 12));
        for (var i = 0; i < 6; i++) {
          final day = start.day + i;
          for (final (hour, expected) in [
            (0, i - 1),
            (3, i - 1),
            (4, i),
            (12, i),
            (23, i),
          ]) {
            // Clock fields, as an hour that is skipped can't be made locally
            final time = DateTime.utc(start.year, start.month, day, hour);
            expect(studyDayOf(time), first + expected, reason: '$time');
          }
        }
      }
    });

    test('a card due tomorrow is due after a night with a clock change', () {
      final evening = DateTime(2026, 3, 28, 22);
      final schedule = scheduleAfter(
        const CardSchedule(phase: .learning, step: 1),
        .good,
        evening,
      );
      final cards = deck([card('a', schedule)]);
      expect(nextCard(cards, DateTime(2026, 3, 29, 1)), isNull);
      expect(nextCard(cards, DateTime(2026, 3, 29, 5))?.id, 'a');
    });
  });

  group('the daily limit', () {
    test('allows 20 new cards per deck until the next study day', () {
      var cards = deck([for (var i = 0; i < 30; i++) card('$i')]);
      expect(countDue(cards, now).fresh, 20);
      for (var i = 0; i < 20; i++) {
        cards = answerCard(cards, nextCard(cards, now)!.id, .easy, now);
      }
      expect(nextCard(cards, now), isNull);
      expect(countDue(cards, now).total, 0);

      final night = DateTime(2026, 12, 30, 2);
      expect(nextCard(cards, night), isNull);
      final morning = DateTime(2026, 12, 30, 7);
      expect(countDue(cards, morning).fresh, 10);
      expect(nextCard(cards, morning)?.id, '20');
    });

    test('does not hold back reviews', () {
      final cards = deck([for (var i = 0; i < 50; i++) card('$i', review())])
          .copyWith(newDay: today, newCount: 20);
      expect(countDue(cards, now).review, 50);
    });

    test('counts a card once, however often it is answered', () {
      var cards = deck([card('a')]);
      for (final answer in [CardAnswer.again, CardAnswer.good]) {
        cards = answerCard(cards, 'a', answer, now);
      }
      expect(cards.newCount, 1);
    });
  });

  test('the order is: learning, review, new, then learning ahead', () {
    final waiting = CardSchedule(
      phase: .learning,
      dueAt: now.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
    );
    final ready = CardSchedule(
      phase: .learning,
      dueAt: now.millisecondsSinceEpoch,
    );
    var cards = deck([
      card('new'),
      card('waiting', waiting),
      card('review', review()),
      card('older', review(dueDay: today - 3)),
      card('later', review(dueDay: today + 1)),
      card('ready', ready),
    ]);
    expect(countDue(cards, now), (learning: 2, review: 2, fresh: 1));
    for (final expected in ['ready', 'older', 'review', 'new', 'waiting']) {
      expect(nextCard(cards, now)?.id, expected);
      cards = answerCard(cards, expected, .easy, now);
    }
    expect(nextCard(cards, now), isNull);
  });

  test('a card answered with a wrong clock is not lost for years', () {
    final future = DateTime(2031);
    final wrong = answerCard(deck([card('a')]), 'a', .easy, future);
    expect(nextCard(wrong, now)?.id, 'a');
    final fixed = answerCard(wrong, 'a', .good, now);
    expect(fixed.cards.single.schedule.dueDay, today + 10);
    expect(newCardsLeft(wrong, now), newCardsPerDay);
  });

  test('undo restores the schedule and the limit but keeps edits', () {
    final before = deck([card('a'), card('b')]);
    var after = answerCard(before, 'a', .easy, now);
    after = after.withCard(after.find('a')!.copyWith(front: 'edited'));
    final undone = undoAnswer(after, before, 'a');
    expect(undone.find('a')!.front, 'edited');
    expect(undone.find('a')!.schedule.phase, CardPhase.fresh);
    expect(undone.newCount, 0);

    final deleted = after.copyWith(cards: [after.find('b')!]);
    expect(undoAnswer(deleted, before, 'a'), same(deleted));
    expect(answerCard(deleted, 'a', .good, now), same(deleted));
  });
}
