// 契约版本 v1

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/database/app_database.dart';
import 'package:mc00_flash/core/models/models.dart';

import 'support.dart';

void main() {
  group('WP1 G1 Drift schema & indexes', () {
    late AppDatabase db;

    setUp(() {
      db = createTestDatabase();
    });

    tearDown(() async {
      await db.close();
    });

    test('creates all 5 tables and all 9 named indexes', () async {
      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%';",
          )
          .get();
      final indexNames = rows.map((r) => r.read<String>('name')).toSet();

      expect(
        indexNames,
        containsAll(<String>[
          'idx_decks_sort_order',
          'idx_decks_name',
          'idx_cards_deck_order',
          'idx_cards_deck_front_norm',
          'idx_review_states_due_at',
          'idx_review_states_learning',
          'idx_review_sessions_status',
          'uq_review_sessions_single_active',
          'idx_review_logs_reviewed_at',
        ]),
      );
    });

    test(
      'enforces partial unique active session, unique actionToken, and cascade delete',
      () async {
        await db.into(db.decks).insert(
          DecksCompanion.insert(
            id: 'deck-1',
            name: 'Core Vocab',
            createdAtMs: 1000,
            updatedAtMs: 1000,
          ),
        );
        await db.into(db.cards).insert(
          CardsCompanion.insert(
            id: 'card-1',
            deckId: 'deck-1',
            front: 'Line 1\nLine 2',
            back: '0012',
            frontNorm: 'Line 1\nLine 2',
            sortOrder: 0,
            createdAtMs: 1000,
            updatedAtMs: 1000,
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: 'card-1',
            dueAtMs: 1000,
            lastReviewedAtMs: 1000,
          ),
        );

        // Multiple abandoned/completed sessions are allowed.
        await db.into(db.reviewSessions).insert(
          ReviewSessionsCompanion.insert(
            id: 's-abandoned-1',
            scopeType: 'deck',
            deckId: const Value<String>('deck-1'),
            queueJson: '[]',
            status: 'abandoned',
            logicalDayKey: 20261126,
            startedAtMs: 1000,
            updatedAtMs: 1000,
          ),
        );
        await db.into(db.reviewSessions).insert(
          ReviewSessionsCompanion.insert(
            id: 's-abandoned-2',
            scopeType: 'deck',
            deckId: const Value<String>('deck-1'),
            queueJson: '[]',
            status: 'abandoned',
            logicalDayKey: 20261126,
            startedAtMs: 1001,
            updatedAtMs: 1001,
          ),
        );

        // First active session succeeds; second active session violates partial unique index.
        await db.into(db.reviewSessions).insert(
          ReviewSessionsCompanion.insert(
            id: 's-active-1',
            scopeType: 'deck',
            deckId: const Value<String>('deck-1'),
            queueJson: '[{"cardId":"card-1","practiceLapsed":false}]',
            status: 'active',
            logicalDayKey: 20261126,
            startedAtMs: 1002,
            updatedAtMs: 1002,
          ),
        );
        await expectLater(
          db.into(db.reviewSessions).insert(
            ReviewSessionsCompanion.insert(
              id: 's-active-2',
              scopeType: 'all_due',
              queueJson: '[]',
              status: 'active',
              logicalDayKey: 20261126,
              startedAtMs: 1003,
              updatedAtMs: 1003,
            ),
          ),
          throwsA(anything),
        );

        // Unique actionToken constraint on review_logs.
        await db.into(db.reviewLogs).insert(
          ReviewLogsCompanion.insert(
            id: 'log-1',
            sessionId: 's-active-1',
            cardId: 'card-1',
            actionToken: 's-active-1:0',
            rating: 'remembered',
            phase: 'new',
            prevStreak: 0,
            newStreak: 0,
            prevLearningRemaining: 4,
            newLearningRemaining: 3,
            reviewedAtMs: 1005,
          ),
        );
        await expectLater(
          db.into(db.reviewLogs).insert(
            ReviewLogsCompanion.insert(
              id: 'log-2',
              sessionId: 's-active-1',
              cardId: 'card-1',
              actionToken: 's-active-1:0',
              rating: 'remembered',
              phase: 'new',
              prevStreak: 0,
              newStreak: 0,
              prevLearningRemaining: 4,
              newLearningRemaining: 3,
              reviewedAtMs: 1006,
            ),
          ),
          throwsA(anything),
        );

        // Cascade delete from deck cleans up cards, states, sessions, and logs.
        await (db.delete(db.decks)..where((t) => t.id.equals('deck-1'))).go();
        expect(await db.select(db.cards).get(), isEmpty);
        expect(await db.select(db.cardReviewStates).get(), isEmpty);
        expect(await db.select(db.reviewSessions).get(), isEmpty);
        expect(await db.select(db.reviewLogs).get(), isEmpty);
      },
    );
  });

  group('WP1 G1 TestAppHarness & FakeClock contracts smoke', () {
    test('overrides all providers and supports full in-memory workflow', () async {
      final harness = await TestAppHarness.create(
        initialNow: DateTime(2026, 11, 26, 2, 30),
      );
      addTearDown(harness.dispose);

      final container = ProviderContainer(overrides: harness.overrides);
      addTearDown(container.dispose);

      final clock = container.read(clockProvider);
      final scheduler = container.read(reviewSchedulerProvider);
      expect(scheduler.logicalDayKey(clock.now()), 20261125);

      final deckRepo = container.read(deckRepositoryProvider);
      final deck = await deckRepo.createDeck(name: 'Test Deck');
      final saved = await deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: 'Multi\nLine',
          back: '0012',
          tags: const <String>[' tagA ', 'tagA', 'tagB'],
        ),
      );
      expect(saved.back, '0012');
      expect(saved.tags, <String>['tagA', 'tagB']);

      final reviewRepo = container.read(reviewRepositoryProvider);
      final session = await reviewRepo.startOrResumeDeckSession(deck.id);
      expect(session.currentCard?.id, saved.id);
      expect(session.currentCardLearningStep, 1);

      final token = session.actionToken;
      final afterFirst = await reviewRepo.submitRating(
        sessionId: session.sessionId,
        actionToken: token,
        rating: Rating.remembered,
      );
      // Duplicate actionToken must be a silent no-op.
      final afterDuplicate = await reviewRepo.submitRating(
        sessionId: session.sessionId,
        actionToken: token,
        rating: Rating.remembered,
      );
      expect(afterDuplicate.stepSequence, afterFirst.stepSequence);
      expect(afterDuplicate.currentCardLearningStep, 2);

      // Deleting card syncs active session.
      await deckRepo.deleteCards(<String>{saved.id});
      expect(harness.reviewRepo.syncCalls, isNotEmpty);
      expect(await reviewRepo.getActiveSession(), isNull);

      // AI cleartext HTTP detection.
      expect(
        const AiSettings(baseUrl: 'http://localhost:11434/v1').isInsecureRemoteHttp,
        isFalse,
      );
      expect(
        const AiSettings(baseUrl: 'http://127.0.0.1:11434/v1').isInsecureRemoteHttp,
        isFalse,
      );
      expect(
        const AiSettings(baseUrl: 'http://192.168.1.8:11434/v1').isInsecureRemoteHttp,
        isTrue,
      );
      expect(
        const AiSettings(baseUrl: 'https://api.openai.com/v1').isInsecureRemoteHttp,
        isFalse,
      );
    });
  });
}
