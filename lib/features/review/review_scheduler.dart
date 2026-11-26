import 'dart:math' as math;

import '../../core/clock/clock.dart';
import '../../core/contracts/repositories_and_services.dart';
import '../../core/models/models.dart';

/// Pure, I/O-free implementation of [ReviewScheduler].
///
/// Rules implemented from Implementation Plan section 3.2:
/// - Logical learning day rolls over at local `04:00` ([kLogicalDayRolloverHour]).
/// - Calendar constructors (`DateTime(y, m, d + N, 4)`) are used instead of
///   `Duration` arithmetic so Daylight Saving Time transitions never shift due
///   timestamps away from local `04:00`.
/// - New and lapsed cards require [kDailyLearningReps] (4) "remembered" answers
///   within the same logical day to graduate; any "forgot" during learning
///   resets remaining reps to 4 without incrementing `lapseCount` or clearing
///   `streak`.
/// - Unfinished learning cards crossing `04:00` roll over to the new logical
///   day with `learningRemaining = 4`.
/// - Graduated review cards follow [kRememberIntervals] (`1, 3, 7, 14, 30` days,
///   capped at 30) on "remembered", or reset `streak = 0`, increment
///   `lapseCount`, and re-enter 4-rep learning on "forgot".
class DefaultReviewScheduler implements ReviewScheduler {
  const DefaultReviewScheduler({this.clock = const SystemClock()});

  /// Injectable clock for callers using clock-bound convenience methods.
  final Clock clock;

  /// Current logical day key (`yyyymmdd`) read from [clock].
  int currentLogicalDayKey() => logicalDayKey(clock.now());

  /// Start of the current logical day (`04:00` local) read from [clock].
  DateTime currentLogicalDayStart() => logicalDayStart(clock.now());

  /// Normalizes [state] against `clock.now()`.
  CardReviewState normalizeForCurrentDay(CardReviewState state) =>
      normalizeForToday(state, clock.now());

  /// Evaluates [rating] at `clock.now()`.
  SchedulerDecision applyRatingAtClock({
    required String cardId,
    required CardReviewState? currentState,
    required Rating rating,
  }) {
    return applyRating(
      cardId: cardId,
      currentState: currentState,
      rating: rating,
      now: clock.now(),
    );
  }

  @override
  DateTime logicalDayStart(DateTime now) {
    final local = now.toLocal();
    if (local.hour < kLogicalDayRolloverHour) {
      return DateTime(
        local.year,
        local.month,
        local.day - 1,
        kLogicalDayRolloverHour,
      );
    }
    return DateTime(
      local.year,
      local.month,
      local.day,
      kLogicalDayRolloverHour,
    );
  }

  @override
  int logicalDayKey(DateTime now) {
    final start = logicalDayStart(now);
    return start.year * 10000 + start.month * 100 + start.day;
  }

  @override
  int computeNextDueAtMs(DateTime now, int intervalDays) {
    final start = logicalDayStart(now);
    return DateTime(
      start.year,
      start.month,
      start.day + intervalDays,
      kLogicalDayRolloverHour,
    ).millisecondsSinceEpoch;
  }

  @override
  CardReviewState normalizeForToday(CardReviewState state, DateTime now) {
    final todayKey = logicalDayKey(now);
    if (state.learningRemaining > 0 && state.learningDayKey != todayKey) {
      return state.copyWith(
        learningRemaining: kDailyLearningReps,
        learningDayKey: todayKey,
        dueAtMs: logicalDayStart(now).millisecondsSinceEpoch,
      );
    }
    return state;
  }

  @override
  SchedulerDecision applyRating({
    required String cardId,
    required CardReviewState? currentState,
    required Rating rating,
    required DateTime now,
  }) {
    final todayKey = logicalDayKey(now);
    final todayStartMs = logicalDayStart(now).millisecondsSinceEpoch;
    final nowMs = now.millisecondsSinceEpoch;

    if (currentState == null) {
      final nextRemaining = rating == Rating.remembered
          ? kDailyLearningReps - 1
          : kDailyLearningReps;
      final nextState = CardReviewState(
        cardId: cardId,
        streak: 0,
        intervalDays: 0,
        dueAtMs: todayStartMs,
        learningRemaining: nextRemaining,
        learningDayKey: todayKey,
        lastReviewedAtMs: nowMs,
        totalReviews: 1,
        lapseCount: 0,
      );
      return SchedulerDecision(
        phaseBefore: ReviewPhase.newCard,
        nextState: nextState,
        prevStreak: 0,
        newStreak: 0,
        prevLearningRemaining: kDailyLearningReps,
        newLearningRemaining: nextRemaining,
        scheduledDueAtMs: null,
        reinsertInSession: true,
      );
    }

    final normalized = normalizeForToday(currentState, now);
    if (normalized.learningRemaining > 0) {
      if (rating == Rating.remembered) {
        final remaining = normalized.learningRemaining - 1;
        if (remaining == 0) {
          final intervalDays = kRememberIntervals.first;
          final dueMs = computeNextDueAtMs(now, intervalDays);
          final nextState = normalized.copyWith(
            cardId: cardId,
            streak: 1,
            intervalDays: intervalDays,
            dueAtMs: dueMs,
            learningRemaining: 0,
            clearLearningDayKey: true,
            lastReviewedAtMs: nowMs,
            totalReviews: normalized.totalReviews + 1,
          );
          return SchedulerDecision(
            phaseBefore: ReviewPhase.learning,
            nextState: nextState,
            prevStreak: normalized.streak,
            newStreak: 1,
            prevLearningRemaining: normalized.learningRemaining,
            newLearningRemaining: 0,
            scheduledDueAtMs: dueMs,
            reinsertInSession: false,
          );
        }

        final nextState = normalized.copyWith(
          cardId: cardId,
          learningRemaining: remaining,
          learningDayKey: todayKey,
          dueAtMs: todayStartMs,
          lastReviewedAtMs: nowMs,
          totalReviews: normalized.totalReviews + 1,
        );
        return SchedulerDecision(
          phaseBefore: ReviewPhase.learning,
          nextState: nextState,
          prevStreak: normalized.streak,
          newStreak: normalized.streak,
          prevLearningRemaining: normalized.learningRemaining,
          newLearningRemaining: remaining,
          scheduledDueAtMs: null,
          reinsertInSession: true,
        );
      }

      final nextState = normalized.copyWith(
        cardId: cardId,
        learningRemaining: kDailyLearningReps,
        learningDayKey: todayKey,
        dueAtMs: todayStartMs,
        lastReviewedAtMs: nowMs,
        totalReviews: normalized.totalReviews + 1,
      );
      return SchedulerDecision(
        phaseBefore: ReviewPhase.learning,
        nextState: nextState,
        prevStreak: normalized.streak,
        newStreak: normalized.streak,
        prevLearningRemaining: normalized.learningRemaining,
        newLearningRemaining: kDailyLearningReps,
        scheduledDueAtMs: null,
        reinsertInSession: true,
      );
    }

    if (rating == Rating.remembered) {
      final nextStreak = normalized.streak + 1;
      final ladderIndex = math.max(
        0,
        math.min(nextStreak - 1, kRememberIntervals.length - 1),
      );
      final intervalDays = kRememberIntervals[ladderIndex];
      final dueMs = computeNextDueAtMs(now, intervalDays);
      final nextState = normalized.copyWith(
        cardId: cardId,
        streak: nextStreak,
        intervalDays: intervalDays,
        dueAtMs: dueMs,
        learningRemaining: 0,
        clearLearningDayKey: true,
        lastReviewedAtMs: nowMs,
        totalReviews: normalized.totalReviews + 1,
      );
      return SchedulerDecision(
        phaseBefore: ReviewPhase.review,
        nextState: nextState,
        prevStreak: normalized.streak,
        newStreak: nextStreak,
        prevLearningRemaining: 0,
        newLearningRemaining: 0,
        scheduledDueAtMs: dueMs,
        reinsertInSession: false,
      );
    }

    final nextState = normalized.copyWith(
      cardId: cardId,
      streak: 0,
      intervalDays: 0,
      dueAtMs: todayStartMs,
      learningRemaining: kDailyLearningReps,
      learningDayKey: todayKey,
      lastReviewedAtMs: nowMs,
      totalReviews: normalized.totalReviews + 1,
      lapseCount: normalized.lapseCount + 1,
    );
    return SchedulerDecision(
      phaseBefore: ReviewPhase.review,
      nextState: nextState,
      prevStreak: normalized.streak,
      newStreak: 0,
      prevLearningRemaining: 0,
      newLearningRemaining: kDailyLearningReps,
      scheduledDueAtMs: null,
      reinsertInSession: true,
    );
  }

  @override
  PracticeDecision applyPracticeRating({
    required ReviewQueueItem item,
    required Rating rating,
  }) {
    if (rating == Rating.forgot && !item.practiceLapsed) {
      return PracticeDecision(
        reappendToTail: true,
        nextItem: item.copyWith(practiceLapsed: true),
      );
    }
    return const PracticeDecision(reappendToTail: false);
  }
}
