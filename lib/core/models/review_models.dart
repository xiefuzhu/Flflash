// 契约版本 v1

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'constants.dart';
import 'deck_models.dart';

/// User evaluation on a revealed flashcard.
enum Rating {
  forgot('forgot'),
  remembered('remembered');

  const Rating(this.dbValue);
  final String dbValue;

  static Rating fromDbValue(String value) {
    return Rating.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(value, 'value', 'Invalid Rating'),
    );
  }
}

/// Phase of a card immediately prior to an evaluation.
enum ReviewPhase {
  newCard('new'),
  learning('learning'),
  review('review'),
  practice('practice');

  const ReviewPhase(this.dbValue);
  final String dbValue;

  static ReviewPhase fromDbValue(String value) {
    return ReviewPhase.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () =>
          throw ArgumentError.value(value, 'value', 'Invalid ReviewPhase'),
    );
  }
}

/// Scope of a review session.
enum ReviewScopeType {
  deck('deck'),
  allDue('all_due'),
  practice('practice');

  const ReviewScopeType(this.dbValue);
  final String dbValue;

  static ReviewScopeType fromDbValue(String value) {
    return ReviewScopeType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () =>
          throw ArgumentError.value(value, 'value', 'Invalid ReviewScopeType'),
    );
  }
}

/// Lifecycle state of a review session.
enum ReviewSessionStatus {
  active('active'),
  completed('completed'),
  abandoned('abandoned');

  const ReviewSessionStatus(this.dbValue);
  final String dbValue;

  static ReviewSessionStatus fromDbValue(String value) {
    return ReviewSessionStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Invalid ReviewSessionStatus',
      ),
    );
  }
}

/// Per-card personal scheduling state (`1 : 0..1` with `cards`).
@immutable
class CardReviewState {
  const CardReviewState({
    required this.cardId,
    this.streak = 0,
    this.intervalDays = 0,
    required this.dueAtMs,
    this.learningRemaining = 0,
    this.learningDayKey,
    required this.lastReviewedAtMs,
    this.totalReviews = 0,
    this.lapseCount = 0,
  });

  final String cardId;
  final int streak;
  final int intervalDays;
  final int dueAtMs;
  final int learningRemaining;
  final int? learningDayKey;
  final int lastReviewedAtMs;
  final int totalReviews;
  final int lapseCount;

  bool get isLearning => learningRemaining > 0;

  bool isDueAt(int nowMs) => learningRemaining > 0 || dueAtMs <= nowMs;

  /// Effective remaining "remembered" count for [todayDayKey] after rollover.
  int effectiveLearningRemaining(int todayDayKey) {
    if (learningRemaining <= 0) {
      return 0;
    }
    if (learningDayKey != todayDayKey) {
      return kDailyLearningReps;
    }
    return learningRemaining;
  }

  /// 1-based step index (`1..4`) for "今日第 k / 4 次" badge when in learning,
  /// or `null` when in graduated review phase.
  int? currentLearningStep(int todayDayKey) {
    final rem = effectiveLearningRemaining(todayDayKey);
    if (rem <= 0) {
      return null;
    }
    return (kDailyLearningReps - rem + 1).clamp(1, kDailyLearningReps);
  }

  CardReviewState copyWith({
    String? cardId,
    int? streak,
    int? intervalDays,
    int? dueAtMs,
    int? learningRemaining,
    int? learningDayKey,
    bool clearLearningDayKey = false,
    int? lastReviewedAtMs,
    int? totalReviews,
    int? lapseCount,
  }) {
    return CardReviewState(
      cardId: cardId ?? this.cardId,
      streak: streak ?? this.streak,
      intervalDays: intervalDays ?? this.intervalDays,
      dueAtMs: dueAtMs ?? this.dueAtMs,
      learningRemaining: learningRemaining ?? this.learningRemaining,
      learningDayKey: clearLearningDayKey
          ? null
          : (learningDayKey ?? this.learningDayKey),
      lastReviewedAtMs: lastReviewedAtMs ?? this.lastReviewedAtMs,
      totalReviews: totalReviews ?? this.totalReviews,
      lapseCount: lapseCount ?? this.lapseCount,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CardReviewState &&
            other.cardId == cardId &&
            other.streak == streak &&
            other.intervalDays == intervalDays &&
            other.dueAtMs == dueAtMs &&
            other.learningRemaining == learningRemaining &&
            other.learningDayKey == learningDayKey &&
            other.lastReviewedAtMs == lastReviewedAtMs &&
            other.totalReviews == totalReviews &&
            other.lapseCount == lapseCount;
  }

  @override
  int get hashCode => Object.hash(
    cardId,
    streak,
    intervalDays,
    dueAtMs,
    learningRemaining,
    learningDayKey,
    lastReviewedAtMs,
    totalReviews,
    lapseCount,
  );
}

/// Entry in `review_sessions.queueJson`.
@immutable
class ReviewQueueItem {
  const ReviewQueueItem({
    required this.cardId,
    this.practiceLapsed = false,
  });

  factory ReviewQueueItem.fromJson(Map<String, Object?> json) {
    return ReviewQueueItem(
      cardId: json['cardId'] as String,
      practiceLapsed: (json['practiceLapsed'] as bool?) ?? false,
    );
  }

  final String cardId;
  final bool practiceLapsed;

  Map<String, Object?> toJson() => <String, Object?>{
    'cardId': cardId,
    'practiceLapsed': practiceLapsed,
  };

  ReviewQueueItem copyWith({String? cardId, bool? practiceLapsed}) {
    return ReviewQueueItem(
      cardId: cardId ?? this.cardId,
      practiceLapsed: practiceLapsed ?? this.practiceLapsed,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReviewQueueItem &&
            other.cardId == cardId &&
            other.practiceLapsed == practiceLapsed;
  }

  @override
  int get hashCode => Object.hash(cardId, practiceLapsed);
}

String encodeReviewQueueJson(Iterable<ReviewQueueItem> queue) {
  return jsonEncode(queue.map((e) => e.toJson()).toList(growable: false));
}

List<ReviewQueueItem> decodeReviewQueueJson(String queueJson) {
  if (queueJson.trim().isEmpty) {
    return const <ReviewQueueItem>[];
  }
  final decoded = jsonDecode(queueJson) as List<Object?>;
  return List<ReviewQueueItem>.unmodifiable(
    decoded.map(
      (item) => ReviewQueueItem.fromJson(
        Map<String, Object?>.from(item! as Map<Object?, Object?>),
      ),
    ),
  );
}

/// Pure transition output of `ReviewScheduler.applyRating`.
@immutable
class SchedulerDecision {
  const SchedulerDecision({
    required this.phaseBefore,
    required this.nextState,
    required this.prevStreak,
    required this.newStreak,
    required this.prevLearningRemaining,
    required this.newLearningRemaining,
    required this.scheduledDueAtMs,
    required this.reinsertInSession,
  });

  final ReviewPhase phaseBefore;
  final CardReviewState nextState;
  final int prevStreak;
  final int newStreak;
  final int prevLearningRemaining;
  final int newLearningRemaining;

  /// Populated when a card graduates or passes graduated review; `null` while
  /// still in learning.
  final int? scheduledDueAtMs;

  /// `true` when `nextState.learningRemaining > 0` so the card stays in today's
  /// session queue.
  final bool reinsertInSession;
}

/// Pure transition output of `ReviewScheduler.applyPracticeRating`.
@immutable
class PracticeDecision {
  const PracticeDecision({
    required this.reappendToTail,
    this.nextItem,
  });

  final bool reappendToTail;
  final ReviewQueueItem? nextItem;
}

/// Completion statistics shown at the end of a review session.
@immutable
class ReviewSessionSummary {
  const ReviewSessionSummary({
    this.totalEvaluations = 0,
    this.graduatedCount = 0,
    this.reviewPassedCount = 0,
    this.forgotCount = 0,
    this.tomorrowDueCount = 0,
  });

  final int totalEvaluations;
  final int graduatedCount;
  final int reviewPassedCount;
  final int forgotCount;
  final int tomorrowDueCount;
}

/// Rich view-model of a review session and its head-of-queue card.
@immutable
class ReviewSessionSnapshot {
  ReviewSessionSnapshot({
    required this.sessionId,
    required this.scopeType,
    this.deckId,
    this.deckName,
    required this.status,
    required this.logicalDayKey,
    required this.stepSequence,
    required this.isRevealed,
    required List<ReviewQueueItem> queue,
    this.currentCard,
    this.currentCardDeckName,
    this.currentReviewState,
    required this.remainingOperations,
    this.completedSummary,
    required this.startedAtMs,
    required this.updatedAtMs,
  }) : queue = List<ReviewQueueItem>.unmodifiable(queue);

  final String sessionId;
  final ReviewScopeType scopeType;
  final String? deckId;
  final String? deckName;
  final ReviewSessionStatus status;
  final int logicalDayKey;
  final int stepSequence;
  final bool isRevealed;
  final List<ReviewQueueItem> queue;
  final Flashcard? currentCard;
  final String? currentCardDeckName;
  final CardReviewState? currentReviewState;

  /// Total remaining "remembered" actions needed to clear the current queue.
  final int remainingOperations;
  final ReviewSessionSummary? completedSummary;
  final int startedAtMs;
  final int updatedAtMs;

  String get actionToken => '$sessionId:$stepSequence';

  bool get isCompleted =>
      status == ReviewSessionStatus.completed || queue.isEmpty;

  /// For the current card: returns `1..4` when new/learning, or `null` when
  /// graduated review / practice.
  int? get currentCardLearningStep {
    if (scopeType == ReviewScopeType.practice || currentCard == null) {
      return null;
    }
    final state = currentReviewState;
    if (state == null) {
      return 1;
    }
    return state.currentLearningStep(logicalDayKey);
  }
}

/// Aggregated study progress across all decks for the home screen.
@immutable
class TodayProgress {
  const TodayProgress({
    this.learningCardCount = 0,
    this.learningRemainingReps = 0,
    this.dueReviewCardCount = 0,
    this.tomorrowDueCardCount = 0,
    this.activeSession,
  });

  /// Number of cards currently in the learning phase (`learningRemaining > 0`).
  final int learningCardCount;

  /// Sum of remaining "remembered" reps across all learning cards today.
  final int learningRemainingReps;

  /// Number of graduated cards (`learningRemaining == 0`) with `dueAtMs <= now`.
  final int dueReviewCardCount;

  /// Number of cards scheduled to become due tomorrow at 04:00.
  final int tomorrowDueCardCount;

  /// Currently active session if one exists with remaining items.
  final ReviewSessionSnapshot? activeSession;

  int get totalDueTodayCount => learningCardCount + dueReviewCardCount;
}

/// Thrown when starting a new session while a different active session still
/// has unfinished cards and `forceAbandonOther` was `false`.
class ActiveSessionConflictException implements Exception {
  const ActiveSessionConflictException(this.activeSession);

  final ReviewSessionSnapshot activeSession;

  @override
  String toString() =>
      'ActiveSessionConflictException(sessionId: ${activeSession.sessionId})';
}
