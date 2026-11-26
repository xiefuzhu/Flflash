import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/clock/clock.dart';
import '../../core/contracts/contracts.dart';
import '../../core/database/app_database.dart';
import '../../core/models/models.dart';
import 'review_scheduler.dart';

/// SharedPreferences key storing the per-deck daily newly-introduced card limit.
///
/// Must stay identical to `DriftDeckRepository`'s preference key so deck
/// summaries and session queue builders share the exact same quota setting.
const String kPrefDailyNewCardsPerDeck = 'daily_new_cards_per_deck';

/// Maximum number of bind variables per `IN (...)` batch query in SQLite.
const int _kSqliteMaxVariableChunk = 500;

/// Drift-backed SQLite implementation of [ReviewRepository].
///
/// Enforces:
/// - Single global `active` session (`uq_review_sessions_single_active`)
/// - `04:00` local logical-day rollover and cross-day session rebuild
/// - Per-deck daily newly-introduced card quota (`0..100`, default `20`)
/// - Head-of-queue eligibility validation prior to presenting a card
/// - Single-transaction idempotent rating persistence guarded by `actionToken`
/// - In-place card edit / delete / move session synchronization
class DriftReviewRepository implements ReviewRepository {
  DriftReviewRepository({
    required this._db,
    ReviewScheduler? scheduler,
    this._prefs,
    Clock? clock,
    this._dailyNewCardsPrefKey = kPrefDailyNewCardsPerDeck,
    this._onDailyNewLimitChanged,
    this._uuid = const Uuid(),
  }) : _clock = clock ?? const SystemClock(),
       _scheduler =
           scheduler ?? DefaultReviewScheduler(clock: clock ?? const SystemClock());

  final AppDatabase _db;
  final Clock _clock;
  final ReviewScheduler _scheduler;
  final SharedPreferences? _prefs;
  final String _dailyNewCardsPrefKey;
  final VoidCallback? _onDailyNewLimitChanged;
  final Uuid _uuid;

  int _fallbackDailyNewLimit = kDefaultDailyNewCardsPerDeck;

  final StreamController<void> _externalRefreshController =
      StreamController<void>.broadcast();

  /// Triggers active stream listeners when non-SQLite state (such as
  /// [SharedPreferences] daily limit) changes.
  void notifyExternalChange() {
    if (!_externalRefreshController.isClosed) {
      _externalRefreshController.add(null);
    }
  }

  /// Releases internal broadcast stream resources.
  void dispose() {
    unawaited(_externalRefreshController.close());
  }

  @override
  Future<int> getDailyNewCardsPerDeck() async {
    final stored = _prefs?.getInt(_dailyNewCardsPrefKey);
    final raw = stored ?? _fallbackDailyNewLimit;
    return raw.clamp(kMinDailyNewCardsPerDeck, kMaxDailyNewCardsPerDeck);
  }

  @override
  Future<void> setDailyNewCardsPerDeck(int limit) async {
    final clamped = limit.clamp(
      kMinDailyNewCardsPerDeck,
      kMaxDailyNewCardsPerDeck,
    );
    _fallbackDailyNewLimit = clamped;
    if (_prefs != null) {
      await _prefs.setInt(_dailyNewCardsPrefKey, clamped);
    }
    _onDailyNewLimitChanged?.call();
    notifyExternalChange();
  }

  @override
  Stream<TodayProgress> watchTodayProgress({DateTime? now}) {
    return _watchDerived<TodayProgress>(
      () => getTodayProgress(now: now),
    );
  }

  @override
  Future<TodayProgress> getTodayProgress({DateTime? now}) async {
    final refNow = now ?? _clock.now();
    final nowMs = refNow.millisecondsSinceEpoch;
    final todayKey = _scheduler.logicalDayKey(refNow);
    final tomorrowStartMs = _scheduler.computeNextDueAtMs(refNow, 1);
    final dayAfterTomorrowStartMs = _scheduler.computeNextDueAtMs(refNow, 2);

    final stateRows = await _db
        .customSelect(
          'SELECT s.card_id, s.streak, s.interval_days, s.due_at_ms, '
          '       s.learning_remaining, s.learning_day_key, '
          '       s.last_reviewed_at_ms, s.total_reviews, s.lapse_count '
          'FROM card_review_states s '
          'INNER JOIN cards c ON c.id = s.card_id',
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();

    var learningCardCount = 0;
    var learningRemainingReps = 0;
    var dueReviewCardCount = 0;
    var tomorrowDueCardCount = 0;

    for (final row in stateRows) {
      final learningRemaining = row.read<int>('learning_remaining');
      final learningDayKey = row.readNullable<int>('learning_day_key');
      final dueAtMs = row.read<int>('due_at_ms');

      if (learningRemaining > 0) {
        learningCardCount++;
        final effectiveRem = learningDayKey == todayKey
            ? learningRemaining
            : kDailyLearningReps;
        learningRemainingReps += effectiveRem;
      } else {
        if (dueAtMs <= nowMs) {
          dueReviewCardCount++;
        } else if (dueAtMs >= tomorrowStartMs &&
            dueAtMs < dayAfterTomorrowStartMs) {
          tomorrowDueCardCount++;
        }
      }
    }

    final activeSession = await getActiveSession(now: refNow);
    return TodayProgress(
      learningCardCount: learningCardCount,
      learningRemainingReps: learningRemainingReps,
      dueReviewCardCount: dueReviewCardCount,
      tomorrowDueCardCount: tomorrowDueCardCount,
      activeSession: activeSession,
    );
  }

  /// Returns the earliest future `dueAtMs` among graduated cards (optionally
  /// scoped to [deckId]), or `null` if none are scheduled in the future.
  Future<int?> getEarliestFutureDueAtMs({
    String? deckId,
    DateTime? now,
  }) async {
    final refNow = now ?? _clock.now();
    final nowMs = refNow.millisecondsSinceEpoch;
    final hasDeck = deckId != null && deckId.trim().isNotEmpty;
    final row = await _db
        .customSelect(
          'SELECT MIN(s.due_at_ms) AS next_due '
          'FROM card_review_states s '
          'INNER JOIN cards c ON c.id = s.card_id '
          'WHERE s.learning_remaining = 0 '
          '  AND s.due_at_ms > ? '
          '${hasDeck ? '  AND c.deck_id = ? ' : ''}',
          variables: <Variable<Object>>[
            Variable.withInt(nowMs),
            if (hasDeck) Variable.withString(deckId.trim()),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .getSingle();
    return row.readNullable<int>('next_due');
  }

  @override
  Stream<ReviewSessionSnapshot?> watchActiveSession({DateTime? now}) {
    return _watchDerived<ReviewSessionSnapshot?>(
      () => getActiveSession(now: now),
    );
  }

  @override
  Future<ReviewSessionSnapshot?> getActiveSession({DateTime? now}) async {
    final refNow = now ?? _clock.now();
    final activeRow = await _findActiveSessionRow();
    if (activeRow == null) {
      return null;
    }

    // Project active session without mutating DB so stream observers stay pure.
    final scopeType = ReviewScopeType.fromDbValue(activeRow.scopeType);
    final rawQueue = decodeReviewQueueJson(activeRow.queueJson);
    final validQueue = await _filterEligibleQueueItems(
      queue: rawQueue,
      scopeType: scopeType,
      deckId: activeRow.deckId,
      refNow: refNow,
    );
    if (validQueue.isEmpty) {
      return null;
    }

    final headChanged = validQueue.first.cardId != rawQueue.first.cardId;
    final effectiveRevealed =
        !headChanged &&
        activeRow.logicalDayKey == _scheduler.logicalDayKey(refNow) &&
        activeRow.isRevealed != 0;

    return _buildSnapshotFromParts(
      sessionId: activeRow.id,
      scopeType: scopeType,
      deckId: activeRow.deckId,
      status: ReviewSessionStatus.active,
      logicalDayKey: _scheduler.logicalDayKey(refNow),
      stepSequence: activeRow.stepSequence,
      isRevealed: effectiveRevealed,
      queue: validQueue,
      startedAtMs: activeRow.startedAtMs,
      updatedAtMs: activeRow.updatedAtMs,
      refNow: refNow,
    );
  }

  @override
  Future<ReviewSessionSnapshot?> resumeActiveSession({DateTime? now}) async {
    final refNow = now ?? _clock.now();
    return _db.transaction<ReviewSessionSnapshot?>(() async {
      final activeRow = await _findActiveSessionRow();
      if (activeRow == null) {
        return null;
      }

      final todayKey = _scheduler.logicalDayKey(refNow);
      final nowMs = refNow.millisecondsSinceEpoch;
      final scopeType = ReviewScopeType.fromDbValue(activeRow.scopeType);

      if (activeRow.logicalDayKey != todayKey) {
        await _normalizeCrossDayLearningStatesInDb(refNow);

        if (scopeType == ReviewScopeType.practice) {
          // Practice sessions do not touch formal scheduling; keep valid items
          // or rebuild from deckId while updating logicalDayKey and unrevealing.
          final rawQueue = decodeReviewQueueJson(activeRow.queueJson);
          final validQueue = await _filterEligibleQueueItems(
            queue: rawQueue,
            scopeType: scopeType,
            deckId: activeRow.deckId,
            refNow: refNow,
          );
          if (validQueue.isEmpty) {
            await _updateSessionStatus(
              sessionId: activeRow.id,
              status: ReviewSessionStatus.completed,
              queue: const <ReviewQueueItem>[],
              isRevealed: false,
              nowMs: nowMs,
            );
            return null;
          }
          await (_db.update(
            _db.reviewSessions,
          )..where((s) => s.id.equals(activeRow.id))).write(
            ReviewSessionsCompanion(
              queueJson: Value<String>(encodeReviewQueueJson(validQueue)),
              isRevealed: const Value<int>(0),
              logicalDayKey: Value<int>(todayKey),
              updatedAtMs: Value<int>(nowMs),
            ),
          );
          final refreshed = await _findSessionRowById(activeRow.id);
          return _buildSnapshotFromRow(refreshed!, refNow);
        }

        // Formal session (`deck` or `allDue`) crossed 04:00: end the stale
        // session and rebuild a fresh session under today's rules.
        await _abandonSessionById(activeRow.id, nowMs);
        final rebuiltQueue = scopeType == ReviewScopeType.deck &&
                activeRow.deckId != null
            ? await _buildDeckQueue(activeRow.deckId!, refNow)
            : await _buildAllDueQueue(refNow);

        if (rebuiltQueue.isEmpty) {
          return null;
        }

        final created = await _insertSessionRow(
          scopeType: scopeType,
          deckId: activeRow.deckId,
          queue: rebuiltQueue,
          logicalDayKey: todayKey,
          nowMs: nowMs,
        );
        return _buildSnapshotFromRow(created, refNow);
      }

      // Same logical day: validate head-of-queue & prune ineligible items.
      final reconciled = await _reconcileActiveSessionRowInTx(
        activeRow,
        refNow,
      );
      if (reconciled == null ||
          reconciled.status != ReviewSessionStatus.active.dbValue) {
        return null;
      }
      return _buildSnapshotFromRow(reconciled, refNow);
    });
  }

  @override
  Future<ReviewSessionSnapshot> startOrResumeDeckSession(
    String deckId, {
    bool forceAbandonOther = false,
  }) async {
    final trimmedDeckId = deckId.trim();
    if (trimmedDeckId.isEmpty) {
      throw ArgumentError.value(deckId, 'deckId', 'deckId cannot be empty');
    }

    final refNow = _clock.now();
    return _db.transaction<ReviewSessionSnapshot>(() async {
      final todayKey = _scheduler.logicalDayKey(refNow);
      final nowMs = refNow.millisecondsSinceEpoch;
      final existingRow = await _findActiveSessionRow();

      if (existingRow != null) {
        final existingScope = ReviewScopeType.fromDbValue(existingRow.scopeType);
        final isSameDeck =
            existingScope == ReviewScopeType.deck &&
            existingRow.deckId == trimmedDeckId;

        if (isSameDeck && existingRow.logicalDayKey == todayKey) {
          await _normalizeCrossDayLearningStatesInDb(
            refNow,
            deckId: trimmedDeckId,
          );
          final reconciled = await _reconcileActiveSessionRowInTx(
            existingRow,
            refNow,
          );
          if (reconciled != null &&
              reconciled.status == ReviewSessionStatus.active.dbValue) {
            return _buildSnapshotFromRow(reconciled, refNow);
          }
          // Existing session had 0 eligible cards left and was marked completed;
          // fall through to draw any newly available cards for this deck.
        } else if (isSameDeck && existingRow.logicalDayKey != todayKey) {
          // Crossed 04:00 for the same deck: end yesterday's session and
          // rebuild under today's rules.
          await _abandonSessionById(existingRow.id, nowMs);
        } else {
          // Different scope or different deck.
          final conflictSnap = await _checkConflictOrFinalizeEmptyInTx(
            existingRow: existingRow,
            forceAbandonOther: forceAbandonOther,
            refNow: refNow,
          );
          if (conflictSnap != null) {
            throw ActiveSessionConflictException(conflictSnap);
          }
        }
      }

      await _normalizeCrossDayLearningStatesInDb(
        refNow,
        deckId: trimmedDeckId,
      );
      final queue = await _buildDeckQueue(trimmedDeckId, refNow);
      final created = await _insertSessionRow(
        scopeType: ReviewScopeType.deck,
        deckId: trimmedDeckId,
        queue: queue,
        logicalDayKey: todayKey,
        nowMs: nowMs,
      );
      return _buildSnapshotFromRow(created, refNow);
    });
  }

  @override
  Future<ReviewSessionSnapshot> startAllDueSession({
    bool forceAbandonOther = false,
  }) async {
    final refNow = _clock.now();
    return _db.transaction<ReviewSessionSnapshot>(() async {
      final todayKey = _scheduler.logicalDayKey(refNow);
      final nowMs = refNow.millisecondsSinceEpoch;
      final existingRow = await _findActiveSessionRow();

      if (existingRow != null) {
        final existingScope = ReviewScopeType.fromDbValue(existingRow.scopeType);
        if (existingScope == ReviewScopeType.allDue &&
            existingRow.logicalDayKey != todayKey) {
          await _abandonSessionById(existingRow.id, nowMs);
        } else {
          final conflictSnap = await _checkConflictOrFinalizeEmptyInTx(
            existingRow: existingRow,
            forceAbandonOther: forceAbandonOther,
            refNow: refNow,
          );
          if (conflictSnap != null) {
            throw ActiveSessionConflictException(conflictSnap);
          }
        }
      }

      await _normalizeCrossDayLearningStatesInDb(refNow);
      final queue = await _buildAllDueQueue(refNow);
      final created = await _insertSessionRow(
        scopeType: ReviewScopeType.allDue,
        deckId: null,
        queue: queue,
        logicalDayKey: todayKey,
        nowMs: nowMs,
      );
      return _buildSnapshotFromRow(created, refNow);
    });
  }

  @override
  Future<ReviewSessionSnapshot> startPracticeSession({
    String? deckId,
    List<String>? cardIds,
    bool forceAbandonOther = false,
  }) async {
    final normalizedDeckId =
        (deckId != null && deckId.trim().isNotEmpty) ? deckId.trim() : null;
    final refNow = _clock.now();

    return _db.transaction<ReviewSessionSnapshot>(() async {
      final todayKey = _scheduler.logicalDayKey(refNow);
      final nowMs = refNow.millisecondsSinceEpoch;
      final existingRow = await _findActiveSessionRow();

      if (existingRow != null) {
        final conflictSnap = await _checkConflictOrFinalizeEmptyInTx(
          existingRow: existingRow,
          forceAbandonOther: forceAbandonOther,
          refNow: refNow,
        );
        if (conflictSnap != null) {
          throw ActiveSessionConflictException(conflictSnap);
        }
      }

      final queue = await _buildPracticeQueue(
        deckId: normalizedDeckId,
        cardIds: cardIds,
      );
      final created = await _insertSessionRow(
        scopeType: ReviewScopeType.practice,
        deckId: normalizedDeckId,
        queue: queue,
        logicalDayKey: todayKey,
        nowMs: nowMs,
      );
      return _buildSnapshotFromRow(created, refNow);
    });
  }

  @override
  Future<void> abandonActiveSession() async {
    final nowMs = _clock.now().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.reviewSessions)
            ..where((s) => s.status.equals(ReviewSessionStatus.active.dbValue)))
          .write(
            ReviewSessionsCompanion(
              status: Value<String>(ReviewSessionStatus.abandoned.dbValue),
              isRevealed: const Value<int>(0),
              updatedAtMs: Value<int>(nowMs),
            ),
          );
    });
  }

  @override
  Future<ReviewSessionSnapshot> markCurrentCardRevealed(
    String sessionId,
  ) async {
    final refNow = _clock.now();
    return _db.transaction<ReviewSessionSnapshot>(() async {
      final row = await _findSessionRowById(sessionId);
      if (row == null) {
        throw StateError('Review session not found: $sessionId');
      }
      if (row.status != ReviewSessionStatus.active.dbValue) {
        return _buildSnapshotFromRow(row, refNow);
      }

      final reconciled = await _reconcileActiveSessionRowInTx(row, refNow);
      if (reconciled == null) {
        throw StateError('Review session not found: $sessionId');
      }
      if (reconciled.status != ReviewSessionStatus.active.dbValue) {
        return _buildSnapshotFromRow(reconciled, refNow);
      }

      if (reconciled.isRevealed == 0) {
        final nowMs = refNow.millisecondsSinceEpoch;
        await (_db.update(
          _db.reviewSessions,
        )..where((s) => s.id.equals(sessionId))).write(
          ReviewSessionsCompanion(
            isRevealed: const Value<int>(1),
            updatedAtMs: Value<int>(nowMs),
          ),
        );
      }
      final updatedRow = await _findSessionRowById(sessionId);
      return _buildSnapshotFromRow(updatedRow!, refNow);
    });
  }

  @override
  Future<ReviewSessionSnapshot> submitRating({
    required String sessionId,
    required String actionToken,
    required Rating rating,
  }) async {
    final refNow = _clock.now();
    return _db.transaction<ReviewSessionSnapshot>(() async {
      final row = await _findSessionRowById(sessionId);
      if (row == null) {
        throw StateError('Review session not found: $sessionId');
      }

      // 1. Idempotency check in `review_logs` by unique `action_token`.
      final existingLog = await (_db.select(_db.reviewLogs)
            ..where((l) => l.actionToken.equals(actionToken)))
          .getSingleOrNull();
      if (existingLog != null) {
        return _buildSnapshotFromRow(row, refNow);
      }

      // If session is already completed/abandoned, return current snapshot.
      if (row.status != ReviewSessionStatus.active.dbValue) {
        return _buildSnapshotFromRow(row, refNow);
      }

      // If session crossed 04:00 while open on screen for a formal session,
      // normalize learning cards first and validate queue eligibility.
      final scopeType = ReviewScopeType.fromDbValue(row.scopeType);
      final todayKey = _scheduler.logicalDayKey(refNow);
      if (scopeType != ReviewScopeType.practice &&
          row.logicalDayKey != todayKey) {
        await _normalizeCrossDayLearningStatesInDb(
          refNow,
          deckId: row.deckId,
        );
      }

      final reconciled = await _reconcileActiveSessionRowInTx(row, refNow);
      if (reconciled == null ||
          reconciled.status != ReviewSessionStatus.active.dbValue) {
        final latest = await _findSessionRowById(sessionId);
        return _buildSnapshotFromRow(latest ?? row, refNow);
      }

      // Guard against stale or mismatched step token.
      final expectedToken = '${reconciled.id}:${reconciled.stepSequence}';
      if (actionToken != expectedToken) {
        return _buildSnapshotFromRow(reconciled, refNow);
      }

      final queue = List<ReviewQueueItem>.from(
        decodeReviewQueueJson(reconciled.queueJson),
      );
      if (queue.isEmpty) {
        return _buildSnapshotFromRow(reconciled, refNow);
      }

      final nowMs = refNow.millisecondsSinceEpoch;
      final head = queue.removeAt(0);

      if (scopeType == ReviewScopeType.practice) {
        final practiceDecision = _scheduler.applyPracticeRating(
          item: head,
          rating: rating,
        );
        if (practiceDecision.reappendToTail &&
            practiceDecision.nextItem != null) {
          queue.add(practiceDecision.nextItem!);
        }

        await _db.into(_db.reviewLogs).insert(
          ReviewLogsCompanion.insert(
            id: _uuid.v4(),
            sessionId: reconciled.id,
            cardId: head.cardId,
            actionToken: actionToken,
            rating: rating.dbValue,
            phase: ReviewPhase.practice.dbValue,
            prevStreak: 0,
            newStreak: 0,
            prevLearningRemaining: 0,
            newLearningRemaining: 0,
            scheduledDueAtMs: const Value<int?>(null),
            isPractice: const Value<int>(1),
            reviewedAtMs: nowMs,
          ),
        );
      } else {
        final stateRow = await (_db.select(_db.cardReviewStates)
              ..where((s) => s.cardId.equals(head.cardId)))
            .getSingleOrNull();
        final currentState =
            stateRow == null ? null : _mapReviewStateRow(stateRow);

        final decision = _scheduler.applyRating(
          cardId: head.cardId,
          currentState: currentState,
          rating: rating,
          now: refNow,
        );

        await _upsertCardReviewState(decision.nextState);

        await _db.into(_db.reviewLogs).insert(
          ReviewLogsCompanion.insert(
            id: _uuid.v4(),
            sessionId: reconciled.id,
            cardId: head.cardId,
            actionToken: actionToken,
            rating: rating.dbValue,
            phase: decision.phaseBefore.dbValue,
            prevStreak: decision.prevStreak,
            newStreak: decision.newStreak,
            prevLearningRemaining: decision.prevLearningRemaining,
            newLearningRemaining: decision.newLearningRemaining,
            scheduledDueAtMs: Value<int?>(decision.scheduledDueAtMs),
            isPractice: const Value<int>(0),
            reviewedAtMs: nowMs,
          ),
        );

        if (decision.reinsertInSession) {
          final insertIndex = math.min(kLearningReinsertGap, queue.length);
          queue.insert(insertIndex, ReviewQueueItem(cardId: head.cardId));
        }
      }

      // Re-validate remaining queue items so the new head is guaranteed eligible.
      final validNextQueue = await _filterEligibleQueueItems(
        queue: queue,
        scopeType: scopeType,
        deckId: reconciled.deckId,
        refNow: refNow,
      );
      final nextStatus = validNextQueue.isEmpty
          ? ReviewSessionStatus.completed
          : ReviewSessionStatus.active;

      await (_db.update(
        _db.reviewSessions,
      )..where((s) => s.id.equals(reconciled.id))).write(
        ReviewSessionsCompanion(
          queueJson: Value<String>(encodeReviewQueueJson(validNextQueue)),
          stepSequence: Value<int>(reconciled.stepSequence + 1),
          isRevealed: const Value<int>(0),
          status: Value<String>(nextStatus.dbValue),
          logicalDayKey: Value<int>(todayKey),
          updatedAtMs: Value<int>(nowMs),
        ),
      );

      final updatedRow = await _findSessionRowById(reconciled.id);
      return _buildSnapshotFromRow(updatedRow!, refNow);
    });
  }

  @override
  Future<void> syncSessionAfterCardEditOrDelete({
    Set<String> affectedCardIds = const <String>{},
  }) async {
    final refNow = _clock.now();
    await _db.transaction(() async {
      final activeRow = await _findActiveSessionRow();
      if (activeRow == null) {
        return;
      }

      final oldQueue = decodeReviewQueueJson(activeRow.queueJson);
      if (oldQueue.isEmpty) {
        await _updateSessionStatus(
          sessionId: activeRow.id,
          status: ReviewSessionStatus.completed,
          queue: const <ReviewQueueItem>[],
          isRevealed: false,
          nowMs: refNow.millisecondsSinceEpoch,
        );
        return;
      }

      if (affectedCardIds.isNotEmpty) {
        final queueIds = oldQueue.map((e) => e.cardId).toSet();
        if (queueIds.intersection(affectedCardIds).isEmpty) {
          return;
        }
      }

      final cardMap = await _fetchCardRowsByIds(oldQueue.map((e) => e.cardId));
      final filteredQueue = <ReviewQueueItem>[];
      for (final item in oldQueue) {
        final cardRow = cardMap[item.cardId];
        if (cardRow == null) {
          continue;
        }
        if (activeRow.deckId != null && cardRow.deckId != activeRow.deckId) {
          continue;
        }
        filteredQueue.add(item);
      }

      final nowMs = refNow.millisecondsSinceEpoch;
      if (filteredQueue.isEmpty) {
        await _updateSessionStatus(
          sessionId: activeRow.id,
          status: ReviewSessionStatus.completed,
          queue: const <ReviewQueueItem>[],
          isRevealed: false,
          nowMs: nowMs,
        );
        return;
      }

      final oldHeadId = oldQueue.first.cardId;
      final newHeadId = filteredQueue.first.cardId;
      final preserveRevealed =
          newHeadId == oldHeadId ? activeRow.isRevealed : 0;

      // Touch updatedAtMs even when only card text/tags changed so active
      // session stream listeners immediately receive the updated Flashcard.
      await (_db.update(
        _db.reviewSessions,
      )..where((s) => s.id.equals(activeRow.id))).write(
        ReviewSessionsCompanion(
          queueJson: Value<String>(encodeReviewQueueJson(filteredQueue)),
          isRevealed: Value<int>(preserveRevealed),
          updatedAtMs: Value<int>(nowMs),
        ),
      );
    });
    notifyExternalChange();
  }

  Stream<T> _watchDerived<T>(Future<T> Function() compute) {
    return Stream<T>.multi((MultiStreamController<T> controller) {
      var running = false;
      var pending = false;
      var cancelled = false;

      Future<void> emitLatest() async {
        if (running || cancelled) {
          pending = true;
          return;
        }
        running = true;
        try {
          do {
            pending = false;
            final value = await compute();
            if (!cancelled && !controller.isClosed) {
              controller.add(value);
            }
          } while (pending && !cancelled && !controller.isClosed);
        } catch (error, stackTrace) {
          if (!cancelled && !controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        } finally {
          running = false;
        }
      }

      final dbSub = _db
          .customSelect(
            'SELECT 1',
            readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
              _db.decks,
              _db.cards,
              _db.cardReviewStates,
              _db.reviewSessions,
              _db.reviewLogs,
            },
          )
          .watch()
          .listen(
            (_) {
              unawaited(emitLatest());
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!cancelled && !controller.isClosed) {
                controller.addError(error, stackTrace);
              }
            },
          );

      final externalSub = _externalRefreshController.stream.listen((_) {
        unawaited(emitLatest());
      });

      controller.onResume = () {
        unawaited(emitLatest());
      };

      unawaited(emitLatest());

      controller.onCancel = () async {
        cancelled = true;
        await dbSub.cancel();
        await externalSub.cancel();
      };
    });
  }

  Future<ReviewSessionRow?> _findActiveSessionRow() {
    return (_db.select(_db.reviewSessions)
          ..where((s) => s.status.equals(ReviewSessionStatus.active.dbValue))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<ReviewSessionRow?> _findSessionRowById(String sessionId) {
    return (_db.select(_db.reviewSessions)
          ..where((s) => s.id.equals(sessionId))
          ..limit(1))
        .getSingleOrNull();
  }

  /// Checks whether [existingRow] actually has unfinished eligible cards.
  ///
  /// - If [existingRow] has 0 eligible cards left, finalizes it as `completed`
  ///   and returns `null` (no conflict).
  /// - Otherwise, if [forceAbandonOther] is `true`, marks [existingRow] as
  ///   `abandoned` in the current transaction and returns `null`.
  /// - Otherwise returns the [ReviewSessionSnapshot] to report in
  ///   [ActiveSessionConflictException].
  Future<ReviewSessionSnapshot?> _checkConflictOrFinalizeEmptyInTx({
    required ReviewSessionRow existingRow,
    required bool forceAbandonOther,
    required DateTime refNow,
  }) async {
    final nowMs = refNow.millisecondsSinceEpoch;
    final scopeType = ReviewScopeType.fromDbValue(existingRow.scopeType);
    final rawQueue = decodeReviewQueueJson(existingRow.queueJson);
    final validQueue = await _filterEligibleQueueItems(
      queue: rawQueue,
      scopeType: scopeType,
      deckId: existingRow.deckId,
      refNow: refNow,
    );

    if (validQueue.isEmpty) {
      await _updateSessionStatus(
        sessionId: existingRow.id,
        status: ReviewSessionStatus.completed,
        queue: const <ReviewQueueItem>[],
        isRevealed: false,
        nowMs: nowMs,
      );
      return null;
    }

    if (forceAbandonOther) {
      await _abandonSessionById(existingRow.id, nowMs);
      return null;
    }

    return _buildSnapshotFromParts(
      sessionId: existingRow.id,
      scopeType: scopeType,
      deckId: existingRow.deckId,
      status: ReviewSessionStatus.active,
      logicalDayKey: existingRow.logicalDayKey,
      stepSequence: existingRow.stepSequence,
      isRevealed:
          validQueue.first.cardId == rawQueue.first.cardId &&
          existingRow.isRevealed != 0,
      queue: validQueue,
      startedAtMs: existingRow.startedAtMs,
      updatedAtMs: existingRow.updatedAtMs,
      refNow: refNow,
    );
  }

  Future<void> _abandonSessionById(String sessionId, int nowMs) async {
    await (_db.update(
      _db.reviewSessions,
    )..where((s) => s.id.equals(sessionId))).write(
      ReviewSessionsCompanion(
        status: Value<String>(ReviewSessionStatus.abandoned.dbValue),
        isRevealed: const Value<int>(0),
        updatedAtMs: Value<int>(nowMs),
      ),
    );
  }

  Future<void> _updateSessionStatus({
    required String sessionId,
    required ReviewSessionStatus status,
    required List<ReviewQueueItem> queue,
    required bool isRevealed,
    required int nowMs,
  }) async {
    await (_db.update(
      _db.reviewSessions,
    )..where((s) => s.id.equals(sessionId))).write(
      ReviewSessionsCompanion(
        queueJson: Value<String>(encodeReviewQueueJson(queue)),
        isRevealed: Value<int>(isRevealed ? 1 : 0),
        status: Value<String>(status.dbValue),
        updatedAtMs: Value<int>(nowMs),
      ),
    );
  }

  Future<ReviewSessionRow> _insertSessionRow({
    required ReviewScopeType scopeType,
    required String? deckId,
    required List<ReviewQueueItem> queue,
    required int logicalDayKey,
    required int nowMs,
  }) async {
    final sessionId = _uuid.v4();
    final status = queue.isEmpty
        ? ReviewSessionStatus.completed
        : ReviewSessionStatus.active;
    await _db.into(_db.reviewSessions).insert(
      ReviewSessionsCompanion.insert(
        id: sessionId,
        scopeType: scopeType.dbValue,
        deckId: Value<String?>(deckId),
        queueJson: encodeReviewQueueJson(queue),
        stepSequence: const Value<int>(0),
        isRevealed: const Value<int>(0),
        status: status.dbValue,
        logicalDayKey: logicalDayKey,
        startedAtMs: nowMs,
        updatedAtMs: nowMs,
      ),
    );
    final inserted = await _findSessionRowById(sessionId);
    return inserted!;
  }

  /// Normalizes any learning cards (`learningRemaining > 0`) whose
  /// `learningDayKey != todayKey` via [_scheduler.normalizeForToday],
  /// resetting `learningRemaining = 4` while preserving `streak` and `lapseCount`.
  Future<void> _normalizeCrossDayLearningStatesInDb(
    DateTime refNow, {
    String? deckId,
  }) async {
    final todayKey = _scheduler.logicalDayKey(refNow);
    final rows = await _db
        .customSelect(
          'SELECT s.* '
          'FROM card_review_states s '
          'INNER JOIN cards c ON c.id = s.card_id '
          'WHERE s.learning_remaining > 0 '
          '  AND (s.learning_day_key IS NULL OR s.learning_day_key != ?) '
          '${deckId != null ? '  AND c.deck_id = ? ' : ''}',
          variables: <Variable<Object>>[
            Variable.withInt(todayKey),
            if (deckId != null) Variable.withString(deckId),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();

    for (final row in rows) {
      final state = CardReviewState(
        cardId: row.read<String>('card_id'),
        streak: row.read<int>('streak'),
        intervalDays: row.read<int>('interval_days'),
        dueAtMs: row.read<int>('due_at_ms'),
        learningRemaining: row.read<int>('learning_remaining'),
        learningDayKey: row.readNullable<int>('learning_day_key'),
        lastReviewedAtMs: row.read<int>('last_reviewed_at_ms'),
        totalReviews: row.read<int>('total_reviews'),
        lapseCount: row.read<int>('lapse_count'),
      );
      final normalized = _scheduler.normalizeForToday(state, refNow);
      if (normalized != state) {
        await _upsertCardReviewState(normalized);
      }
    }
  }

  Future<void> _upsertCardReviewState(CardReviewState state) async {
    await _db.into(_db.cardReviewStates).insertOnConflictUpdate(
      CardReviewStatesCompanion(
        cardId: Value<String>(state.cardId),
        streak: Value<int>(state.streak),
        intervalDays: Value<int>(state.intervalDays),
        dueAtMs: Value<int>(state.dueAtMs),
        learningRemaining: Value<int>(state.learningRemaining),
        learningDayKey: Value<int?>(state.learningDayKey),
        lastReviewedAtMs: Value<int>(state.lastReviewedAtMs),
        totalReviews: Value<int>(state.totalReviews),
        lapseCount: Value<int>(state.lapseCount),
      ),
    );
  }

  /// Validates head-of-queue and prunes ineligible items in [row], persisting
  /// changes if the queue or status changed.
  Future<ReviewSessionRow?> _reconcileActiveSessionRowInTx(
    ReviewSessionRow row,
    DateTime refNow,
  ) async {
    final scopeType = ReviewScopeType.fromDbValue(row.scopeType);
    final oldQueue = decodeReviewQueueJson(row.queueJson);
    final validQueue = await _filterEligibleQueueItems(
      queue: oldQueue,
      scopeType: scopeType,
      deckId: row.deckId,
      refNow: refNow,
    );

    final nowMs = refNow.millisecondsSinceEpoch;
    final todayKey = _scheduler.logicalDayKey(refNow);
    if (validQueue.isEmpty) {
      await _updateSessionStatus(
        sessionId: row.id,
        status: ReviewSessionStatus.completed,
        queue: const <ReviewQueueItem>[],
        isRevealed: false,
        nowMs: nowMs,
      );
      return _findSessionRowById(row.id);
    }

    final headChanged = validQueue.first.cardId != oldQueue.first.cardId;
    final nextRevealed = headChanged ? 0 : row.isRevealed;
    final queueChanged = !listEquals(validQueue, oldQueue);
    final dayChanged = row.logicalDayKey != todayKey;

    if (queueChanged || nextRevealed != row.isRevealed || dayChanged) {
      await (_db.update(
        _db.reviewSessions,
      )..where((s) => s.id.equals(row.id))).write(
        ReviewSessionsCompanion(
          queueJson: Value<String>(encodeReviewQueueJson(validQueue)),
          isRevealed: Value<int>(nextRevealed),
          logicalDayKey: Value<int>(todayKey),
          updatedAtMs: Value<int>(nowMs),
        ),
      );
      return _findSessionRowById(row.id);
    }
    return row;
  }

  /// Filters [queue] to cards that still exist, still belong to [deckId] (when
  /// deck-scoped), and (for formal sessions) are still learning, due, or new.
  Future<List<ReviewQueueItem>> _filterEligibleQueueItems({
    required List<ReviewQueueItem> queue,
    required ReviewScopeType scopeType,
    required String? deckId,
    required DateTime refNow,
  }) async {
    if (queue.isEmpty) {
      return const <ReviewQueueItem>[];
    }

    final ids = queue.map((e) => e.cardId).toList(growable: false);
    final cardMap = await _fetchCardRowsByIds(ids);
    final stateMap = scopeType == ReviewScopeType.practice
        ? const <String, CardReviewState>{}
        : await _fetchStateMapByCardIds(ids);

    final nowMs = refNow.millisecondsSinceEpoch;
    final filtered = <ReviewQueueItem>[];

    for (final item in queue) {
      final cardRow = cardMap[item.cardId];
      if (cardRow == null) {
        continue;
      }
      if (deckId != null && cardRow.deckId != deckId) {
        continue;
      }

      if (scopeType == ReviewScopeType.practice) {
        filtered.add(item);
        continue;
      }

      final state = stateMap[item.cardId];
      if (state == null) {
        // New card: valid in `deck` formal sessions, excluded from `allDue`.
        if (scopeType == ReviewScopeType.deck) {
          filtered.add(item);
        }
        continue;
      }

      if (state.learningRemaining > 0 || state.dueAtMs <= nowMs) {
        filtered.add(item);
      }
    }

    return List<ReviewQueueItem>.unmodifiable(filtered);
  }

  /// Builds queue for a single deck (`deck` mode):
  /// 1. Learning cards (`learning_remaining > 0`)
  /// 2. Due graduated review cards (`due_at_ms <= nowMs`, `due_at_ms ASC, sort_order ASC`)
  /// 3. New cards (`state IS NULL`, `sort_order ASC, created_at_ms ASC`), capped
  ///    by today's remaining daily new quota for [deckId]
  /// Total distinct cards capped at [kMaxSessionBatchSize] (`20`).
  Future<List<ReviewQueueItem>> _buildDeckQueue(
    String deckId,
    DateTime refNow,
  ) async {
    final nowMs = refNow.millisecondsSinceEpoch;
    final queue = <ReviewQueueItem>[];

    // 1. Learning cards in deck.
    final learningRows = await _db
        .customSelect(
          'SELECT c.id AS card_id '
          'FROM cards c '
          'INNER JOIN card_review_states s ON s.card_id = c.id '
          'WHERE c.deck_id = ? '
          '  AND s.learning_remaining > 0 '
          'ORDER BY c.sort_order ASC, c.created_at_ms ASC, c.id ASC '
          'LIMIT ?',
          variables: <Variable<Object>>[
            Variable.withString(deckId),
            Variable.withInt(kMaxSessionBatchSize),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();
    for (final row in learningRows) {
      queue.add(ReviewQueueItem(cardId: row.read<String>('card_id')));
    }
    if (queue.length >= kMaxSessionBatchSize) {
      return List<ReviewQueueItem>.unmodifiable(queue);
    }

    // 2. Due graduated review cards in deck.
    final remainingForDue = kMaxSessionBatchSize - queue.length;
    final dueRows = await _db
        .customSelect(
          'SELECT c.id AS card_id '
          'FROM cards c '
          'INNER JOIN card_review_states s ON s.card_id = c.id '
          'WHERE c.deck_id = ? '
          '  AND s.learning_remaining = 0 '
          '  AND s.due_at_ms <= ? '
          'ORDER BY s.due_at_ms ASC, c.sort_order ASC, c.created_at_ms ASC, c.id ASC '
          'LIMIT ?',
          variables: <Variable<Object>>[
            Variable.withString(deckId),
            Variable.withInt(nowMs),
            Variable.withInt(remainingForDue),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();
    for (final row in dueRows) {
      queue.add(ReviewQueueItem(cardId: row.read<String>('card_id')));
    }
    if (queue.length >= kMaxSessionBatchSize) {
      return List<ReviewQueueItem>.unmodifiable(queue);
    }

    // 3. New cards up to remaining daily new quota for this deck.
    final remainingQuota = await _computeRemainingDailyNewQuota(deckId, refNow);
    final newSlots = math.min(
      remainingQuota,
      kMaxSessionBatchSize - queue.length,
    );
    if (newSlots <= 0) {
      return List<ReviewQueueItem>.unmodifiable(queue);
    }

    final newRows = await _db
        .customSelect(
          'SELECT c.id AS card_id '
          'FROM cards c '
          'LEFT JOIN card_review_states s ON s.card_id = c.id '
          'WHERE c.deck_id = ? '
          '  AND s.card_id IS NULL '
          'ORDER BY c.sort_order ASC, c.created_at_ms ASC, c.id ASC '
          'LIMIT ?',
          variables: <Variable<Object>>[
            Variable.withString(deckId),
            Variable.withInt(newSlots),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();
    for (final row in newRows) {
      queue.add(ReviewQueueItem(cardId: row.read<String>('card_id')));
    }
    return List<ReviewQueueItem>.unmodifiable(queue);
  }

  /// Builds queue across all decks (`allDue` mode):
  /// Learning cards first, then due graduated review cards (excludes new cards),
  /// capped at [kMaxSessionBatchSize] (`20`).
  Future<List<ReviewQueueItem>> _buildAllDueQueue(DateTime refNow) async {
    final nowMs = refNow.millisecondsSinceEpoch;
    final queue = <ReviewQueueItem>[];

    final learningRows = await _db
        .customSelect(
          'SELECT c.id AS card_id '
          'FROM cards c '
          'INNER JOIN card_review_states s ON s.card_id = c.id '
          'INNER JOIN decks d ON d.id = c.deck_id '
          'WHERE s.learning_remaining > 0 '
          'ORDER BY d.sort_order ASC, c.sort_order ASC, c.created_at_ms ASC, c.id ASC '
          'LIMIT ?',
          variables: <Variable<Object>>[
            Variable.withInt(kMaxSessionBatchSize),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.decks,
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();
    for (final row in learningRows) {
      queue.add(ReviewQueueItem(cardId: row.read<String>('card_id')));
    }
    if (queue.length >= kMaxSessionBatchSize) {
      return List<ReviewQueueItem>.unmodifiable(queue);
    }

    final remainingForDue = kMaxSessionBatchSize - queue.length;
    final dueRows = await _db
        .customSelect(
          'SELECT c.id AS card_id '
          'FROM cards c '
          'INNER JOIN card_review_states s ON s.card_id = c.id '
          'WHERE s.learning_remaining = 0 '
          '  AND s.due_at_ms <= ? '
          'ORDER BY s.due_at_ms ASC, c.sort_order ASC, c.created_at_ms ASC, c.id ASC '
          'LIMIT ?',
          variables: <Variable<Object>>[
            Variable.withInt(nowMs),
            Variable.withInt(remainingForDue),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .get();
    for (final row in dueRows) {
      queue.add(ReviewQueueItem(cardId: row.read<String>('card_id')));
    }
    return List<ReviewQueueItem>.unmodifiable(queue);
  }

  /// Builds queue for free practice (`practice` mode) without reading or
  /// modifying `card_review_states`.
  Future<List<ReviewQueueItem>> _buildPracticeQueue({
    required String? deckId,
    required List<String>? cardIds,
  }) async {
    if (cardIds != null) {
      final uniqueIds = <String>[];
      final seen = <String>{};
      for (final rawId in cardIds) {
        final trimmed = rawId.trim();
        if (trimmed.isNotEmpty && seen.add(trimmed)) {
          uniqueIds.add(trimmed);
        }
      }
      if (uniqueIds.isEmpty) {
        return const <ReviewQueueItem>[];
      }
      final existingMap = await _fetchCardRowsByIds(uniqueIds);
      final queue = <ReviewQueueItem>[];
      for (final id in uniqueIds) {
        final cardRow = existingMap[id];
        if (cardRow == null) {
          continue;
        }
        if (deckId != null && cardRow.deckId != deckId) {
          continue;
        }
        queue.add(ReviewQueueItem(cardId: id));
        if (queue.length >= kMaxSessionBatchSize) {
          break;
        }
      }
      return List<ReviewQueueItem>.unmodifiable(queue);
    }

    if (deckId != null) {
      final rows = await (_db.select(_db.cards)
            ..where((c) => c.deckId.equals(deckId))
            ..orderBy(<OrderingTerm Function($CardsTable)>[
              (c) => OrderingTerm.asc(c.sortOrder),
              (c) => OrderingTerm.asc(c.createdAtMs),
              (c) => OrderingTerm.asc(c.id),
            ])
            ..limit(kMaxSessionBatchSize))
          .get();
      return List<ReviewQueueItem>.unmodifiable(
        rows.map((r) => ReviewQueueItem(cardId: r.id)),
      );
    }

    return const <ReviewQueueItem>[];
  }

  /// Computes remaining newly-introduced card quota for [deckId] on the logical
  /// day of [refNow], matching `DriftDeckRepository`'s exact SQL predicate.
  Future<int> _computeRemainingDailyNewQuota(
    String deckId,
    DateTime refNow,
  ) async {
    final dailyLimit = await getDailyNewCardsPerDeck();
    if (dailyLimit <= 0) {
      return 0;
    }

    final logicalDayStartMs =
        _scheduler.logicalDayStart(refNow).millisecondsSinceEpoch;
    final nextLogicalDayStartMs = _scheduler.computeNextDueAtMs(refNow, 1);

    final row = await _db
        .customSelect(
          'SELECT COUNT(DISTINCT l.card_id) AS introduced_today '
          'FROM review_logs l '
          'INNER JOIN cards c ON c.id = l.card_id '
          'WHERE c.deck_id = ? '
          '  AND l.is_practice = 0 '
          "  AND l.phase = 'new' "
          '  AND l.reviewed_at_ms >= ? '
          '  AND l.reviewed_at_ms < ?',
          variables: <Variable<Object>>[
            Variable.withString(deckId),
            Variable.withInt(logicalDayStartMs),
            Variable.withInt(nextLogicalDayStartMs),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.reviewLogs,
          },
        )
        .getSingle();

    final introducedToday = row.read<int>('introduced_today');
    return math.max(0, dailyLimit - introducedToday);
  }

  Future<ReviewSessionSnapshot> _buildSnapshotFromRow(
    ReviewSessionRow row,
    DateTime refNow,
  ) {
    return _buildSnapshotFromParts(
      sessionId: row.id,
      scopeType: ReviewScopeType.fromDbValue(row.scopeType),
      deckId: row.deckId,
      status: ReviewSessionStatus.fromDbValue(row.status),
      logicalDayKey: row.logicalDayKey,
      stepSequence: row.stepSequence,
      isRevealed: row.isRevealed != 0,
      queue: decodeReviewQueueJson(row.queueJson),
      startedAtMs: row.startedAtMs,
      updatedAtMs: row.updatedAtMs,
      refNow: refNow,
    );
  }

  Future<ReviewSessionSnapshot> _buildSnapshotFromParts({
    required String sessionId,
    required ReviewScopeType scopeType,
    required String? deckId,
    required ReviewSessionStatus status,
    required int logicalDayKey,
    required int stepSequence,
    required bool isRevealed,
    required List<ReviewQueueItem> queue,
    required int startedAtMs,
    required int updatedAtMs,
    required DateTime refNow,
  }) async {
    final todayKey = _scheduler.logicalDayKey(refNow);

    String? sessionDeckName;
    if (deckId != null) {
      final deckRow = await (_db.select(
        _db.decks,
      )..where((d) => d.id.equals(deckId))).getSingleOrNull();
      sessionDeckName = deckRow?.name;
    }

    Flashcard? headCard;
    String? headCardDeckName;
    CardReviewState? headReviewState;
    var remainingOperations = 0;

    if (queue.isNotEmpty && status == ReviewSessionStatus.active) {
      final headCardRow = await (_db.select(
        _db.cards,
      )..where((c) => c.id.equals(queue.first.cardId))).getSingleOrNull();

      if (scopeType == ReviewScopeType.practice) {
        remainingOperations = queue.length;
        if (headCardRow != null) {
          headCard = _mapCardRow(headCardRow, reviewState: null);
          headCardDeckName = await _loadDeckName(
            headCardRow.deckId,
            knownId: deckId,
            knownName: sessionDeckName,
          );
        }
      } else {
        final stateMap = await _fetchStateMapByCardIds(
          queue.map((e) => e.cardId),
        );
        for (final item in queue) {
          final st = stateMap[item.cardId];
          if (st == null) {
            remainingOperations += kDailyLearningReps;
          } else if (st.learningRemaining > 0) {
            remainingOperations += st.effectiveLearningRemaining(todayKey);
          } else {
            remainingOperations += 1;
          }
        }
        if (headCardRow != null) {
          final rawState = stateMap[headCardRow.id];
          headReviewState = rawState == null
              ? null
              : _scheduler.normalizeForToday(rawState, refNow);
          headCard = _mapCardRow(headCardRow, reviewState: headReviewState);
          headCardDeckName = await _loadDeckName(
            headCardRow.deckId,
            knownId: deckId,
            knownName: sessionDeckName,
          );
        }
      }
    }

    ReviewSessionSummary? completedSummary;
    if (status == ReviewSessionStatus.completed || queue.isEmpty) {
      completedSummary = await _computeSessionSummary(
        sessionId: sessionId,
        deckId: deckId,
        refNow: refNow,
      );
    }

    return ReviewSessionSnapshot(
      sessionId: sessionId,
      scopeType: scopeType,
      deckId: deckId,
      deckName: sessionDeckName,
      status: status,
      logicalDayKey: logicalDayKey,
      stepSequence: stepSequence,
      isRevealed: headCard != null && isRevealed,
      queue: queue,
      currentCard: headCard,
      currentCardDeckName: headCardDeckName,
      currentReviewState: headReviewState,
      remainingOperations: remainingOperations,
      completedSummary: completedSummary,
      startedAtMs: startedAtMs,
      updatedAtMs: updatedAtMs,
    );
  }

  Future<String?> _loadDeckName(
    String targetDeckId, {
    required String? knownId,
    required String? knownName,
  }) async {
    if (knownId == targetDeckId && knownName != null) {
      return knownName;
    }
    final deckRow = await (_db.select(
      _db.decks,
    )..where((d) => d.id.equals(targetDeckId))).getSingleOrNull();
    return deckRow?.name;
  }

  Future<ReviewSessionSummary> _computeSessionSummary({
    required String sessionId,
    required String? deckId,
    required DateTime refNow,
  }) async {
    final logRows = await (_db.select(
      _db.reviewLogs,
    )..where((l) => l.sessionId.equals(sessionId))).get();

    var graduatedCount = 0;
    var reviewPassedCount = 0;
    var forgotCount = 0;

    for (final log in logRows) {
      if (log.rating == Rating.forgot.dbValue) {
        forgotCount++;
      } else if (log.isPractice == 0 &&
          log.rating == Rating.remembered.dbValue) {
        if ((log.phase == ReviewPhase.newCard.dbValue ||
                log.phase == ReviewPhase.learning.dbValue) &&
            log.newLearningRemaining == 0) {
          graduatedCount++;
        } else if (log.phase == ReviewPhase.review.dbValue) {
          reviewPassedCount++;
        }
      }
    }

    final tomorrowStartMs = _scheduler.computeNextDueAtMs(refNow, 1);
    final dayAfterTomorrowStartMs = _scheduler.computeNextDueAtMs(refNow, 2);
    final tomorrowRow = await _db
        .customSelect(
          'SELECT COUNT(s.card_id) AS cnt '
          'FROM card_review_states s '
          'INNER JOIN cards c ON c.id = s.card_id '
          'WHERE s.learning_remaining = 0 '
          '  AND s.due_at_ms >= ? '
          '  AND s.due_at_ms < ? '
          '${deckId != null ? '  AND c.deck_id = ? ' : ''}',
          variables: <Variable<Object>>[
            Variable.withInt(tomorrowStartMs),
            Variable.withInt(dayAfterTomorrowStartMs),
            if (deckId != null) Variable.withString(deckId),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
            _db.cardReviewStates,
          },
        )
        .getSingle();

    return ReviewSessionSummary(
      totalEvaluations: logRows.length,
      graduatedCount: graduatedCount,
      reviewPassedCount: reviewPassedCount,
      forgotCount: forgotCount,
      tomorrowDueCount: tomorrowRow.read<int>('cnt'),
    );
  }

  Future<Map<String, CardRow>> _fetchCardRowsByIds(
    Iterable<String> cardIds,
  ) async {
    final ids = cardIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) {
      return const <String, CardRow>{};
    }
    final map = <String, CardRow>{};
    for (final chunk in _chunkList(ids, _kSqliteMaxVariableChunk)) {
      final rows = await (_db.select(
        _db.cards,
      )..where((c) => c.id.isIn(chunk))).get();
      for (final row in rows) {
        map[row.id] = row;
      }
    }
    return map;
  }

  Future<Map<String, CardReviewState>> _fetchStateMapByCardIds(
    Iterable<String> cardIds,
  ) async {
    final ids = cardIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) {
      return const <String, CardReviewState>{};
    }
    final map = <String, CardReviewState>{};
    for (final chunk in _chunkList(ids, _kSqliteMaxVariableChunk)) {
      final rows = await (_db.select(
        _db.cardReviewStates,
      )..where((s) => s.cardId.isIn(chunk))).get();
      for (final row in rows) {
        map[row.cardId] = _mapReviewStateRow(row);
      }
    }
    return map;
  }

  Flashcard _mapCardRow(CardRow row, {required CardReviewState? reviewState}) {
    return Flashcard(
      id: row.id,
      deckId: row.deckId,
      front: row.front,
      back: row.back,
      tags: decodeTagsJson(row.tagsJson),
      frontNorm: row.frontNorm,
      sortOrder: row.sortOrder,
      createdAtMs: row.createdAtMs,
      updatedAtMs: row.updatedAtMs,
      reviewState: reviewState,
    );
  }

  CardReviewState _mapReviewStateRow(CardReviewStateRow row) {
    return CardReviewState(
      cardId: row.cardId,
      streak: row.streak,
      intervalDays: row.intervalDays,
      dueAtMs: row.dueAtMs,
      learningRemaining: row.learningRemaining,
      learningDayKey: row.learningDayKey,
      lastReviewedAtMs: row.lastReviewedAtMs,
      totalReviews: row.totalReviews,
      lapseCount: row.lapseCount,
    );
  }

  List<List<T>> _chunkList<T>(List<T> items, int chunkSize) {
    final chunks = <List<T>>[];
    for (var i = 0; i < items.length; i += chunkSize) {
      final end = math.min(i + chunkSize, items.length);
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }
}
