// 契约版本 v1

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:mc00_flash/core/clock/clock.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'fake_clock.dart';

/// In-memory [DeckRepository] double for UI and cross-module tests.
class InMemoryDeckRepository implements DeckRepository {
  InMemoryDeckRepository({
    Clock? clock,
    this.onCardsChanged,
  }) : _clock = clock ?? FakeClock();

  final Clock _clock;
  final Uuid _uuid = const Uuid();
  final Future<void> Function(Set<String> affectedCardIds)? onCardsChanged;

  final Map<String, DeckSummary> _decks = <String, DeckSummary>{};
  final Map<String, Flashcard> _cards = <String, Flashcard>{};
  final Map<String, CardReviewState> reviewStates = <String, CardReviewState>{};
  int dailyNewQuota = kDefaultDailyNewCardsPerDeck;
  Object? nextSaveError;

  final StreamController<void> _changes = StreamController<void>.broadcast();

  void notifyChanged() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void dispose() {
    unawaited(_changes.close());
  }

  DeckSummary _computeSummary(DeckSummary base, DateTime now) {
    final nowMs = now.millisecondsSinceEpoch;
    final deckCards = _cards.values
        .where((c) => c.deckId == base.id)
        .toList(growable: false);
    var learning = 0;
    var dueGraduated = 0;
    var newCount = 0;
    int? earliestFutureDue;
    for (final card in deckCards) {
      final st = reviewStates[card.id];
      if (st == null) {
        newCount++;
      } else if (st.learningRemaining > 0) {
        learning++;
      } else if (st.dueAtMs <= nowMs) {
        dueGraduated++;
      } else if (earliestFutureDue == null || st.dueAtMs < earliestFutureDue) {
        earliestFutureDue = st.dueAtMs;
      }
    }
    return base.copyWith(
      totalCards: deckCards.length,
      learningCount: learning,
      dueGraduatedCount: dueGraduated,
      dueReviewCount: learning + dueGraduated,
      newCardCount: newCount,
      remainingDailyNewQuota: dailyNewQuota,
      nextDueAtMs: earliestFutureDue,
      clearNextDueAtMs: earliestFutureDue == null,
    );
  }

  @override
  Future<List<DeckSummary>> listDeckSummaries({DateTime? now}) async {
    final refNow = now ?? _clock.now();
    final list = _decks.values
        .map((d) => _computeSummary(d, refNow))
        .toList(growable: false)
      ..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.createdAtMs.compareTo(b.createdAtMs);
      });
    return list;
  }

  @override
  Stream<List<DeckSummary>> watchDeckSummaries({DateTime? now}) async* {
    yield await listDeckSummaries(now: now);
    await for (final _ in _changes.stream) {
      yield await listDeckSummaries(now: now);
    }
  }

  @override
  Future<DeckSummary?> getDeckSummary(String deckId, {DateTime? now}) async {
    final base = _decks[deckId];
    if (base == null) {
      return null;
    }
    return _computeSummary(base, now ?? _clock.now());
  }

  @override
  Future<DeckSummary> createDeck({
    required String name,
    String description = '',
    String? fixedId,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Deck name cannot be empty');
    }
    final nowMs = _clock.now().millisecondsSinceEpoch;
    final id = fixedId ?? _uuid.v4();
    final nextOrder = _decks.isEmpty
        ? 0
        : (_decks.values
                  .map((d) => d.sortOrder)
                  .reduce((a, b) => a > b ? a : b) +
              1);
    final deck = DeckSummary(
      id: id,
      name: trimmed,
      description: description.trim(),
      sortOrder: nextOrder,
      createdAtMs: nowMs,
      updatedAtMs: nowMs,
      remainingDailyNewQuota: dailyNewQuota,
    );
    _decks[id] = deck;
    notifyChanged();
    return _computeSummary(deck, _clock.now());
  }

  @override
  Future<void> renameDeck({
    required String deckId,
    required String name,
    String? description,
  }) async {
    final existing = _decks[deckId];
    if (existing == null) {
      throw StateError('Deck not found: $deckId');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Deck name cannot be empty');
    }
    _decks[deckId] = existing.copyWith(
      name: trimmed,
      description: description?.trim() ?? existing.description,
      updatedAtMs: _clock.now().millisecondsSinceEpoch,
    );
    notifyChanged();
  }

  @override
  Future<void> deleteDeck(String deckId) async {
    _decks.remove(deckId);
    final removedIds = _cards.values
        .where((c) => c.deckId == deckId)
        .map((c) => c.id)
        .toSet();
    for (final id in removedIds) {
      _cards.remove(id);
      reviewStates.remove(id);
    }
    if (removedIds.isNotEmpty && onCardsChanged != null) {
      await onCardsChanged!(removedIds);
    }
    notifyChanged();
  }

  List<Flashcard> _filteredCards(
    String deckId, {
    String searchQuery = '',
    String? tagFilter,
  }) {
    final q = searchQuery.trim().toLowerCase();
    final list = _cards.values.where((card) {
      if (card.deckId != deckId) {
        return false;
      }
      if (tagFilter != null &&
          tagFilter.isNotEmpty &&
          !card.tags.contains(tagFilter)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hitFront = card.front.toLowerCase().contains(q);
        final hitBack = card.back.toLowerCase().contains(q);
        final hitTag = card.tags.any((t) => t.toLowerCase().contains(q));
        if (!hitFront && !hitBack && !hitTag) {
          return false;
        }
      }
      return true;
    }).map((c) => c.copyWith(reviewState: reviewStates[c.id])).toList();
    list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  @override
  Stream<List<Flashcard>> watchCardsInDeck(
    String deckId, {
    String searchQuery = '',
    String? tagFilter,
  }) async* {
    yield _filteredCards(
      deckId,
      searchQuery: searchQuery,
      tagFilter: tagFilter,
    );
    await for (final _ in _changes.stream) {
      yield _filteredCards(
        deckId,
        searchQuery: searchQuery,
        tagFilter: tagFilter,
      );
    }
  }

  @override
  Future<List<Flashcard>> listCardsInDeck(String deckId) async {
    return _filteredCards(deckId);
  }

  @override
  Future<Flashcard?> getCardById(String cardId) async {
    final card = _cards[cardId];
    if (card == null) {
      return null;
    }
    return card.copyWith(reviewState: reviewStates[cardId]);
  }

  @override
  Future<List<Flashcard>> getCardsByIds(Iterable<String> cardIds) async {
    final out = <Flashcard>[];
    for (final id in cardIds) {
      final card = await getCardById(id);
      if (card != null) {
        out.add(card);
      }
    }
    return out;
  }

  @override
  Future<List<String>> listTagsInDeck(String deckId) async {
    final seen = <String>{};
    final out = <String>[];
    for (final card in _filteredCards(deckId)) {
      for (final tag in card.tags) {
        if (seen.add(tag)) {
          out.add(tag);
        }
      }
    }
    return out;
  }

  @override
  Future<Flashcard> saveCard(SaveCardInput input) async {
    final pendingErr = nextSaveError;
    if (pendingErr != null) {
      nextSaveError = null;
      if (pendingErr is Exception) {
        throw pendingErr;
      }
      throw Exception(pendingErr.toString());
    }
    if (input.front.trim().isEmpty || input.back.trim().isEmpty) {
      throw ArgumentError('Card front and back cannot be blank');
    }
    final nowMs = _clock.now().millisecondsSinceEpoch;
    if (input.id != null && _cards.containsKey(input.id)) {
      final existing = _cards[input.id!]!;
      final updated = existing.copyWith(
        deckId: input.deckId,
        front: input.front,
        back: input.back,
        tags: input.tags,
        updatedAtMs: nowMs,
      );
      _cards[updated.id] = updated;
      if (onCardsChanged != null) {
        await onCardsChanged!(<String>{updated.id});
      }
      notifyChanged();
      return updated.copyWith(reviewState: reviewStates[updated.id]);
    }

    final id = input.id ?? _uuid.v4();
    final deckCards = _cards.values.where((c) => c.deckId == input.deckId);
    final nextOrder = deckCards.isEmpty
        ? 0
        : (deckCards.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b) +
              1);
    final created = Flashcard(
      id: id,
      deckId: input.deckId,
      front: input.front,
      back: input.back,
      tags: input.tags,
      sortOrder: nextOrder,
      createdAtMs: nowMs,
      updatedAtMs: nowMs,
    );
    _cards[id] = created;
    notifyChanged();
    return created;
  }

  @override
  Future<void> deleteCards(Set<String> cardIds) async {
    for (final id in cardIds) {
      _cards.remove(id);
      reviewStates.remove(id);
    }
    if (cardIds.isNotEmpty && onCardsChanged != null) {
      await onCardsChanged!(cardIds);
    }
    notifyChanged();
  }

  @override
  Future<void> moveCardsToDeck(
    Set<String> cardIds,
    String targetDeckId,
  ) async {
    final nowMs = _clock.now().millisecondsSinceEpoch;
    final targetCards = _cards.values.where((c) => c.deckId == targetDeckId);
    var nextOrder = targetCards.isEmpty
        ? 0
        : (targetCards.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b) +
              1);
    for (final id in cardIds) {
      final card = _cards[id];
      if (card != null && card.deckId != targetDeckId) {
        _cards[id] = card.copyWith(
          deckId: targetDeckId,
          sortOrder: nextOrder++,
          updatedAtMs: nowMs,
        );
      }
    }
    if (cardIds.isNotEmpty && onCardsChanged != null) {
      await onCardsChanged!(cardIds);
    }
    notifyChanged();
  }
}

/// Reference [ReviewScheduler] test double implementing the 04:00 and daily-4x
/// rules for test harnesses prior to WP4 integration.
class FakeReviewScheduler implements ReviewScheduler {
  const FakeReviewScheduler();

  @override
  int logicalDayKey(DateTime now) {
    final shifted = now.toLocal().subtract(
      const Duration(hours: kLogicalDayRolloverHour),
    );
    return shifted.year * 10000 + shifted.month * 100 + shifted.day;
  }

  @override
  DateTime logicalDayStart(DateTime now) {
    final shifted = now.toLocal().subtract(
      const Duration(hours: kLogicalDayRolloverHour),
    );
    return DateTime(
      shifted.year,
      shifted.month,
      shifted.day,
      kLogicalDayRolloverHour,
    );
  }

  @override
  int computeNextDueAtMs(DateTime now, int intervalDays) {
    final shifted = now.toLocal().subtract(
      const Duration(hours: kLogicalDayRolloverHour),
    );
    final dueLocal = DateTime(
      shifted.year,
      shifted.month,
      shifted.day + intervalDays,
      kLogicalDayRolloverHour,
    );
    return dueLocal.toUtc().millisecondsSinceEpoch;
  }

  @override
  CardReviewState normalizeForToday(CardReviewState state, DateTime now) {
    final todayKey = logicalDayKey(now);
    if (state.learningRemaining > 0 && state.learningDayKey != todayKey) {
      return state.copyWith(
        learningRemaining: kDailyLearningReps,
        learningDayKey: todayKey,
        dueAtMs: logicalDayStart(now).toUtc().millisecondsSinceEpoch,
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
    final todayStartMs = logicalDayStart(now).toUtc().millisecondsSinceEpoch;
    final nowMs = now.toUtc().millisecondsSinceEpoch;

    if (currentState == null) {
      final nextRemaining = rating == Rating.remembered
          ? kDailyLearningReps - 1
          : kDailyLearningReps;
      final next = CardReviewState(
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
        nextState: next,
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
        final rem = normalized.learningRemaining - 1;
        if (rem == 0) {
          final dueMs = computeNextDueAtMs(now, 1);
          final next = normalized.copyWith(
            streak: 1,
            intervalDays: 1,
            dueAtMs: dueMs,
            learningRemaining: 0,
            clearLearningDayKey: true,
            lastReviewedAtMs: nowMs,
            totalReviews: normalized.totalReviews + 1,
          );
          return SchedulerDecision(
            phaseBefore: ReviewPhase.learning,
            nextState: next,
            prevStreak: normalized.streak,
            newStreak: 1,
            prevLearningRemaining: normalized.learningRemaining,
            newLearningRemaining: 0,
            scheduledDueAtMs: dueMs,
            reinsertInSession: false,
          );
        }
        final next = normalized.copyWith(
          learningRemaining: rem,
          learningDayKey: todayKey,
          dueAtMs: todayStartMs,
          lastReviewedAtMs: nowMs,
          totalReviews: normalized.totalReviews + 1,
        );
        return SchedulerDecision(
          phaseBefore: ReviewPhase.learning,
          nextState: next,
          prevStreak: normalized.streak,
          newStreak: normalized.streak,
          prevLearningRemaining: normalized.learningRemaining,
          newLearningRemaining: rem,
          scheduledDueAtMs: null,
          reinsertInSession: true,
        );
      }
      final next = normalized.copyWith(
        learningRemaining: kDailyLearningReps,
        learningDayKey: todayKey,
        dueAtMs: todayStartMs,
        lastReviewedAtMs: nowMs,
        totalReviews: normalized.totalReviews + 1,
      );
      return SchedulerDecision(
        phaseBefore: ReviewPhase.learning,
        nextState: next,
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
      final idx = (nextStreak - 1).clamp(0, kRememberIntervals.length - 1);
      final days = kRememberIntervals[idx];
      final dueMs = computeNextDueAtMs(now, days);
      final next = normalized.copyWith(
        streak: nextStreak,
        intervalDays: days,
        dueAtMs: dueMs,
        learningRemaining: 0,
        clearLearningDayKey: true,
        lastReviewedAtMs: nowMs,
        totalReviews: normalized.totalReviews + 1,
      );
      return SchedulerDecision(
        phaseBefore: ReviewPhase.review,
        nextState: next,
        prevStreak: normalized.streak,
        newStreak: nextStreak,
        prevLearningRemaining: 0,
        newLearningRemaining: 0,
        scheduledDueAtMs: dueMs,
        reinsertInSession: false,
      );
    }

    final next = normalized.copyWith(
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
      nextState: next,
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

/// In-memory [ReviewRepository] double for UI tests and decoupled WP3 sync tests.
class InMemoryReviewRepository implements ReviewRepository {
  InMemoryReviewRepository({
    required this.deckRepo,
    Clock? clock,
    ReviewScheduler? scheduler,
  }) : _clock = clock ?? FakeClock(),
       _scheduler = scheduler ?? const FakeReviewScheduler();

  final InMemoryDeckRepository deckRepo;
  final Clock _clock;
  final ReviewScheduler _scheduler;
  final Uuid _uuid = const Uuid();

  ReviewSessionSnapshot? _activeSession;
  final Set<String> _processedTokens = <String>{};
  final List<Set<String>> syncCalls = <Set<String>>[];
  final List<List<String>?> practiceCardIdCalls = <List<String>?>[];

  final StreamController<void> _changes = StreamController<void>.broadcast();

  void notifyChanged() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void dispose() {
    unawaited(_changes.close());
  }

  @override
  Future<TodayProgress> getTodayProgress({DateTime? now}) async {
    final refNow = now ?? _clock.now();
    final todayKey = _scheduler.logicalDayKey(refNow);
    final nowMs = refNow.toUtc().millisecondsSinceEpoch;
    var learningCards = 0;
    var learningReps = 0;
    var dueReview = 0;
    for (final st in deckRepo.reviewStates.values) {
      if (st.learningRemaining > 0) {
        learningCards++;
        learningReps += st.effectiveLearningRemaining(todayKey);
      } else if (st.dueAtMs <= nowMs) {
        dueReview++;
      }
    }
    return TodayProgress(
      learningCardCount: learningCards,
      learningRemainingReps: learningReps,
      dueReviewCardCount: dueReview,
      activeSession: _activeSession,
    );
  }

  @override
  Stream<TodayProgress> watchTodayProgress({DateTime? now}) async* {
    yield await getTodayProgress(now: now);
    await for (final _ in _changes.stream) {
      yield await getTodayProgress(now: now);
    }
  }

  @override
  Future<ReviewSessionSnapshot?> getActiveSession({DateTime? now}) async {
    return _activeSession;
  }

  @override
  Stream<ReviewSessionSnapshot?> watchActiveSession({DateTime? now}) async* {
    yield _activeSession;
    await for (final _ in _changes.stream) {
      yield _activeSession;
    }
  }

  @override
  Future<ReviewSessionSnapshot?> resumeActiveSession({DateTime? now}) async {
    return _activeSession;
  }

  Future<ReviewSessionSnapshot> _buildSnapshot({
    required String sessionId,
    required ReviewScopeType scopeType,
    String? deckId,
    required List<ReviewQueueItem> queue,
    required int stepSequence,
    required bool isRevealed,
    required int startedAtMs,
  }) async {
    final now = _clock.now();
    final nowMs = now.toUtc().millisecondsSinceEpoch;
    final todayKey = _scheduler.logicalDayKey(now);
    final headCard = queue.isEmpty
        ? null
        : await deckRepo.getCardById(queue.first.cardId);
    final deckSummary = deckId == null
        ? null
        : await deckRepo.getDeckSummary(deckId, now: now);
    final headDeck = headCard == null
        ? null
        : await deckRepo.getDeckSummary(headCard.deckId, now: now);
    final status = queue.isEmpty
        ? ReviewSessionStatus.completed
        : ReviewSessionStatus.active;
    return ReviewSessionSnapshot(
      sessionId: sessionId,
      scopeType: scopeType,
      deckId: deckId,
      deckName: deckSummary?.name,
      status: status,
      logicalDayKey: todayKey,
      stepSequence: stepSequence,
      isRevealed: isRevealed,
      queue: queue,
      currentCard: headCard,
      currentCardDeckName: headDeck?.name,
      currentReviewState: headCard == null
          ? null
          : deckRepo.reviewStates[headCard.id],
      remainingOperations: queue.length,
      completedSummary: queue.isEmpty ? const ReviewSessionSummary() : null,
      startedAtMs: startedAtMs,
      updatedAtMs: nowMs,
    );
  }

  @override
  Future<ReviewSessionSnapshot> startOrResumeDeckSession(
    String deckId, {
    bool forceAbandonOther = false,
  }) async {
    final existing = _activeSession;
    if (existing != null &&
        existing.scopeType == ReviewScopeType.deck &&
        existing.deckId == deckId &&
        !existing.isCompleted) {
      return existing;
    }
    if (existing != null && !existing.isCompleted && !forceAbandonOther) {
      throw ActiveSessionConflictException(existing);
    }
    final cards = await deckRepo.listCardsInDeck(deckId);
    final queue = cards
        .take(kMaxSessionBatchSize)
        .map((c) => ReviewQueueItem(cardId: c.id))
        .toList();
    final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
    final snap = await _buildSnapshot(
      sessionId: _uuid.v4(),
      scopeType: ReviewScopeType.deck,
      deckId: deckId,
      queue: queue,
      stepSequence: 0,
      isRevealed: false,
      startedAtMs: nowMs,
    );
    _activeSession = snap.isCompleted ? null : snap;
    notifyChanged();
    return snap;
  }

  @override
  Future<ReviewSessionSnapshot> startAllDueSession({
    bool forceAbandonOther = false,
  }) async {
    final existing = _activeSession;
    if (existing != null && !existing.isCompleted && !forceAbandonOther) {
      throw ActiveSessionConflictException(existing);
    }
    final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
    final dueIds = deckRepo.reviewStates.values
        .where((s) => s.isDueAt(nowMs))
        .take(kMaxSessionBatchSize)
        .map((s) => ReviewQueueItem(cardId: s.cardId))
        .toList();
    final snap = await _buildSnapshot(
      sessionId: _uuid.v4(),
      scopeType: ReviewScopeType.allDue,
      queue: dueIds,
      stepSequence: 0,
      isRevealed: false,
      startedAtMs: nowMs,
    );
    _activeSession = snap.isCompleted ? null : snap;
    notifyChanged();
    return snap;
  }

  @override
  Future<ReviewSessionSnapshot> startPracticeSession({
    String? deckId,
    List<String>? cardIds,
    bool forceAbandonOther = false,
  }) async {
    practiceCardIdCalls.add(cardIds);
    final existing = _activeSession;
    if (existing != null && !existing.isCompleted && !forceAbandonOther) {
      throw ActiveSessionConflictException(existing);
    }
    List<Flashcard> cards;
    if (cardIds != null) {
      cards = await deckRepo.getCardsByIds(cardIds);
    } else if (deckId != null) {
      cards = await deckRepo.listCardsInDeck(deckId);
    } else {
      cards = const <Flashcard>[];
    }
    final queue = cards
        .take(kMaxSessionBatchSize)
        .map((c) => ReviewQueueItem(cardId: c.id))
        .toList();
    final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
    final snap = await _buildSnapshot(
      sessionId: _uuid.v4(),
      scopeType: ReviewScopeType.practice,
      deckId: deckId,
      queue: queue,
      stepSequence: 0,
      isRevealed: false,
      startedAtMs: nowMs,
    );
    _activeSession = snap.isCompleted ? null : snap;
    notifyChanged();
    return snap;
  }

  @override
  Future<void> abandonActiveSession() async {
    _activeSession = null;
    notifyChanged();
  }

  @override
  Future<ReviewSessionSnapshot> markCurrentCardRevealed(
    String sessionId,
  ) async {
    final current = _activeSession;
    if (current == null || current.sessionId != sessionId) {
      throw StateError('Active session not found: $sessionId');
    }
    final updated = await _buildSnapshot(
      sessionId: current.sessionId,
      scopeType: current.scopeType,
      deckId: current.deckId,
      queue: current.queue,
      stepSequence: current.stepSequence,
      isRevealed: true,
      startedAtMs: current.startedAtMs,
    );
    _activeSession = updated;
    notifyChanged();
    return updated;
  }

  @override
  Future<ReviewSessionSnapshot> submitRating({
    required String sessionId,
    required String actionToken,
    required Rating rating,
  }) async {
    final current = _activeSession;
    if (current == null || current.sessionId != sessionId) {
      throw StateError('Active session not found: $sessionId');
    }
    if (_processedTokens.contains(actionToken) ||
        actionToken != current.actionToken) {
      return current;
    }
    _processedTokens.add(actionToken);
    final nextQueue = List<ReviewQueueItem>.from(current.queue);
    final head = nextQueue.removeAt(0);
    if (current.scopeType == ReviewScopeType.practice) {
      final decision = _scheduler.applyPracticeRating(
        item: head,
        rating: rating,
      );
      if (decision.reappendToTail && decision.nextItem != null) {
        nextQueue.add(decision.nextItem!);
      }
    } else {
      final decision = _scheduler.applyRating(
        cardId: head.cardId,
        currentState: deckRepo.reviewStates[head.cardId],
        rating: rating,
        now: _clock.now(),
      );
      deckRepo.reviewStates[head.cardId] = decision.nextState;
      if (decision.reinsertInSession) {
        final idx = nextQueue.length < kLearningReinsertGap
            ? nextQueue.length
            : kLearningReinsertGap;
        nextQueue.insert(idx, ReviewQueueItem(cardId: head.cardId));
      }
    }

    final updated = await _buildSnapshot(
      sessionId: current.sessionId,
      scopeType: current.scopeType,
      deckId: current.deckId,
      queue: nextQueue,
      stepSequence: current.stepSequence + 1,
      isRevealed: false,
      startedAtMs: current.startedAtMs,
    );
    _activeSession = updated.isCompleted ? null : updated;
    deckRepo.notifyChanged();
    notifyChanged();
    return updated;
  }

  @override
  Future<void> syncSessionAfterCardEditOrDelete({
    Set<String> affectedCardIds = const <String>{},
  }) async {
    syncCalls.add(Set<String>.unmodifiable(affectedCardIds));
    final current = _activeSession;
    if (current == null) {
      return;
    }
    final remaining = <ReviewQueueItem>[];
    for (final item in current.queue) {
      final card = await deckRepo.getCardById(item.cardId);
      if (card == null) {
        continue;
      }
      if (current.scopeType == ReviewScopeType.deck &&
          current.deckId != null &&
          card.deckId != current.deckId) {
        continue;
      }
      remaining.add(item);
    }
    final updated = await _buildSnapshot(
      sessionId: current.sessionId,
      scopeType: current.scopeType,
      deckId: current.deckId,
      queue: remaining,
      stepSequence: current.stepSequence,
      isRevealed:
          remaining.isNotEmpty &&
              remaining.first.cardId == current.queue.firstOrNull?.cardId
          ? current.isRevealed
          : false,
      startedAtMs: current.startedAtMs,
    );
    _activeSession = updated.isCompleted ? null : updated;
    notifyChanged();
  }

  @override
  Future<int> getDailyNewCardsPerDeck() async => deckRepo.dailyNewQuota;

  @override
  Future<void> setDailyNewCardsPerDeck(int limit) async {
    deckRepo.dailyNewQuota = limit.clamp(
      kMinDailyNewCardsPerDeck,
      kMaxDailyNewCardsPerDeck,
    );
    deckRepo.notifyChanged();
    notifyChanged();
  }
}

/// Minimal [CsvCodec] test double for UI tests.
class FakeCsvCodec implements CsvCodec {
  const FakeCsvCodec();

  @override
  Uint8List encodeCsvRows(
    List<List<String>> rows, {
    bool includeUtf8Bom = true,
  }) {
    final text = rows.map((r) => r.join(',')).join('\r\n');
    final body = utf8.encode(text);
    if (!includeUtf8Bom) {
      return Uint8List.fromList(body);
    }
    return Uint8List.fromList(<int>[0xEF, 0xBB, 0xBF, ...body]);
  }

  @override
  CsvDecodeResult decodeCsvBytes(
    Uint8List bytes, {
    CsvEncoding? forcedEncoding,
  }) {
    final hadBom =
        bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF;
    final slice = hadBom ? bytes.sublist(3) : bytes;
    final text = utf8.decode(slice);
    final lines = text.isEmpty
        ? const <String>[]
        : text.replaceAll('\r\n', '\n').split('\n');
    final rows = <List<String>>[];
    final lineNums = <int>[];
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].isEmpty && i == lines.length - 1) {
        continue;
      }
      rows.add(lines[i].split(','));
      lineNums.add(i + 1);
    }
    return CsvDecodeResult(
      rows: rows,
      rowLineNumbers: lineNums,
      usedEncoding: forcedEncoding ?? CsvEncoding.utf8,
      hadUtf8Bom: hadBom,
      fellBackToGbk: false,
    );
  }
}

/// Minimal [CsvImportAnalyzer] test double for preview UI tests.
class FakeCsvImportAnalyzer implements CsvImportAnalyzer {
  FakeCsvImportAnalyzer({required this.deckRepo});

  final DeckRepository deckRepo;

  @override
  CsvColumnMapping inferColumnMapping(
    List<List<String>> rows, {
    bool hasHeader = true,
  }) {
    if (!hasHeader || rows.isEmpty) {
      return CsvColumnMapping(
        hasHeader: false,
        columnRoles: const <int, CsvFieldRole>{
          0: CsvFieldRole.front,
          1: CsvFieldRole.back,
        },
      );
    }
    final roles = <int, CsvFieldRole>{};
    final header = rows.first;
    for (var i = 0; i < header.length; i++) {
      switch (header[i].trim().toLowerCase()) {
        case 'card_id':
          roles[i] = CsvFieldRole.cardId;
        case 'deck_id':
          roles[i] = CsvFieldRole.deckId;
        case 'deck':
          roles[i] = CsvFieldRole.deckName;
        case 'front':
          roles[i] = CsvFieldRole.front;
        case 'back':
          roles[i] = CsvFieldRole.back;
        case 'tags':
          roles[i] = CsvFieldRole.tags;
        default:
          roles[i] = CsvFieldRole.ignore;
      }
    }
    return CsvColumnMapping(hasHeader: true, columnRoles: roles);
  }

  @override
  List<String> parseTagsCell(String rawCell) {
    final trimmed = rawCell.trim();
    if (trimmed.isEmpty) {
      return const <String>[];
    }
    if (trimmed.startsWith('[')) {
      return decodeTagsJson(trimmed);
    }
    return normalizeTags(trimmed.split(RegExp(r'[,;，；]')));
  }

  @override
  Future<CsvImportPlan> buildImportPlan({
    required String sourceFileName,
    required CsvDecodeResult decoded,
    CsvColumnMapping? mappingOverride,
    CsvTargetDeckChoice? defaultTargetDeck,
    Map<String, SameNameDeckResolution> sameNameResolutions =
        const <String, SameNameDeckResolution>{},
    ConflictResolution batchConflictResolution =
        ConflictResolution.overwriteLocal,
    DuplicateSuspectResolution batchSuspectResolution =
        DuplicateSuspectResolution.skip,
    bool syncDeckOnOverwrite = false,
    bool skipErrorItems = false,
    Map<int, ConflictResolution> itemConflictOverrides =
        const <int, ConflictResolution>{},
    Map<int, DuplicateSuspectResolution> itemSuspectOverrides =
        const <int, DuplicateSuspectResolution>{},
  }) async {
    final mapping =
        mappingOverride ?? inferColumnMapping(decoded.rows, hasHeader: true);
    final startIdx = mapping.hasHeader ? 1 : 0;
    final frontIdx = mapping.indexOfRole(CsvFieldRole.front);
    final backIdx = mapping.indexOfRole(CsvFieldRole.back);
    final items = <CsvImportItem>[];
    for (var i = startIdx; i < decoded.rows.length; i++) {
      final row = decoded.rows[i];
      final recIdx = i - startIdx + 1;
      final front = frontIdx != null && frontIdx < row.length
          ? row[frontIdx]
          : '';
      final back = backIdx != null && backIdx < row.length ? row[backIdx] : '';
      final invalid = front.trim().isEmpty || back.trim().isEmpty;
      items.add(
        CsvImportItem(
          recordIndex: recIdx,
          lineNumber: decoded.rowLineNumbers[i],
          category: invalid
              ? CsvImportCategory.validationError
              : CsvImportCategory.newCard,
          resolvedDeckId: defaultTargetDeck?.deckId,
          resolvedDeckName: defaultTargetDeck?.deckName,
          front: front,
          back: back,
          errorMessage: invalid ? '题面或答案为空' : null,
          individualConflictOverride: itemConflictOverrides[recIdx],
          individualSuspectOverride: itemSuspectOverrides[recIdx],
        ),
      );
    }
    return CsvImportPlan(
      sourceFileName: sourceFileName,
      encoding: decoded.usedEncoding,
      fellBackToGbk: decoded.fellBackToGbk,
      mapping: mapping,
      defaultTargetDeck: defaultTargetDeck,
      batchConflictResolution: batchConflictResolution,
      batchSuspectResolution: batchSuspectResolution,
      syncDeckOnOverwrite: syncDeckOnOverwrite,
      skipErrorItems: skipErrorItems,
      items: items,
    );
  }
}

/// Minimal [CsvExchangeService] test double recording export/commit calls.
class FakeCsvExchangeService implements CsvExchangeService {
  FakeCsvExchangeService({
    required this.deckRepo,
    CsvCodec? codec,
  }) : _codec = codec ?? const FakeCsvCodec();

  final DeckRepository deckRepo;
  final CsvCodec _codec;

  final List<String> exportedDeckIds = <String>[];
  final List<List<String>> exportedCardIdBatches = <List<String>>[];

  @override
  Future<Uint8List> exportDeckCsv(String deckId) async {
    exportedDeckIds.add(deckId);
    final cards = await deckRepo.listCardsInDeck(deckId);
    return exportCardsCsv(cards.map((c) => c.id));
  }

  @override
  Future<Uint8List> exportCardsCsv(Iterable<String> cardIds) async {
    final ids = cardIds.toList(growable: false);
    exportedCardIdBatches.add(ids);
    final cards = await deckRepo.getCardsByIds(ids);
    final rows = <List<String>>[
      kStandardCsvHeaders,
      for (final c in cards)
        <String>[c.id, c.deckId, '', c.front, c.back, c.tagsJson],
    ];
    return _codec.encodeCsvRows(rows);
  }

  @override
  Future<CsvImportCommitResult> commitImportPlan(CsvImportPlan plan) async {
    var inserted = 0;
    String? deckId = plan.defaultTargetDeck?.deckId;
    if (deckId == null && plan.defaultTargetDeck != null) {
      final created = await deckRepo.createDeck(
        name: plan.defaultTargetDeck!.deckName,
      );
      deckId = created.id;
    }
    if (deckId != null) {
      for (final item in plan.items) {
        if (!item.isError && item.category == CsvImportCategory.newCard) {
          await deckRepo.saveCard(
            SaveCardInput(
              id: item.cardId,
              deckId: deckId,
              front: item.front,
              back: item.back,
              tags: item.tags,
            ),
          );
          inserted++;
        }
      }
    }
    return CsvImportCommitResult(
      insertedCount: inserted,
      updatedCount: 0,
      skippedCount: plan.items.length - inserted,
      primaryDeckId: deckId,
    );
  }
}

/// Programmable [FileTransferService] test double.
class FakeFileTransferService implements FileTransferService {
  PickedCsvFile? nextPickedFile;
  String? nextSavedPath = '/tmp/exported.csv';
  ShareTransferOutcome nextShareOutcome = const ShareTransferOutcome(
    kind: ShareOutcomeKind.shared,
  );

  final List<String> savedFileNames = <String>[];
  final List<String> sharedFileNames = <String>[];

  @override
  Future<PickedCsvFile?> pickCsvFile() async => nextPickedFile;

  @override
  Future<String?> saveCsvFile({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    savedFileNames.add(suggestedFileName);
    return nextSavedPath;
  }

  @override
  Future<ShareTransferOutcome> shareCsvFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    sharedFileNames.add(fileName);
    return nextShareOutcome;
  }
}

/// Controllable [IncomingCsvSource] test double for cold/warm intent tests.
class FakeIncomingCsvSource implements IncomingCsvSource {
  FakeIncomingCsvSource({this.initialPayload});

  IncomingCsvPayload? initialPayload;
  final StreamController<IncomingCsvPayload> _controller =
      StreamController<IncomingCsvPayload>.broadcast();

  void emitIncoming(IncomingCsvPayload payload) {
    _controller.add(payload);
  }

  void dispose() {
    unawaited(_controller.close());
  }

  @override
  Future<IncomingCsvPayload?> consumeInitialCsv() async {
    final payload = initialPayload;
    initialPayload = null;
    return payload;
  }

  @override
  Stream<IncomingCsvPayload> watchIncomingCsv() => _controller.stream;
}

/// In-memory [SecureKeyValueStore] double (never touches OS keychains).
class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

/// In-memory [AiSettingsStore] double.
class InMemoryAiSettingsStore implements AiSettingsStore {
  InMemoryAiSettingsStore({
    AiSettings? initial,
    String? initialApiKey,
  }) : _settings =
           initial ??
           AiSettings(
             hasApiKey: initialApiKey != null && initialApiKey.isNotEmpty,
           ),
       _apiKey = initialApiKey;

  AiSettings _settings;
  String? _apiKey;
  final StreamController<AiSettings> _controller =
      StreamController<AiSettings>.broadcast();

  void dispose() {
    unawaited(_controller.close());
  }

  @override
  Future<AiSettings> loadSettings() async => _settings;

  @override
  Stream<AiSettings> watchSettings() async* {
    yield _settings;
    yield* _controller.stream;
  }

  @override
  Future<String?> readApiKey() async => _apiKey;

  @override
  Future<void> saveSettings({
    required String baseUrl,
    required String model,
    String? apiKey,
    bool updateApiKey = false,
  }) async {
    if (updateApiKey) {
      _apiKey = (apiKey == null || apiKey.isEmpty) ? null : apiKey;
    }
    _settings = _settings.copyWith(
      baseUrl: baseUrl.trim(),
      model: model.trim(),
      hasApiKey: _apiKey != null && _apiKey!.isNotEmpty,
    );
    if (!_controller.isClosed) {
      _controller.add(_settings);
    }
  }

  @override
  Future<void> clearApiKey() async {
    _apiKey = null;
    _settings = _settings.copyWith(hasApiKey: false);
    if (!_controller.isClosed) {
      _controller.add(_settings);
    }
  }

  @override
  Future<void> setPrivacyConfirmed(bool confirmed) async {
    _settings = _settings.copyWith(privacyConfirmed: confirmed);
    if (!_controller.isClosed) {
      _controller.add(_settings);
    }
  }
}

/// Programmable [AiQuizService] test double.
class FakeAiQuizService implements AiQuizService {
  QuizGenerationResult? nextResult;
  AiQuizException? nextError;
  Duration simulatedDelay = Duration.zero;
  int generateCallCount = 0;
  int testConnectionCallCount = 0;

  @override
  Future<void> testConnection({
    String? baseUrlOverride,
    String? modelOverride,
    String? apiKeyOverride,
    AiCancellationToken? cancelToken,
  }) async {
    testConnectionCallCount++;
    if (simulatedDelay > Duration.zero) {
      await Future.any<void>(<Future<void>>[
        Future<void>.delayed(simulatedDelay),
        if (cancelToken != null) cancelToken.onCancel,
      ]);
    }
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消请求',
      );
    }
    if (nextError != null) {
      throw nextError!;
    }
  }

  @override
  Future<QuizGenerationResult> generateQuiz({
    required List<Flashcard> cards,
    required int questionCount,
    AiCancellationToken? cancelToken,
  }) async {
    generateCallCount++;
    if (simulatedDelay > Duration.zero) {
      await Future.any<void>(<Future<void>>[
        Future<void>.delayed(simulatedDelay),
        if (cancelToken != null) cancelToken.onCancel,
      ]);
    }
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消生成',
      );
    }
    if (nextError != null) {
      throw nextError!;
    }
    if (nextResult != null) {
      return nextResult!;
    }
    final generated = cards
        .take(questionCount)
        .map(
          (card) => QuizQuestion(
            cardId: card.id,
            question: '「${card.front}」对应的答案是什么？',
            options: <String>[card.back, '干扰项 A', '干扰项 B', '干扰项 C'],
            answerIndex: 0,
            explanation: '对应原卡背面：${card.back}',
          ),
        )
        .toList();
    return QuizGenerationResult(
      questions: generated,
      requestedCount: questionCount,
    );
  }
}

/// Recording [AppFeatureLauncher] test double for isolated widget tests.
class RecordingAppFeatureLauncher implements AppFeatureLauncher {
  final List<String> openedDeckReviewIds = <String>[];
  int openAllDueCount = 0;
  int resumeReviewCount = 0;
  final List<({String? deckId, List<String>? cardIds})> practiceLaunches =
      <({String? deckId, List<String>? cardIds})>[];
  final List<String?> csvImportDefaultDeckIds = <String?>[];
  final List<({String? deckId, List<String>? selectedCardIds})> aiQuizLaunches =
      <({String? deckId, List<String>? selectedCardIds})>[];
  final List<({String deckId, Flashcard? card})> cardEditorLaunches =
      <({String deckId, Flashcard? card})>[];
  final List<int> switchedTabs = <int>[];

  Future<bool> Function(BuildContext context, String deckId, Flashcard? card)?
  onOpenCardEditor;

  @override
  Future<void> openDeckReview(BuildContext context, String deckId) async {
    openedDeckReviewIds.add(deckId);
  }

  @override
  Future<void> openAllDueReview(BuildContext context) async {
    openAllDueCount++;
  }

  @override
  Future<void> resumeActiveReview(BuildContext context) async {
    resumeReviewCount++;
  }

  @override
  Future<void> openPracticeReview(
    BuildContext context, {
    String? deckId,
    List<String>? cardIds,
  }) async {
    practiceLaunches.add((deckId: deckId, cardIds: cardIds));
  }

  @override
  Future<void> openCsvImportFlow(
    BuildContext context, {
    String? defaultDeckId,
    PickedCsvFile? preloadedFile,
    IncomingCsvPayload? incomingPayload,
  }) async {
    csvImportDefaultDeckIds.add(defaultDeckId);
  }

  @override
  Future<void> openAiQuiz(
    BuildContext context, {
    String? deckId,
    List<String>? selectedCardIds,
  }) async {
    aiQuizLaunches.add((deckId: deckId, selectedCardIds: selectedCardIds));
  }

  @override
  Future<bool> openCardEditor(
    BuildContext context, {
    required String deckId,
    Flashcard? card,
  }) async {
    cardEditorLaunches.add((deckId: deckId, card: card));
    if (onOpenCardEditor != null) {
      return onOpenCardEditor!(context, deckId, card);
    }
    return false;
  }

  @override
  void switchToTab(BuildContext context, int tabIndex) {
    switchedTabs.add(tabIndex);
  }
}

/// Pre-wired in-memory test harness supplying Riverpod `overrides` for all
/// contracts in `app_providers.dart`.
class TestAppHarness {
  TestAppHarness._({
    required this.clock,
    required this.prefs,
    required this.deckRepo,
    required this.scheduler,
    required this.reviewRepo,
    required this.csvCodec,
    required this.csvAnalyzer,
    required this.csvExchange,
    required this.fileTransfer,
    required this.incomingCsv,
    required this.secureStore,
    required this.aiSettings,
    required this.aiQuiz,
    required this.launcher,
  });

  static Future<TestAppHarness> create({
    DateTime? initialNow,
    Map<String, Object> initialPrefs = const <String, Object>{},
  }) async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    final prefs = await SharedPreferences.getInstance();
    final clock = FakeClock(initialNow);
    late final InMemoryReviewRepository reviewRepo;
    final deckRepo = InMemoryDeckRepository(
      clock: clock,
      onCardsChanged: (ids) =>
          reviewRepo.syncSessionAfterCardEditOrDelete(affectedCardIds: ids),
    );
    const scheduler = FakeReviewScheduler();
    reviewRepo = InMemoryReviewRepository(
      deckRepo: deckRepo,
      clock: clock,
      scheduler: scheduler,
    );
    const csvCodec = FakeCsvCodec();
    final csvAnalyzer = FakeCsvImportAnalyzer(deckRepo: deckRepo);
    final csvExchange = FakeCsvExchangeService(
      deckRepo: deckRepo,
      codec: csvCodec,
    );
    return TestAppHarness._(
      clock: clock,
      prefs: prefs,
      deckRepo: deckRepo,
      scheduler: scheduler,
      reviewRepo: reviewRepo,
      csvCodec: csvCodec,
      csvAnalyzer: csvAnalyzer,
      csvExchange: csvExchange,
      fileTransfer: FakeFileTransferService(),
      incomingCsv: FakeIncomingCsvSource(),
      secureStore: InMemorySecureKeyValueStore(),
      aiSettings: InMemoryAiSettingsStore(),
      aiQuiz: FakeAiQuizService(),
      launcher: RecordingAppFeatureLauncher(),
    );
  }

  final FakeClock clock;
  final SharedPreferences prefs;
  final InMemoryDeckRepository deckRepo;
  final FakeReviewScheduler scheduler;
  final InMemoryReviewRepository reviewRepo;
  final FakeCsvCodec csvCodec;
  final FakeCsvImportAnalyzer csvAnalyzer;
  final FakeCsvExchangeService csvExchange;
  final FakeFileTransferService fileTransfer;
  final FakeIncomingCsvSource incomingCsv;
  final InMemorySecureKeyValueStore secureStore;
  final InMemoryAiSettingsStore aiSettings;
  final FakeAiQuizService aiQuiz;
  final RecordingAppFeatureLauncher launcher;

  List<Override> get overrides => <Override>[
    clockProvider.overrideWithValue(clock),
    sharedPreferencesProvider.overrideWithValue(prefs),
    deckRepositoryProvider.overrideWithValue(deckRepo),
    reviewSchedulerProvider.overrideWithValue(scheduler),
    reviewRepositoryProvider.overrideWithValue(reviewRepo),
    csvCodecProvider.overrideWithValue(csvCodec),
    csvImportAnalyzerProvider.overrideWithValue(csvAnalyzer),
    csvExchangeServiceProvider.overrideWithValue(csvExchange),
    fileTransferServiceProvider.overrideWithValue(fileTransfer),
    incomingCsvSourceProvider.overrideWithValue(incomingCsv),
    secureKeyValueStoreProvider.overrideWithValue(secureStore),
    aiSettingsStoreProvider.overrideWithValue(aiSettings),
    aiQuizServiceProvider.overrideWithValue(aiQuiz),
    appFeatureLauncherProvider.overrideWithValue(launcher),
  ];

  void dispose() {
    deckRepo.dispose();
    reviewRepo.dispose();
    incomingCsv.dispose();
    aiSettings.dispose();
  }
}
