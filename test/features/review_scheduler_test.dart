import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/review/review_scheduler.dart';

import '../support/support.dart';

void main() {
  group('DefaultReviewScheduler 04:00 boundary & calendar due calculation', () {
    const scheduler = DefaultReviewScheduler();

    test('splits logical day strictly at local 03:59:59.999 vs 04:00:00.000 / 04:01', () {
      final beforeRollover = DateTime(2026, 11, 26, 3, 59, 59, 999);
      final exactRollover = DateTime(2026, 11, 26, 4, 0, 0, 0);
      final afterRollover = DateTime(2026, 11, 26, 4, 1, 0, 0);

      expect(scheduler.logicalDayStart(beforeRollover), DateTime(2026, 11, 25, 4));
      expect(scheduler.logicalDayKey(beforeRollover), 20261125);

      expect(scheduler.logicalDayStart(exactRollover), DateTime(2026, 11, 26, 4));
      expect(scheduler.logicalDayKey(exactRollover), 20261126);

      expect(scheduler.logicalDayStart(afterRollover), DateTime(2026, 11, 26, 4));
      expect(scheduler.logicalDayKey(afterRollover), 20261126);
    });

    test('handles 02:00 late-night evaluation with previous-day start and next-04:00 due', () {
      final twoAm = DateTime(2026, 11, 26, 2, 0);

      expect(scheduler.logicalDayStart(twoAm), DateTime(2026, 11, 25, 4));
      expect(scheduler.logicalDayKey(twoAm), 20261125);

      // Learning card evaluated at 02:00 gets dueAtMs = 2026-11-25 04:00,
      // so it remains immediately due rather than scheduled into the future.
      final firstStep = scheduler.applyRating(
        cardId: 'card-late',
        currentState: null,
        rating: Rating.remembered,
        now: twoAm,
      );
      expect(
        firstStep.nextState.dueAtMs,
        DateTime(2026, 11, 25, 4).millisecondsSinceEpoch,
      );
      expect(firstStep.nextState.isDueAt(twoAm.millisecondsSinceEpoch), isTrue);

      // Graduating with 1-day interval at 2026-11-26 02:00 (logical day 11-25)
      // schedules next due at 2026-11-26 04:00.
      final nextDayDueMs = scheduler.computeNextDueAtMs(twoAm, 1);
      expect(nextDayDueMs, DateTime(2026, 11, 26, 4).millisecondsSinceEpoch);

      // Late-evening 23:50 evaluation on 11-26 schedules 1-day due at 11-27 04:00.
      final lateEvening = DateTime(2026, 11, 26, 23, 50);
      expect(
        scheduler.computeNextDueAtMs(lateEvening, 1),
        DateTime(2026, 11, 27, 4).millisecondsSinceEpoch,
      );
    });

    test('normalizes UTC DateTime inputs to local timezone before computing 04:00 day', () {
      final localSample = DateTime(2026, 11, 26, 3, 30);
      final utcEquivalent = localSample.toUtc();

      expect(scheduler.logicalDayStart(utcEquivalent), DateTime(2026, 11, 25, 4));
      expect(scheduler.logicalDayKey(utcEquivalent), 20261125);
      expect(
        scheduler.computeNextDueAtMs(utcEquivalent, 3),
        DateTime(2026, 11, 28, 4).millisecondsSinceEpoch,
      );
    });

    test('handles month, leap-year, and year boundaries via calendar constructors', () {
      // Non-leap March 1 02:00 -> Feb 28 04:00
      final nonLeapMarch1Early = DateTime(2026, 3, 1, 2, 0);
      expect(scheduler.logicalDayStart(nonLeapMarch1Early), DateTime(2026, 2, 28, 4));
      expect(scheduler.logicalDayKey(nonLeapMarch1Early), 20260228);

      // Leap year March 1 02:00 -> Feb 29 04:00
      final leapMarch1Early = DateTime(2028, 3, 1, 2, 0);
      expect(scheduler.logicalDayStart(leapMarch1Early), DateTime(2028, 2, 29, 4));
      expect(scheduler.logicalDayKey(leapMarch1Early), 20280229);

      // New Year's Day 03:59:59.999 -> Dec 31 of previous year 04:00
      final newYearEarly = DateTime(2027, 1, 1, 3, 59, 59, 999);
      expect(scheduler.logicalDayStart(newYearEarly), DateTime(2026, 12, 31, 4));
      expect(scheduler.logicalDayKey(newYearEarly), 20261231);
      expect(
        scheduler.computeNextDueAtMs(newYearEarly, 1),
        DateTime(2027, 1, 1, 4).millisecondsSinceEpoch,
      );

      // Forward cross-month and cross-year intervals preserve exact 04:00:00.000 local time.
      final jan31 = DateTime(2026, 1, 31, 10, 0);
      final janPlus1 = DateTime.fromMillisecondsSinceEpoch(
        scheduler.computeNextDueAtMs(jan31, 1),
      );
      final janPlus30 = DateTime.fromMillisecondsSinceEpoch(
        scheduler.computeNextDueAtMs(jan31, 30),
      );
      expect(janPlus1, DateTime(2026, 2, 1, 4));
      expect(janPlus30, DateTime(2026, 3, 2, 4));

      final dec20 = DateTime(2026, 12, 20, 21, 15);
      final decPlus14 = DateTime.fromMillisecondsSinceEpoch(
        scheduler.computeNextDueAtMs(dec20, 14),
      );
      final decPlus30 = DateTime.fromMillisecondsSinceEpoch(
        scheduler.computeNextDueAtMs(dec20, 30),
      );
      expect(decPlus14, DateTime(2027, 1, 3, 4));
      expect(decPlus30, DateTime(2027, 1, 19, 4));
      expect(decPlus30.hour, 4);
      expect(decPlus30.minute, 0);
      expect(decPlus30.second, 0);
      expect(decPlus30.millisecond, 0);
    });
  });

  group('DefaultReviewScheduler 4x daily learning & graduation', () {
    test('graduates a new card after 4 consecutive remembered ratings to next day 04:00', () {
      final clock = FakeClock(DateTime(2026, 11, 26, 9, 0));
      final scheduler = DefaultReviewScheduler(clock: clock);

      CardReviewState? state;

      // Step 1/4: newCard -> learningRemaining = 3
      final d1 = scheduler.applyRatingAtClock(
        cardId: 'c1',
        currentState: state,
        rating: Rating.remembered,
      );
      expect(d1.phaseBefore, ReviewPhase.newCard);
      expect(d1.prevStreak, 0);
      expect(d1.newStreak, 0);
      expect(d1.prevLearningRemaining, 4);
      expect(d1.newLearningRemaining, 3);
      expect(d1.scheduledDueAtMs, isNull);
      expect(d1.reinsertInSession, isTrue);
      state = d1.nextState;
      expect(state.learningRemaining, 3);
      expect(state.learningDayKey, 20261126);
      expect(state.dueAtMs, DateTime(2026, 11, 26, 4).millisecondsSinceEpoch);
      expect(state.currentLearningStep(20261126), 2);

      // Step 2/4: learning -> learningRemaining = 2
      clock.advance(const Duration(minutes: 1));
      final d2 = scheduler.applyRatingAtClock(
        cardId: 'c1',
        currentState: state,
        rating: Rating.remembered,
      );
      expect(d2.phaseBefore, ReviewPhase.learning);
      expect(d2.prevLearningRemaining, 3);
      expect(d2.newLearningRemaining, 2);
      expect(d2.scheduledDueAtMs, isNull);
      expect(d2.reinsertInSession, isTrue);
      state = d2.nextState;
      expect(state.currentLearningStep(20261126), 3);

      // Step 3/4: learning -> learningRemaining = 1
      clock.advance(const Duration(minutes: 1));
      final d3 = scheduler.applyRatingAtClock(
        cardId: 'c1',
        currentState: state,
        rating: Rating.remembered,
      );
      expect(d3.phaseBefore, ReviewPhase.learning);
      expect(d3.prevLearningRemaining, 2);
      expect(d3.newLearningRemaining, 1);
      expect(d3.scheduledDueAtMs, isNull);
      expect(d3.reinsertInSession, isTrue);
      state = d3.nextState;
      expect(state.currentLearningStep(20261126), 4);

      // Step 4/4: graduates -> streak = 1, intervalDays = 1, due tomorrow 04:00
      clock.advance(const Duration(minutes: 1));
      final d4 = scheduler.applyRatingAtClock(
        cardId: 'c1',
        currentState: state,
        rating: Rating.remembered,
      );
      final expectedTomorrow0400 = DateTime(2026, 11, 27, 4).millisecondsSinceEpoch;
      expect(d4.phaseBefore, ReviewPhase.learning);
      expect(d4.prevStreak, 0);
      expect(d4.newStreak, 1);
      expect(d4.prevLearningRemaining, 1);
      expect(d4.newLearningRemaining, 0);
      expect(d4.scheduledDueAtMs, expectedTomorrow0400);
      expect(d4.reinsertInSession, isFalse);

      state = d4.nextState;
      expect(state.streak, 1);
      expect(state.intervalDays, 1);
      expect(state.learningRemaining, 0);
      expect(state.learningDayKey, isNull);
      expect(state.dueAtMs, expectedTomorrow0400);
      expect(state.totalReviews, 4);
      expect(state.lapseCount, 0);
      expect(state.currentLearningStep(20261126), isNull);
    });

    test('forgot on new card or mid-learning resets remaining reps to 4 without incrementing lapseCount', () {
      final clock = FakeClock(DateTime(2026, 11, 26, 14, 0));
      final scheduler = DefaultReviewScheduler(clock: clock);

      // Forgot immediately on new card -> learningRemaining = 4, lapseCount = 0
      final firstForgot = scheduler.applyRatingAtClock(
        cardId: 'c-reset',
        currentState: null,
        rating: Rating.forgot,
      );
      expect(firstForgot.phaseBefore, ReviewPhase.newCard);
      expect(firstForgot.prevLearningRemaining, 4);
      expect(firstForgot.newLearningRemaining, 4);
      expect(firstForgot.nextState.lapseCount, 0);
      expect(firstForgot.nextState.streak, 0);
      expect(firstForgot.scheduledDueAtMs, isNull);
      expect(firstForgot.reinsertInSession, isTrue);

      var state = firstForgot.nextState;

      // Remember 3 times so only 1 rep remains (4 -> 3 -> 2 -> 1).
      for (var i = 0; i < 3; i++) {
        clock.advance(const Duration(seconds: 30));
        state = scheduler
            .applyRatingAtClock(
              cardId: 'c-reset',
              currentState: state,
              rating: Rating.remembered,
            )
            .nextState;
      }
      expect(state.learningRemaining, 1);
      expect(state.lapseCount, 0);

      // Forgot after 3rd remembered -> resets back to 4, lapseCount stays 0.
      clock.advance(const Duration(seconds: 30));
      final midForgot = scheduler.applyRatingAtClock(
        cardId: 'c-reset',
        currentState: state,
        rating: Rating.forgot,
      );
      expect(midForgot.phaseBefore, ReviewPhase.learning);
      expect(midForgot.prevLearningRemaining, 1);
      expect(midForgot.newLearningRemaining, 4);
      expect(midForgot.nextState.learningRemaining, 4);
      expect(midForgot.nextState.lapseCount, 0);
      expect(midForgot.nextState.streak, 0);
      expect(midForgot.scheduledDueAtMs, isNull);
      expect(midForgot.reinsertInSession, isTrue);
      state = midForgot.nextState;

      // Must answer remembered 4 full times afterward to graduate.
      for (var step = 1; step <= 3; step++) {
        clock.advance(const Duration(seconds: 30));
        final d = scheduler.applyRatingAtClock(
          cardId: 'c-reset',
          currentState: state,
          rating: Rating.remembered,
        );
        expect(d.reinsertInSession, isTrue);
        expect(d.nextState.learningRemaining, 4 - step);
        state = d.nextState;
      }

      clock.advance(const Duration(seconds: 30));
      final grad = scheduler.applyRatingAtClock(
        cardId: 'c-reset',
        currentState: state,
        rating: Rating.remembered,
      );
      expect(grad.reinsertInSession, isFalse);
      expect(grad.nextState.learningRemaining, 0);
      expect(grad.nextState.streak, 1);
      expect(grad.nextState.lapseCount, 0);
      expect(grad.nextState.totalReviews, 9);
    });
  });

  group('DefaultReviewScheduler cross-04:00 unfinished learning rollover', () {
    test('rolls over unfinished learning card to 4 reps after 04:00 and first forgot does not increment lapseCount', () {
      final clock = FakeClock(DateTime(2026, 11, 26, 22, 0));
      final scheduler = DefaultReviewScheduler(clock: clock);

      // Complete 3 of 4 reps on 2026-11-26 (1 rep remaining).
      CardReviewState? state;
      for (var i = 0; i < 3; i++) {
        state = scheduler
            .applyRatingAtClock(
              cardId: 'c-roll',
              currentState: state,
              rating: Rating.remembered,
            )
            .nextState;
        clock.advance(const Duration(minutes: 2));
      }
      expect(state!.learningRemaining, 1);
      expect(state.learningDayKey, 20261126);

      // At 2026-11-27 03:59:59.999 (still same logical day 20261126), no rollover occurs.
      final before4Am = DateTime(2026, 11, 27, 3, 59, 59, 999);
      final unchanged = scheduler.normalizeForToday(state, before4Am);
      expect(unchanged, same(state));
      expect(unchanged.learningRemaining, 1);

      // Cross 04:00 into logical day 20261127 -> resets learningRemaining to 4,
      // keeps streak and lapseCount intact.
      clock.setNow(DateTime(2026, 11, 27, 8, 30));
      final rolled = scheduler.normalizeForCurrentDay(state);
      expect(rolled.learningRemaining, 4);
      expect(rolled.learningDayKey, 20261127);
      expect(rolled.streak, state.streak);
      expect(rolled.lapseCount, 0);
      expect(rolled.totalReviews, state.totalReviews);
      expect(rolled.lastReviewedAtMs, state.lastReviewedAtMs);
      expect(rolled.dueAtMs, DateTime(2026, 11, 27, 4).millisecondsSinceEpoch);

      // Directly evaluating forgot on the unnormalized state after crossing 04:00:
      // normalizes first (prevLearningRemaining = 4) and does NOT increment lapseCount.
      final forgotAfterRollover = scheduler.applyRatingAtClock(
        cardId: 'c-roll',
        currentState: state,
        rating: Rating.forgot,
      );
      expect(forgotAfterRollover.phaseBefore, ReviewPhase.learning);
      expect(forgotAfterRollover.prevLearningRemaining, 4);
      expect(forgotAfterRollover.newLearningRemaining, 4);
      expect(forgotAfterRollover.nextState.learningDayKey, 20261127);
      expect(forgotAfterRollover.nextState.lapseCount, 0);
      expect(forgotAfterRollover.nextState.streak, 0);
      expect(forgotAfterRollover.reinsertInSession, isTrue);

      // Directly evaluating remembered on the unnormalized state after crossing 04:00:
      // transitions 4 -> 3 rather than graduating from yesterday's 1.
      final rememberedAfterRollover = scheduler.applyRatingAtClock(
        cardId: 'c-roll',
        currentState: state,
        rating: Rating.remembered,
      );
      expect(rememberedAfterRollover.phaseBefore, ReviewPhase.learning);
      expect(rememberedAfterRollover.prevLearningRemaining, 4);
      expect(rememberedAfterRollover.newLearningRemaining, 3);
      expect(rememberedAfterRollover.reinsertInSession, isTrue);
    });

    test('preserves existing streak and lapseCount on normalizeForToday and learning forgot', () {
      const scheduler = DefaultReviewScheduler();
      final stateFromYesterday = CardReviewState(
        cardId: 'c-preserve',
        streak: 2,
        intervalDays: 3,
        dueAtMs: DateTime(2026, 11, 25, 4).millisecondsSinceEpoch,
        learningRemaining: 2,
        learningDayKey: 20261125,
        lastReviewedAtMs: DateTime(2026, 11, 25, 20).millisecondsSinceEpoch,
        totalReviews: 10,
        lapseCount: 3,
      );

      final now = DateTime(2026, 11, 26, 9, 0);
      final normalized = scheduler.normalizeForToday(stateFromYesterday, now);
      expect(normalized.learningRemaining, 4);
      expect(normalized.learningDayKey, 20261126);
      expect(normalized.streak, 2);
      expect(normalized.lapseCount, 3);

      final afterForgot = scheduler.applyRating(
        cardId: 'c-preserve',
        currentState: stateFromYesterday,
        rating: Rating.forgot,
        now: now,
      );
      expect(afterForgot.prevStreak, 2);
      expect(afterForgot.newStreak, 2);
      expect(afterForgot.nextState.streak, 2);
      expect(afterForgot.nextState.lapseCount, 3);
      expect(afterForgot.nextState.learningRemaining, 4);
    });
  });

  group('DefaultReviewScheduler graduated interval ladder & lapse relearning', () {
    test('walks the full 1 -> 3 -> 7 -> 14 -> 30 -> 30 day ladder and caps at 30', () {
      final clock = FakeClock(DateTime(2026, 11, 1, 10, 0));
      final scheduler = DefaultReviewScheduler(clock: clock);

      // Graduate new card on 2026-11-01 -> streak = 1, interval = 1 day (due 11-02 04:00)
      CardReviewState? state;
      for (var i = 0; i < 4; i++) {
        state = scheduler
            .applyRatingAtClock(
              cardId: 'c-ladder',
              currentState: state,
              rating: Rating.remembered,
            )
            .nextState;
      }
      expect(state!.streak, 1);
      expect(state.intervalDays, 1);
      expect(state.dueAtMs, DateTime(2026, 11, 2, 4).millisecondsSinceEpoch);

      const expectedIntervalsAfterGrad = <int>[3, 7, 14, 30, 30, 30];
      for (var i = 0; i < expectedIntervalsAfterGrad.length; i++) {
        // Move clock to due morning at 09:00 local.
        final dueDate = DateTime.fromMillisecondsSinceEpoch(state!.dueAtMs);
        clock.setNow(DateTime(dueDate.year, dueDate.month, dueDate.day, 9, 0));

        final decision = scheduler.applyRatingAtClock(
          cardId: 'c-ladder',
          currentState: state,
          rating: Rating.remembered,
        );
        final expectedInterval = expectedIntervalsAfterGrad[i];
        final expectedStreak = i + 2;
        final expectedDueMs = DateTime(
          dueDate.year,
          dueDate.month,
          dueDate.day + expectedInterval,
          4,
        ).millisecondsSinceEpoch;

        expect(decision.phaseBefore, ReviewPhase.review);
        expect(decision.prevStreak, expectedStreak - 1);
        expect(decision.newStreak, expectedStreak);
        expect(decision.prevLearningRemaining, 0);
        expect(decision.newLearningRemaining, 0);
        expect(decision.scheduledDueAtMs, expectedDueMs);
        expect(decision.reinsertInSession, isFalse);

        state = decision.nextState;
        expect(state.streak, expectedStreak);
        expect(state.intervalDays, expectedInterval);
        expect(state.dueAtMs, expectedDueMs);
        expect(state.learningRemaining, 0);
        expect(state.learningDayKey, isNull);
        expect(state.lapseCount, 0);
      }
    });

    test('forgot on due graduated card clears streak, increments lapseCount once, and restarts from 1-day ladder after 4x relearn', () {
      final clock = FakeClock(DateTime(2026, 11, 26, 10, 0));
      final scheduler = DefaultReviewScheduler(clock: clock);

      // Start with a graduated card at streak = 4 (14-day interval) due today.
      var state = CardReviewState(
        cardId: 'c-lapse',
        streak: 4,
        intervalDays: 14,
        dueAtMs: DateTime(2026, 11, 26, 4).millisecondsSinceEpoch,
        learningRemaining: 0,
        learningDayKey: null,
        lastReviewedAtMs: DateTime(2026, 11, 12, 10).millisecondsSinceEpoch,
        totalReviews: 7,
        lapseCount: 0,
      );

      // Graduated review forgot -> streak = 0, lapseCount = 1, learningRemaining = 4
      final lapseDecision = scheduler.applyRatingAtClock(
        cardId: 'c-lapse',
        currentState: state,
        rating: Rating.forgot,
      );
      expect(lapseDecision.phaseBefore, ReviewPhase.review);
      expect(lapseDecision.prevStreak, 4);
      expect(lapseDecision.newStreak, 0);
      expect(lapseDecision.prevLearningRemaining, 0);
      expect(lapseDecision.newLearningRemaining, 4);
      expect(lapseDecision.scheduledDueAtMs, isNull);
      expect(lapseDecision.reinsertInSession, isTrue);

      state = lapseDecision.nextState;
      expect(state.streak, 0);
      expect(state.intervalDays, 0);
      expect(state.lapseCount, 1);
      expect(state.learningRemaining, 4);
      expect(state.learningDayKey, 20261126);
      expect(state.dueAtMs, DateTime(2026, 11, 26, 4).millisecondsSinceEpoch);

      // Another forgot on the same day while relearning must NOT increment lapseCount again.
      clock.advance(const Duration(minutes: 1));
      final secondForgotSameDay = scheduler.applyRatingAtClock(
        cardId: 'c-lapse',
        currentState: state,
        rating: Rating.forgot,
      );
      expect(secondForgotSameDay.phaseBefore, ReviewPhase.learning);
      expect(secondForgotSameDay.nextState.lapseCount, 1);
      expect(secondForgotSameDay.nextState.learningRemaining, 4);
      state = secondForgotSameDay.nextState;

      // Complete 4 remembered reps today -> re-graduates at 1-day interval (streak = 1).
      for (var i = 0; i < 4; i++) {
        clock.advance(const Duration(minutes: 1));
        state = scheduler
            .applyRatingAtClock(
              cardId: 'c-lapse',
              currentState: state,
              rating: Rating.remembered,
            )
            .nextState;
      }
      expect(state.streak, 1);
      expect(state.intervalDays, 1);
      expect(state.learningRemaining, 0);
      expect(state.learningDayKey, isNull);
      expect(state.lapseCount, 1);
      expect(state.dueAtMs, DateTime(2026, 11, 27, 4).millisecondsSinceEpoch);

      // Next day due review remembered -> advances to 3-day step (streak = 2).
      clock.setNow(DateTime(2026, 11, 27, 9, 0));
      final nextDayReview = scheduler.applyRatingAtClock(
        cardId: 'c-lapse',
        currentState: state,
        rating: Rating.remembered,
      );
      expect(nextDayReview.phaseBefore, ReviewPhase.review);
      expect(nextDayReview.newStreak, 2);
      expect(nextDayReview.nextState.intervalDays, 3);
      expect(
        nextDayReview.nextState.dueAtMs,
        DateTime(2026, 11, 30, 4).millisecondsSinceEpoch,
      );
      expect(nextDayReview.nextState.lapseCount, 1);
    });
  });

  group('DefaultReviewScheduler practice mode queue progression', () {
    const scheduler = DefaultReviewScheduler();

    test('reappends once on first forgot and dequeues on remembered or second forgot', () {
      const freshItem = ReviewQueueItem(cardId: 'p-1', practiceLapsed: false);

      // Remembered on fresh item -> dequeued immediately.
      final passFresh = scheduler.applyPracticeRating(
        item: freshItem,
        rating: Rating.remembered,
      );
      expect(passFresh.reappendToTail, isFalse);
      expect(passFresh.nextItem, isNull);

      // First forgot on fresh item -> reappend to tail with practiceLapsed = true.
      final firstForgot = scheduler.applyPracticeRating(
        item: freshItem,
        rating: Rating.forgot,
      );
      expect(firstForgot.reappendToTail, isTrue);
      expect(
        firstForgot.nextItem,
        const ReviewQueueItem(cardId: 'p-1', practiceLapsed: true),
      );
      // Original item remains unmutated.
      expect(freshItem.practiceLapsed, isFalse);

      final lapsedItem = firstForgot.nextItem!;

      // Remembered on lapsed item -> dequeued.
      final passAfterLapse = scheduler.applyPracticeRating(
        item: lapsedItem,
        rating: Rating.remembered,
      );
      expect(passAfterLapse.reappendToTail, isFalse);
      expect(passAfterLapse.nextItem, isNull);

      // Second forgot on already-lapsed item -> dequeued (no infinite loop).
      final secondForgot = scheduler.applyPracticeRating(
        item: lapsedItem,
        rating: Rating.forgot,
      );
      expect(secondForgot.reappendToTail, isFalse);
      expect(secondForgot.nextItem, isNull);
    });

    test('integrates with reviewSchedulerProvider and produces zero state writes in practice session', () async {
      final clock = FakeClock(DateTime(2026, 11, 26, 15, 0));
      final scheduler = DefaultReviewScheduler(clock: clock);
      final deckRepo = InMemoryDeckRepository(clock: clock);
      final reviewRepo = InMemoryReviewRepository(
        deckRepo: deckRepo,
        clock: clock,
        scheduler: scheduler,
      );
      addTearDown(deckRepo.dispose);
      addTearDown(reviewRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          reviewSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(reviewSchedulerProvider).logicalDayKey(clock.now()),
        20261126,
      );

      final deck = await deckRepo.createDeck(name: 'Practice Deck');
      final card1 = await deckRepo.saveCard(
        SaveCardInput(deckId: deck.id, front: 'Q1', back: 'A1'),
      );
      final card2 = await deckRepo.saveCard(
        SaveCardInput(deckId: deck.id, front: 'Q2', back: 'A2'),
      );

      // Seed an existing graduated state on card2 to verify it stays untouched.
      final existingState = CardReviewState(
        cardId: card2.id,
        streak: 3,
        intervalDays: 7,
        dueAtMs: DateTime(2026, 12, 3, 4).millisecondsSinceEpoch,
        learningRemaining: 0,
        lastReviewedAtMs: DateTime(2026, 11, 26, 10).millisecondsSinceEpoch,
        totalReviews: 6,
        lapseCount: 1,
      );
      deckRepo.reviewStates[card2.id] = existingState;

      var session = await reviewRepo.startPracticeSession(deckId: deck.id);
      expect(session.queue.map((e) => e.cardId), <String>[card1.id, card2.id]);

      // Forgot card1 -> reappended to tail behind card2.
      session = await reviewRepo.submitRating(
        sessionId: session.sessionId,
        actionToken: session.actionToken,
        rating: Rating.forgot,
      );
      expect(session.queue.map((e) => e.cardId), <String>[card2.id, card1.id]);
      expect(session.queue.last.practiceLapsed, isTrue);

      // Remember card2 -> dequeued.
      session = await reviewRepo.submitRating(
        sessionId: session.sessionId,
        actionToken: session.actionToken,
        rating: Rating.remembered,
      );
      expect(session.queue.map((e) => e.cardId), <String>[card1.id]);

      // Forgot card1 again -> dequeued and session completes.
      session = await reviewRepo.submitRating(
        sessionId: session.sessionId,
        actionToken: session.actionToken,
        rating: Rating.forgot,
      );
      expect(session.isCompleted, isTrue);

      // Verify practice mode did not create state for card1 or mutate card2.
      expect(deckRepo.reviewStates.containsKey(card1.id), isFalse);
      expect(deckRepo.reviewStates[card2.id], existingState);
    });
  });
}
