import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock/clock.dart';
import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';

/// Entry mode used to launch or resume a review flow in `ReviewPage`.
enum ReviewLaunchMode {
  deck,
  allDue,
  resume,
  practice,
}

/// Immutable descriptor specifying which review session to open.
@immutable
class ReviewLaunchRequest {
  const ReviewLaunchRequest._({
    required this.mode,
    this.deckId,
    this.cardIds,
    this.forceAbandonOther = false,
  });

  const ReviewLaunchRequest.deck({
    required String deckId,
    bool forceAbandonOther = false,
  }) : this._(
         mode: ReviewLaunchMode.deck,
         deckId: deckId,
         forceAbandonOther: forceAbandonOther,
       );

  const ReviewLaunchRequest.allDue({
    bool forceAbandonOther = false,
  }) : this._(
         mode: ReviewLaunchMode.allDue,
         forceAbandonOther: forceAbandonOther,
       );

  const ReviewLaunchRequest.resume()
    : this._(mode: ReviewLaunchMode.resume);

  ReviewLaunchRequest.practice({
    String? deckId,
    Iterable<String>? cardIds,
    bool forceAbandonOther = false,
  }) : this._(
         mode: ReviewLaunchMode.practice,
         deckId: deckId,
         cardIds: cardIds == null
             ? null
             : List<String>.unmodifiable(cardIds),
         forceAbandonOther: forceAbandonOther,
       );

  final ReviewLaunchMode mode;
  final String? deckId;
  final List<String>? cardIds;
  final bool forceAbandonOther;

  ReviewLaunchRequest copyWith({
    ReviewLaunchMode? mode,
    String? deckId,
    List<String>? cardIds,
    bool? forceAbandonOther,
  }) {
    return ReviewLaunchRequest._(
      mode: mode ?? this.mode,
      deckId: deckId ?? this.deckId,
      cardIds: cardIds ?? this.cardIds,
      forceAbandonOther: forceAbandonOther ?? this.forceAbandonOther,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReviewLaunchRequest &&
            other.mode == mode &&
            other.deckId == deckId &&
            listEquals(other.cardIds, cardIds) &&
            other.forceAbandonOther == forceAbandonOther;
  }

  @override
  int get hashCode => Object.hash(
    mode,
    deckId,
    cardIds == null ? null : Object.hashAll(cardIds!),
    forceAbandonOther,
  );
}

/// Immutable UI & interaction state managed by [ReviewController].
@immutable
class ReviewViewState {
  const ReviewViewState({
    required this.request,
    this.isLoading = true,
    this.isSubmitting = false,
    this.isRevealGuardActive = false,
    this.revealedAt,
    this.snapshot,
    this.currentActionToken,
    this.conflictSession,
    this.deckSummary,
    this.nextGlobalDueAtMs,
    this.hadStudyCardsOnStart = false,
    this.errorMessage,
  });

  final ReviewLaunchRequest request;
  final bool isLoading;
  final bool isSubmitting;
  final bool isRevealGuardActive;
  final DateTime? revealedAt;
  final ReviewSessionSnapshot? snapshot;

  /// Stable token for the current step (`$sessionId:$stepSequence`); only
  /// refreshed when a step successfully advances.
  final String? currentActionToken;

  /// Populated when starting a session encountered an unfinished active
  /// session and `forceAbandonOther` was `false`.
  final ReviewSessionSnapshot? conflictSession;

  /// Optional summary for the target deck (used for empty-deck onboarding,
  /// next due timestamp, and daily new-card quota exhaustion notices).
  final DeckSummary? deckSummary;

  /// Earliest future `dueAtMs` across all decks when `allDue` has no due cards.
  final int? nextGlobalDueAtMs;

  /// Whether the session started with at least one drawable card (distinguishes
  /// completing a real study batch from opening a deck that already had 0 due
  /// cards).
  final bool hadStudyCardsOnStart;

  final String? errorMessage;

  bool get hasActiveCard =>
      snapshot != null && !snapshot!.isCompleted && snapshot!.currentCard != null;

  bool get isRevealed => snapshot?.isRevealed ?? false;

  /// True when only one card remains in the formal queue and that card is in
  /// the 4-rep learning phase (so it will repeat continuously until graduated).
  bool get hasSingleLearningCardRemaining {
    final snap = snapshot;
    if (snap == null ||
        snap.isCompleted ||
        snap.scopeType == ReviewScopeType.practice ||
        snap.queue.length != 1) {
      return false;
    }
    final reviewState = snap.currentReviewState;
    return reviewState == null || reviewState.learningRemaining > 0;
  }

  ReviewViewState copyWith({
    ReviewLaunchRequest? request,
    bool? isLoading,
    bool? isSubmitting,
    bool? isRevealGuardActive,
    DateTime? revealedAt,
    bool clearRevealedAt = false,
    ReviewSessionSnapshot? snapshot,
    bool clearSnapshot = false,
    String? currentActionToken,
    bool clearActionToken = false,
    ReviewSessionSnapshot? conflictSession,
    bool clearConflictSession = false,
    DeckSummary? deckSummary,
    bool clearDeckSummary = false,
    int? nextGlobalDueAtMs,
    bool clearNextGlobalDueAtMs = false,
    bool? hadStudyCardsOnStart,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ReviewViewState(
      request: request ?? this.request,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isRevealGuardActive: isRevealGuardActive ?? this.isRevealGuardActive,
      revealedAt: clearRevealedAt ? null : (revealedAt ?? this.revealedAt),
      snapshot: clearSnapshot ? null : (snapshot ?? this.snapshot),
      currentActionToken: clearActionToken
          ? null
          : (currentActionToken ?? this.currentActionToken),
      conflictSession: clearConflictSession
          ? null
          : (conflictSession ?? this.conflictSession),
      deckSummary: clearDeckSummary ? null : (deckSummary ?? this.deckSummary),
      nextGlobalDueAtMs: clearNextGlobalDueAtMs
          ? null
          : (nextGlobalDueAtMs ?? this.nextGlobalDueAtMs),
      hadStudyCardsOnStart: hadStudyCardsOnStart ?? this.hadStudyCardsOnStart,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Reactive provider family keyed by [ReviewLaunchRequest] so each pushed
/// `ReviewPage` owns an isolated lifecycle, 180 ms reveal protection timer, and
/// submission lock.
final reviewControllerProvider = NotifierProvider.autoDispose
    .family<ReviewController, ReviewViewState, ReviewLaunchRequest>(
      ReviewController.new,
    );

/// Session controller managing card reveal, 180 ms post-reveal input guard,
/// `isSubmitting` lock, stable `actionToken`, conflict resolution, and in-place
/// card edit refresh.
class ReviewController extends Notifier<ReviewViewState> {
  ReviewController(this._initialRequest);

  final ReviewLaunchRequest _initialRequest;
  Timer? _revealGuardTimer;
  bool _disposed = false;

  ReviewRepository get _reviewRepo => ref.read(reviewRepositoryProvider);
  Clock get _clock => ref.read(clockProvider);

  DeckRepository? _tryReadDeckRepo() {
    try {
      return ref.read(deckRepositoryProvider);
    } on UnimplementedError {
      return null;
    }
  }

  @override
  ReviewViewState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _cancelRevealGuardTimer();
    });

    final initial = ReviewViewState(request: _initialRequest, isLoading: true);
    Future<void>.microtask(() => _loadSession(_initialRequest));
    return initial;
  }

  void _cancelRevealGuardTimer() {
    _revealGuardTimer?.cancel();
    _revealGuardTimer = null;
  }

  void _startRevealGuardWindow(DateTime revealedAt) {
    _cancelRevealGuardTimer();
    _revealGuardTimer = Timer(
      const Duration(milliseconds: kRevealProtectionMs),
      () {
        _revealGuardTimer = null;
        if (!_disposed && state.isRevealGuardActive) {
          state = state.copyWith(isRevealGuardActive: false);
        }
      },
    );
  }

  /// Checks whether the 180 ms post-reveal input protection window is still
  /// active, honoring both `FakeAsync` widget timers and `FakeClock` advances.
  bool get isInRevealProtectionWindow {
    if (!state.isRevealGuardActive) {
      return false;
    }
    final revealedAt = state.revealedAt;
    if (revealedAt != null &&
        _clock.now().difference(revealedAt) >=
            const Duration(milliseconds: kRevealProtectionMs)) {
      _cancelRevealGuardTimer();
      return false;
    }
    return true;
  }

  /// Reloads the session for [overrideRequest] (or current `state.request`).
  Future<void> reload({ReviewLaunchRequest? overrideRequest}) {
    return _loadSession(overrideRequest ?? state.request);
  }

  /// Confirms abandoning the conflicting unfinished session and starts the
  /// requested session.
  Future<void> confirmAbandonConflictAndStart() {
    final forced = state.request.copyWith(forceAbandonOther: true);
    return _loadSession(forced);
  }

  /// Resumes the conflicting unfinished session instead of replacing it.
  Future<void> resumeConflictingSession() {
    return _loadSession(const ReviewLaunchRequest.resume());
  }

  /// Switches the current page into free practice mode (`practice`).
  Future<void> startPracticeForCurrentDeck({
    String? deckId,
    List<String>? cardIds,
  }) {
    final resolvedDeckId =
        deckId ?? state.request.deckId ?? state.snapshot?.deckId;
    return _loadSession(
      ReviewLaunchRequest.practice(
        deckId: resolvedDeckId,
        cardIds: cardIds,
        forceAbandonOther: true,
      ),
    );
  }

  Future<void> _loadSession(ReviewLaunchRequest request) async {
    _cancelRevealGuardTimer();
    if (_disposed) {
      return;
    }

    state = state.copyWith(
      request: request,
      isLoading: true,
      isSubmitting: false,
      isRevealGuardActive: false,
      clearRevealedAt: true,
      clearConflictSession: true,
      clearError: true,
    );

    try {
      final deckSummary = await _loadDeckSummaryIfApplicable(request.deckId);
      final nextGlobalDue = request.mode == ReviewLaunchMode.allDue
          ? await _loadGlobalEarliestFutureDue()
          : null;

      // If opening a deck that has 0 cards total, skip creating an empty
      // session and show the empty-deck onboarding state directly.
      if (request.mode == ReviewLaunchMode.deck &&
          deckSummary != null &&
          deckSummary.totalCards == 0) {
        if (_disposed) {
          return;
        }
        state = state.copyWith(
          isLoading: false,
          clearSnapshot: true,
          clearActionToken: true,
          deckSummary: deckSummary,
          hadStudyCardsOnStart: false,
        );
        return;
      }

      ReviewSessionSnapshot? snap;
      switch (request.mode) {
        case ReviewLaunchMode.deck:
          snap = await _reviewRepo.startOrResumeDeckSession(
            request.deckId!,
            forceAbandonOther: request.forceAbandonOther,
          );
        case ReviewLaunchMode.allDue:
          snap = await _reviewRepo.startAllDueSession(
            forceAbandonOther: request.forceAbandonOther,
          );
        case ReviewLaunchMode.resume:
          snap = await _reviewRepo.resumeActiveSession();
        case ReviewLaunchMode.practice:
          snap = await _reviewRepo.startPracticeSession(
            deckId: request.deckId,
            cardIds: request.cardIds,
            forceAbandonOther: request.forceAbandonOther,
          );
      }

      if (_disposed) {
        return;
      }

      final refreshedDeckSummary = await _loadDeckSummaryIfApplicable(
        snap?.deckId ?? request.deckId,
      );

      final hadCards =
          snap != null &&
          (!snap.isCompleted ||
              (snap.completedSummary?.totalEvaluations ?? 0) > 0);

      state = state.copyWith(
        isLoading: false,
        snapshot: snap,
        clearSnapshot: snap == null,
        currentActionToken: snap?.actionToken,
        clearActionToken: snap == null,
        deckSummary: refreshedDeckSummary ?? deckSummary,
        clearDeckSummary: (refreshedDeckSummary ?? deckSummary) == null,
        nextGlobalDueAtMs: nextGlobalDue,
        clearNextGlobalDueAtMs: nextGlobalDue == null,
        hadStudyCardsOnStart: hadCards,
      );
    } on ActiveSessionConflictException catch (conflict) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        isLoading: false,
        conflictSession: conflict.activeSession,
        clearSnapshot: true,
        clearActionToken: true,
      );
    } on Object catch (err) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: '加载复习会话失败：$err',
      );
    }
  }

  /// Reveals the back and tags of the current head-of-queue card and starts
  /// the 180 ms post-reveal input protection window.
  ///
  /// Never evaluates or advances the queue.
  Future<void> reveal() async {
    final snap = state.snapshot;
    if (snap == null ||
        snap.isCompleted ||
        snap.isRevealed ||
        state.isLoading ||
        state.isSubmitting) {
      return;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final updated = await _reviewRepo.markCurrentCardRevealed(snap.sessionId);
      if (_disposed) {
        return;
      }
      final now = _clock.now();
      final becameRevealed = updated.isRevealed && !updated.isCompleted;
      if (becameRevealed) {
        _startRevealGuardWindow(now);
      }
      state = state.copyWith(
        isSubmitting: false,
        isRevealGuardActive: becameRevealed,
        revealedAt: becameRevealed ? now : null,
        clearRevealedAt: !becameRevealed,
        snapshot: updated,
        currentActionToken: updated.actionToken,
      );
    } on Object catch (err) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: '揭晓答案失败：$err',
      );
    }
  }

  /// Evaluates the revealed current card using the step's stable `actionToken`.
  ///
  /// Ignored when:
  /// - Card is not yet revealed
  /// - Still within the 180 ms post-reveal protection window
  /// - Another reveal/rating submission is currently in flight (`isSubmitting`)
  Future<void> submitRating(Rating rating) async {
    final snap = state.snapshot;
    if (snap == null ||
        snap.isCompleted ||
        !snap.isRevealed ||
        state.isLoading ||
        state.isSubmitting) {
      return;
    }

    if (isInRevealProtectionWindow) {
      return;
    }

    _cancelRevealGuardTimer();
    final token = state.currentActionToken ?? snap.actionToken;

    state = state.copyWith(
      isSubmitting: true,
      isRevealGuardActive: false,
      clearRevealedAt: true,
      clearError: true,
    );

    try {
      final updated = await _reviewRepo.submitRating(
        sessionId: snap.sessionId,
        actionToken: token,
        rating: rating,
      );
      if (_disposed) {
        return;
      }

      DeckSummary? updatedDeckSummary = state.deckSummary;
      if (updated.isCompleted && updated.deckId != null) {
        updatedDeckSummary =
            await _loadDeckSummaryIfApplicable(updated.deckId) ??
            updatedDeckSummary;
      }

      // Only refresh `currentActionToken` once the repository confirms the step
      // transition (`updated.actionToken`).
      state = state.copyWith(
        isSubmitting: false,
        snapshot: updated,
        currentActionToken: updated.actionToken,
        deckSummary: updatedDeckSummary,
      );
    } on Object catch (err) {
      if (_disposed) {
        return;
      }
      // Preserve `currentActionToken` on failure so a retry stays idempotent.
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: '提交评价失败：$err',
      );
    }
  }

  /// Synchronizes the active session after the user edits (or deletes/moves)
  /// the current card via `openCardEditor`, preserving queue order, learning
  /// reps, and revealed state when the card stays at the head of the queue.
  Future<void> syncAfterCardEditorSaved(String cardId) async {
    if (_disposed) {
      return;
    }
    try {
      await _reviewRepo.syncSessionAfterCardEditOrDelete(
        affectedCardIds: <String>{cardId},
      );
      final active = await _reviewRepo.getActiveSession();
      if (_disposed) {
        return;
      }
      if (active == null) {
        final refreshedDeck = await _loadDeckSummaryIfApplicable(
          state.snapshot?.deckId ?? state.request.deckId,
        );
        final prevSnap = state.snapshot;
        final completedFallback = prevSnap == null
            ? null
            : ReviewSessionSnapshot(
                sessionId: prevSnap.sessionId,
                scopeType: prevSnap.scopeType,
                deckId: prevSnap.deckId,
                deckName: prevSnap.deckName,
                status: ReviewSessionStatus.completed,
                logicalDayKey: prevSnap.logicalDayKey,
                stepSequence: prevSnap.stepSequence,
                isRevealed: false,
                queue: const <ReviewQueueItem>[],
                remainingOperations: 0,
                completedSummary:
                    prevSnap.completedSummary ?? const ReviewSessionSummary(),
                startedAtMs: prevSnap.startedAtMs,
                updatedAtMs: _clock.now().millisecondsSinceEpoch,
              );
        state = state.copyWith(
          snapshot: completedFallback,
          clearActionToken: true,
          deckSummary: refreshedDeck ?? state.deckSummary,
          isRevealGuardActive: false,
          clearRevealedAt: true,
        );
        return;
      }

      state = state.copyWith(
        snapshot: active,
        currentActionToken: active.actionToken,
        isRevealGuardActive: active.isRevealed ? state.isRevealGuardActive : false,
      );
    } on Object catch (err) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(errorMessage: '同步卡片修改失败：$err');
    }
  }

  Future<DeckSummary?> _loadDeckSummaryIfApplicable(String? deckId) async {
    if (deckId == null || deckId.trim().isEmpty) {
      return null;
    }
    final deckRepo = _tryReadDeckRepo();
    if (deckRepo == null) {
      return null;
    }
    return deckRepo.getDeckSummary(deckId.trim(), now: _clock.now());
  }

  Future<int?> _loadGlobalEarliestFutureDue() async {
    final deckRepo = _tryReadDeckRepo();
    if (deckRepo == null) {
      return null;
    }
    final summaries = await deckRepo.listDeckSummaries(now: _clock.now());
    int? earliest;
    for (final s in summaries) {
      final candidate = s.nextDueAtMs;
      if (candidate != null && (earliest == null || candidate < earliest)) {
        earliest = candidate;
      }
    }
    return earliest;
  }
}
