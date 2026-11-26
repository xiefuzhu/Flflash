import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/database/app_database.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/decks/deck_repository.dart';
import 'package:mc00_flash/features/review/review_repository.dart'
    hide kPrefDailyNewCardsPerDeck;
import 'package:mc00_flash/features/review/review_scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/support.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('DriftReviewRepository', () {
    late AppDatabase db;
    late FakeClock clock;
    late SharedPreferences prefs;
    late ReviewScheduler scheduler;
    late DriftReviewRepository reviewRepo;
    late DriftDeckRepository deckRepo;

    setUp(() async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      prefs = await SharedPreferences.getInstance();
      db = createTestDatabase();
      clock = FakeClock(DateTime(2026, 11, 26, 10, 0));
      scheduler = DefaultReviewScheduler(clock: clock);
      reviewRepo = DriftReviewRepository(
        db: db,
        scheduler: scheduler,
        prefs: prefs,
        clock: clock,
        onDailyNewLimitChanged: () => deckRepo.notifyExternalChange(),
      );
      deckRepo = DriftDeckRepository(
        db: db,
        clock: clock,
        prefs: prefs,
        reviewRepositoryResolver: () => reviewRepo,
      );
    });

    tearDown(() async {
      reviewRepo.dispose();
      await db.close();
    });

    Future<Flashcard> addCard(
      String deckId, {
      required String front,
      required String back,
      List<String> tags = const <String>[],
    }) {
      return deckRepo.saveCard(
        SaveCardInput(
          deckId: deckId,
          front: front,
          back: back,
          tags: tags,
        ),
      );
    }

    Future<ReviewSessionSnapshot> revealAndRate(
      String sessionId,
      Rating rating,
    ) async {
      final revealed = await reviewRepo.markCurrentCardRevealed(sessionId);
      return reviewRepo.submitRating(
        sessionId: sessionId,
        actionToken: revealed.actionToken,
        rating: rating,
      );
    }

    test(
      'persists and clamps per-deck daily new card limit (0..100, default 20) in sync with DriftDeckRepository',
      () async {
        expect(
          await reviewRepo.getDailyNewCardsPerDeck(),
          kDefaultDailyNewCardsPerDeck,
        );

        await reviewRepo.setDailyNewCardsPerDeck(-5);
        expect(await reviewRepo.getDailyNewCardsPerDeck(), 0);
        expect(prefs.getInt(kPrefDailyNewCardsPerDeck), 0);

        await reviewRepo.setDailyNewCardsPerDeck(250);
        expect(await reviewRepo.getDailyNewCardsPerDeck(), 100);
        expect(prefs.getInt(kPrefDailyNewCardsPerDeck), 100);

        await reviewRepo.setDailyNewCardsPerDeck(2);
        final deck = await deckRepo.createDeck(name: '计算机网络');
        for (var i = 1; i <= 5; i++) {
          await addCard(deck.id, front: 'Q$i', back: 'A$i');
        }

        final summaryBefore = await deckRepo.getDeckSummary(deck.id);
        expect(summaryBefore!.remainingDailyNewQuota, 2);
        expect(summaryBefore.availableNewToday, 2);

        // Start session: draws at most 2 new cards due to daily limit = 2.
        var session = await reviewRepo.startOrResumeDeckSession(deck.id);
        expect(session.queue.length, 2);
        expect(session.remainingOperations, 8);

        // Graduate both drawn new cards (4 remembered reps each).
        while (!session.isCompleted) {
          session = await revealAndRate(session.sessionId, Rating.remembered);
        }
        expect(session.isCompleted, isTrue);
        expect(session.completedSummary!.graduatedCount, 2);
        expect(session.completedSummary!.tomorrowDueCount, 2);

        // Quota for today is now 0 in both DeckRepository and ReviewRepository.
        final summaryAfter = await deckRepo.getDeckSummary(deck.id);
        expect(summaryAfter!.remainingDailyNewQuota, 0);
        expect(summaryAfter.newCardCount, 3);
        expect(summaryAfter.hasStudyableCardsToday, isFalse);

        final emptyToday = await reviewRepo.startOrResumeDeckSession(deck.id);
        expect(emptyToday.isCompleted, isTrue);
        expect(emptyToday.queue, isEmpty);

        // Advance past next day 04:00 -> daily new quota replenishes to 2, and
        // the 2 graduated cards become due review cards!
        clock.setNow(DateTime(2026, 11, 27, 4, 1));
        final nextDaySummary = await deckRepo.getDeckSummary(deck.id);
        expect(nextDaySummary!.dueGraduatedCount, 2);
        expect(nextDaySummary.remainingDailyNewQuota, 2);

        final nextDaySession = await reviewRepo.startOrResumeDeckSession(
          deck.id,
        );
        // 2 due graduated review cards + 2 new cards = 4 cards in priority order.
        expect(nextDaySession.queue.length, 4);
        // First card in queue is a due review card (learningStep == null).
        expect(nextDaySession.currentCardLearningStep, isNull);
      },
    );

    test(
      'orders deck queue by learning -> due review (dueAtMs ASC) -> new (sortOrder ASC) and caps at 20',
      () async {
        await reviewRepo.setDailyNewCardsPerDeck(50);
        final deck = await deckRepo.createDeck(name: '操作系统');
        final cards = <Flashcard>[];
        for (var i = 0; i < 25; i++) {
          cards.add(await addCard(deck.id, front: 'Card $i', back: 'Back $i'));
        }

        final nowMs = clock.now().millisecondsSinceEpoch;
        final todayKey = scheduler.logicalDayKey(clock.now());
        final todayStartMs =
            scheduler.logicalDayStart(clock.now()).millisecondsSinceEpoch;

        // Card 5: learning card
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cards[5].id,
            streak: const Value<int>(0),
            intervalDays: const Value<int>(0),
            dueAtMs: todayStartMs,
            learningRemaining: const Value<int>(2),
            learningDayKey: Value<int?>(todayKey),
            lastReviewedAtMs: nowMs - 1000,
          ),
        );
        // Card 10: due review card (older dueAtMs)
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cards[10].id,
            streak: const Value<int>(2),
            intervalDays: const Value<int>(3),
            dueAtMs: nowMs - 50000,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: nowMs - 90000,
          ),
        );
        // Card 3: due review card (more recent dueAtMs)
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cards[3].id,
            streak: const Value<int>(1),
            intervalDays: const Value<int>(1),
            dueAtMs: nowMs - 10000,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: nowMs - 50000,
          ),
        );

        final session = await reviewRepo.startOrResumeDeckSession(deck.id);
        expect(session.queue.length, kMaxSessionBatchSize);
        expect(session.queue[0].cardId, cards[5].id); // learning first
        expect(session.queue[1].cardId, cards[10].id); // earlier due review
        expect(session.queue[2].cardId, cards[3].id); // later due review
        expect(session.queue[3].cardId, cards[0].id); // first new by sortOrder
        expect(session.queue[4].cardId, cards[1].id);
      },
    );

    test(
      'enforces single active session, throws conflict when forceAbandonOther is false, and abandons atomically when true',
      () async {
        final deckA = await deckRepo.createDeck(name: 'Deck A');
        final deckB = await deckRepo.createDeck(name: 'Deck B');
        final cardA1 = await addCard(deckA.id, front: 'A1', back: '0012');
        await addCard(deckB.id, front: 'B1', back: 'Back B1');

        final sessionA = await reviewRepo.startOrResumeDeckSession(deckA.id);
        // Do 1 remembered rep on A1 -> 3 learning reps remaining.
        final afterOneRep = await revealAndRate(
          sessionA.sessionId,
          Rating.remembered,
        );
        expect(afterOneRep.remainingOperations, 3);

        // Same deck on same logical day resumes directly without conflict.
        final resumedSameDeck = await reviewRepo.startOrResumeDeckSession(
          deckA.id,
        );
        expect(resumedSameDeck.sessionId, sessionA.sessionId);
        expect(resumedSameDeck.stepSequence, 1);
        expect(resumedSameDeck.remainingOperations, 3);

        // Starting deckB, allDue, or practice without forceAbandonOther throws.
        await expectLater(
          () => reviewRepo.startOrResumeDeckSession(deckB.id),
          throwsA(
            isA<ActiveSessionConflictException>().having(
              (e) => e.activeSession.sessionId,
              'activeSession.sessionId',
              sessionA.sessionId,
            ),
          ),
        );
        await expectLater(
          () => reviewRepo.startAllDueSession(),
          throwsA(isA<ActiveSessionConflictException>()),
        );
        await expectLater(
          () => reviewRepo.startPracticeSession(deckId: deckB.id),
          throwsA(isA<ActiveSessionConflictException>()),
        );

        // Force-abandoning deckA marks sessionA as abandoned in the same
        // transaction, creates deckB active session, and keeps cardA1 progress!
        final sessionB = await reviewRepo.startOrResumeDeckSession(
          deckB.id,
          forceAbandonOther: true,
        );
        expect(sessionB.sessionId, isNot(sessionA.sessionId));
        expect(sessionB.status, ReviewSessionStatus.active);

        final activeRows = await (db.select(db.reviewSessions)
              ..where((s) => s.status.equals('active')))
            .get();
        expect(activeRows.length, 1);
        expect(activeRows.single.id, sessionB.sessionId);

        final oldRow = await (db.select(db.reviewSessions)
              ..where((s) => s.id.equals(sessionA.sessionId)))
            .getSingle();
        expect(oldRow.status, 'abandoned');

        // Returning to deckA (with forceAbandonOther: true) picks up cardA1
        // with its 3 remaining reps preserved in card_review_states.
        final sessionA2 = await reviewRepo.startOrResumeDeckSession(
          deckA.id,
          forceAbandonOther: true,
        );
        expect(sessionA2.currentCard!.id, cardA1.id);
        expect(sessionA2.remainingOperations, 3);
        expect(sessionA2.currentCardLearningStep, 2);
      },
    );

    test(
      'handles 02:00 early morning dueAtMs, 03:59 vs 04:01 rollover, cross-day session rebuild, and lapseCount preservation',
      () async {
        // 2026-11-26 02:00 local -> logical day is 2026-11-25 (starts 2026-11-25 04:00).
        clock.setNow(DateTime(2026, 11, 26, 2, 0));
        final deck = await deckRepo.createDeck(name: '跨天边界测试');
        final card = await addCard(deck.id, front: '边界题', back: '边界答');

        var session = await reviewRepo.startOrResumeDeckSession(deck.id);
        expect(session.logicalDayKey, 20261125);

        // Do 3 remembered reps at 02:00 -> 1 rep remaining, dueAtMs == 2026-11-25 04:00.
        session = await revealAndRate(session.sessionId, Rating.remembered);
        session = await revealAndRate(session.sessionId, Rating.remembered);
        session = await revealAndRate(session.sessionId, Rating.remembered);
        expect(session.remainingOperations, 1);
        expect(
          session.currentReviewState!.dueAtMs,
          DateTime(2026, 11, 25, 4, 0).millisecondsSinceEpoch,
        );

        // Reveal card at 03:59 -> still same logical day (20261125), 1 rep left.
        clock.setNow(DateTime(2026, 11, 26, 3, 59));
        await reviewRepo.markCurrentCardRevealed(session.sessionId);
        final at0359 = await reviewRepo.resumeActiveSession();
        expect(at0359!.sessionId, session.sessionId);
        expect(at0359.isRevealed, isTrue);
        expect(at0359.remainingOperations, 1);

        // Cross 04:00 to 04:01 -> logicalDayKey becomes 20261126.
        // Old session is ended (`abandoned`) and rebuilt with unrevealed head,
        // `learningRemaining` reset to 4, `streak` unchanged.
        clock.setNow(DateTime(2026, 11, 26, 4, 1));
        final rebuilt = await reviewRepo.resumeActiveSession();
        expect(rebuilt, isNotNull);
        expect(rebuilt!.sessionId, isNot(session.sessionId));
        expect(rebuilt.logicalDayKey, 20261126);
        expect(rebuilt.isRevealed, isFalse);
        expect(rebuilt.remainingOperations, 4);
        expect(rebuilt.currentCardLearningStep, 1);
        expect(rebuilt.currentReviewState!.learningRemaining, 4);
        expect(rebuilt.currentReviewState!.streak, 0);

        final oldSessionRow = await (db.select(db.reviewSessions)
              ..where((s) => s.id.equals(session.sessionId)))
            .getSingle();
        expect(oldSessionRow.status, 'abandoned');

        // Answering `forgot` on the rolled-over learning card does NOT increment lapseCount!
        final afterForgot = await revealAndRate(
          rebuilt.sessionId,
          Rating.forgot,
        );
        expect(afterForgot.currentReviewState!.lapseCount, 0);
        expect(afterForgot.currentReviewState!.learningRemaining, 4);
        expect(afterForgot.currentCard!.id, card.id);
      },
    );

    test(
      'walks 1/3/7/14/30 interval ladder, counts lapseCount only on graduated review forgot, and re-inserts at min(3, remaining)',
      () async {
        final deck = await deckRepo.createDeck(name: '间隔阶梯');
        final c1 = await addCard(deck.id, front: 'C1', back: 'B1');
        final c2 = await addCard(deck.id, front: 'C2', back: 'B2');
        final c3 = await addCard(deck.id, front: 'C3', back: 'B3');
        final c4 = await addCard(deck.id, front: 'C4', back: 'B4');
        final c5 = await addCard(deck.id, front: 'C5', back: 'B5');

        var session = await reviewRepo.startOrResumeDeckSession(deck.id);
        expect(
          session.queue.map((e) => e.cardId).toList(),
          <String>[c1.id, c2.id, c3.id, c4.id, c5.id],
        );

        // Rate C1 remembered -> remainingQueue had [c2, c3, c4, c5] (len 4),
        // so C1 reinserts at index min(3, 4) = 3: [c2, c3, c4, c1, c5].
        session = await revealAndRate(session.sessionId, Rating.remembered);
        expect(
          session.queue.map((e) => e.cardId).toList(),
          <String>[c2.id, c3.id, c4.id, c1.id, c5.id],
        );

        // Now test single card graduation & 1/3/7/14/30/30 ladder on a dedicated deck.
        final ladderDeck = await deckRepo.createDeck(name: '单卡阶梯');
        final target = await addCard(ladderDeck.id, front: 'T', back: 'TB');

        var s = await reviewRepo.startOrResumeDeckSession(
          ladderDeck.id,
          forceAbandonOther: true,
        );
        // 3 remembered, then 1 forgot -> resets remaining to 4, streak=0, lapseCount=0.
        s = await revealAndRate(s.sessionId, Rating.remembered);
        s = await revealAndRate(s.sessionId, Rating.remembered);
        s = await revealAndRate(s.sessionId, Rating.remembered);
        expect(s.remainingOperations, 1);
        s = await revealAndRate(s.sessionId, Rating.forgot);
        expect(s.remainingOperations, 4);
        expect(s.currentReviewState!.streak, 0);
        expect(s.currentReviewState!.lapseCount, 0);

        // 4 consecutive remembered -> graduates (streak=1, interval=1 day).
        for (var i = 0; i < 4; i++) {
          s = await revealAndRate(s.sessionId, Rating.remembered);
        }
        expect(s.isCompleted, isTrue);

        var stRow = await (db.select(db.cardReviewStates)
              ..where((r) => r.cardId.equals(target.id)))
            .getSingle();
        expect(stRow.streak, 1);
        expect(stRow.intervalDays, 1);

        // Step through ladder: streak 2->3d, 3->7d, 4->14d, 5->30d, 6->30d.
        const expectedIntervals = <int>[3, 7, 14, 30, 30];
        var currentDay = DateTime(2026, 11, 26, 10, 0);
        var prevInterval = 1;
        for (var i = 0; i < expectedIntervals.length; i++) {
          currentDay = DateTime(
            currentDay.year,
            currentDay.month,
            currentDay.day + prevInterval,
            10,
            0,
          );
          clock.setNow(currentDay);
          final reviewSnap = await reviewRepo.startOrResumeDeckSession(
            ladderDeck.id,
          );
          expect(reviewSnap.queue.length, 1);
          expect(reviewSnap.currentCardLearningStep, isNull);

          final finished = await revealAndRate(
            reviewSnap.sessionId,
            Rating.remembered,
          );
          expect(finished.isCompleted, isTrue);

          stRow = await (db.select(db.cardReviewStates)
                ..where((r) => r.cardId.equals(target.id)))
              .getSingle();
          expect(stRow.streak, i + 2);
          expect(stRow.intervalDays, expectedIntervals[i]);
          prevInterval = expectedIntervals[i];
        }

        // Advance 30 days so the graduated card (streak=6) is due again, then FORGET it:
        // First forgot clears streak=0, increments lapseCount=1, enters 4-rep learning.
        currentDay = DateTime(
          currentDay.year,
          currentDay.month,
          currentDay.day + 30,
          10,
          0,
        );
        clock.setNow(currentDay);
        var lapseSession = await reviewRepo.startOrResumeDeckSession(
          ladderDeck.id,
        );
        lapseSession = await revealAndRate(
          lapseSession.sessionId,
          Rating.forgot,
        );
        expect(lapseSession.currentReviewState!.streak, 0);
        expect(lapseSession.currentReviewState!.lapseCount, 1);
        expect(lapseSession.currentReviewState!.learningRemaining, 4);

        // Second forgot on the SAME day (now in learning) does NOT increment lapseCount!
        lapseSession = await revealAndRate(
          lapseSession.sessionId,
          Rating.remembered,
        );
        lapseSession = await revealAndRate(
          lapseSession.sessionId,
          Rating.forgot,
        );
        expect(lapseSession.currentReviewState!.lapseCount, 1);
        expect(lapseSession.currentReviewState!.learningRemaining, 4);
      },
    );

    test(
      'silently ignores duplicate actionToken submissions without double deduction or duplicate logs',
      () async {
        final deck = await deckRepo.createDeck(name: '防重幂等');
        await addCard(deck.id, front: '幂等卡', back: '答案');

        final session = await reviewRepo.startOrResumeDeckSession(deck.id);
        final revealed = await reviewRepo.markCurrentCardRevealed(
          session.sessionId,
        );
        final firstToken = revealed.actionToken;

        final afterFirst = await reviewRepo.submitRating(
          sessionId: session.sessionId,
          actionToken: firstToken,
          rating: Rating.remembered,
        );
        expect(afterFirst.stepSequence, 1);
        expect(afterFirst.remainingOperations, 3);

        // Submit the exact same firstToken again -> silently returns current snapshot!
        final afterDuplicate = await reviewRepo.submitRating(
          sessionId: session.sessionId,
          actionToken: firstToken,
          rating: Rating.remembered,
        );
        expect(afterDuplicate.stepSequence, 1);
        expect(afterDuplicate.remainingOperations, 3);

        final logs = await (db.select(db.reviewLogs)
              ..where((l) => l.sessionId.equals(session.sessionId)))
            .get();
        expect(logs.length, 1);
      },
    );

    test(
      'skips ineligible head-of-queue cards and preserves queue position & revealed state on in-place card edits',
      () async {
        final deckA = await deckRepo.createDeck(name: '组A');
        final deckB = await deckRepo.createDeck(name: '组B');
        final c1 = await addCard(deckA.id, front: '题1', back: '0012');
        final c2 = await addCard(deckA.id, front: '题2', back: '答2');
        final c3 = await addCard(deckA.id, front: '题3', back: '答3');

        var session = await reviewRepo.startOrResumeDeckSession(deckA.id);
        session = await reviewRepo.markCurrentCardRevealed(session.sessionId);
        expect(session.currentCard!.id, c1.id);
        expect(session.isRevealed, isTrue);

        // 1. Edit C1 front/back/tags via DeckRepository (triggers syncSessionAfterCardEditOrDelete):
        // Must keep C1 at head of queue, preserve learning reps, and keep isRevealed = true!
        await deckRepo.saveCard(
          SaveCardInput(
            id: c1.id,
            deckId: deckA.id,
            front: '修改后多行正面\n第二行',
            back: '0012\n补充说明',
            tags: const <String>['重点', '前导零'],
          ),
        );

        final afterEdit = await reviewRepo.getActiveSession();
        expect(afterEdit, isNotNull);
        expect(afterEdit!.currentCard!.id, c1.id);
        expect(afterEdit.currentCard!.front, '修改后多行正面\n第二行');
        expect(afterEdit.currentCard!.back, '0012\n补充说明');
        expect(afterEdit.currentCard!.tags, <String>['重点', '前导零']);
        expect(afterEdit.isRevealed, isTrue);
        expect(
          afterEdit.queue.map((e) => e.cardId).toList(),
          <String>[c1.id, c2.id, c3.id],
        );

        // 2. Move head card C1 to deckB -> C1 is pruned from deckA session,
        // C2 becomes head, and isRevealed resets to false!
        await deckRepo.moveCardsToDeck(<String>{c1.id}, deckB.id);
        final afterMove = await reviewRepo.getActiveSession();
        expect(afterMove!.currentCard!.id, c2.id);
        expect(afterMove.isRevealed, isFalse);

        // 3. Externally graduate C2 to future dueAtMs -> head eligibility check
        // on resumeActiveSession skips C2 and advances to C3!
        final futureDue = scheduler.computeNextDueAtMs(clock.now(), 7);
        await db.into(db.cardReviewStates).insertOnConflictUpdate(
          CardReviewStatesCompanion.insert(
            cardId: c2.id,
            streak: const Value<int>(3),
            intervalDays: const Value<int>(7),
            dueAtMs: futureDue,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: clock.now().millisecondsSinceEpoch,
          ),
        );

        final afterEligibilityCheck = await reviewRepo.resumeActiveSession();
        expect(afterEligibilityCheck!.currentCard!.id, c3.id);
        expect(afterEligibilityCheck.queue.map((e) => e.cardId).toList(), <String>[
          c3.id,
        ]);

        // 4. Delete last remaining card C3 -> session automatically completes!
        await deckRepo.deleteCards(<String>{c3.id});
        expect(await reviewRepo.getActiveSession(), isNull);
      },
    );

    test(
      'runs practice session by deckId or cardIds with single lapsed retry and zero pollution to card_review_states or daily quota',
      () async {
        final deck = await deckRepo.createDeck(name: '加练测试');
        final c1 = await addCard(deck.id, front: 'P1', back: 'PB1');
        final c2 = await addCard(deck.id, front: 'P2', back: 'PB2');
        await addCard(deck.id, front: 'P3', back: 'PB3');

        // Start practice with explicit cardIds (e.g. AI quiz wrong cards).
        var practice = await reviewRepo.startPracticeSession(
          cardIds: <String>[c2.id, c1.id],
        );
        expect(practice.scopeType, ReviewScopeType.practice);
        expect(
          practice.queue.map((e) => e.cardId).toList(),
          <String>[c2.id, c1.id],
        );
        expect(practice.currentCardLearningStep, isNull);

        // Forgot on C2 -> reappended once with practiceLapsed = true at tail.
        practice = await revealAndRate(practice.sessionId, Rating.forgot);
        expect(practice.queue.length, 2);
        expect(practice.queue[0].cardId, c1.id);
        expect(practice.queue[1].cardId, c2.id);
        expect(practice.queue[1].practiceLapsed, isTrue);

        // Remembered on C1 -> removed.
        practice = await revealAndRate(practice.sessionId, Rating.remembered);
        expect(practice.queue.length, 1);
        expect(practice.currentCard!.id, c2.id);

        // Forgot a second time on already-lapsed C2 -> does NOT reappend again, completes!
        practice = await revealAndRate(practice.sessionId, Rating.forgot);
        expect(practice.isCompleted, isTrue);

        // Verify ZERO rows written to card_review_states, and daily new quota untouched!
        final allStates = await db.select(db.cardReviewStates).get();
        expect(allStates, isEmpty);

        final summary = await deckRepo.getDeckSummary(deck.id);
        expect(
          summary!.remainingDailyNewQuota,
          kDefaultDailyNewCardsPerDeck,
        );

        final practiceLogs = await (db.select(db.reviewLogs)
              ..where((l) => l.sessionId.equals(practice.sessionId)))
            .get();
        expect(practiceLogs.length, 3);
        expect(practiceLogs.every((l) => l.isPractice == 1), isTrue);
      },
    );

    test(
      'computes TodayProgress metrics and emits updates via watchTodayProgress',
      () async {
        final deck = await deckRepo.createDeck(name: '今日概览');
        final cLearn = await addCard(deck.id, front: 'L', back: 'LB');
        final cDue = await addCard(deck.id, front: 'D', back: 'DB');
        final cTomorrow = await addCard(deck.id, front: 'T', back: 'TB');

        final nowMs = clock.now().millisecondsSinceEpoch;
        final todayKey = scheduler.logicalDayKey(clock.now());
        final todayStartMs =
            scheduler.logicalDayStart(clock.now()).millisecondsSinceEpoch;
        final tomorrowDueMs = scheduler.computeNextDueAtMs(clock.now(), 1);

        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cLearn.id,
            dueAtMs: todayStartMs,
            learningRemaining: const Value<int>(3),
            learningDayKey: Value<int?>(todayKey),
            lastReviewedAtMs: nowMs,
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cDue.id,
            streak: const Value<int>(2),
            intervalDays: const Value<int>(3),
            dueAtMs: nowMs - 1000,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: nowMs - 86400000,
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cTomorrow.id,
            streak: const Value<int>(1),
            intervalDays: const Value<int>(1),
            dueAtMs: tomorrowDueMs,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: nowMs,
          ),
        );

        final firstProgress = await reviewRepo.watchTodayProgress().first;
        expect(firstProgress.learningCardCount, 1);
        expect(firstProgress.learningRemainingReps, 3);
        expect(firstProgress.dueReviewCardCount, 1);
        expect(firstProgress.totalDueTodayCount, 2);
        expect(firstProgress.tomorrowDueCardCount, 1);
        expect(firstProgress.activeSession, isNull);

        // Start allDue session -> includes only cLearn + cDue (not cTomorrow, no new cards).
        final allDue = await reviewRepo.startAllDueSession();
        expect(allDue.queue.length, 2);
        expect(allDue.remainingOperations, 4); // 3 learning + 1 due review

        final withActive = await reviewRepo.getTodayProgress();
        expect(withActive.activeSession, isNotNull);
        expect(withActive.activeSession!.sessionId, allDue.sessionId);
      },
    );
  });
}
