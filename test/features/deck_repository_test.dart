import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/database/app_database.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/decks/deck_repository.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/support.dart';

class _RecordingReviewRepository implements ReviewRepository {
  final List<Set<String>> syncedCardIdBatches = <Set<String>>[];

  @override
  Future<void> syncSessionAfterCardEditOrDelete({
    Set<String> affectedCardIds = const <String>{},
  }) async {
    syncedCardIdBatches.add(Set<String>.from(affectedCardIds));
  }

  @override
  Future<int> getDailyNewCardsPerDeck() {
    throw UnimplementedError();
  }

  @override
  Future<void> abandonActiveSession() => throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot?> getActiveSession({DateTime? now}) =>
      throw UnimplementedError();

  @override
  Future<TodayProgress> getTodayProgress({DateTime? now}) =>
      throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot> markCurrentCardRevealed(String sessionId) =>
      throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot?> resumeActiveSession({DateTime? now}) =>
      throw UnimplementedError();

  @override
  Future<void> setDailyNewCardsPerDeck(int limit) => throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot> startAllDueSession({
    bool forceAbandonOther = false,
  }) => throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot> startOrResumeDeckSession(
    String deckId, {
    bool forceAbandonOther = false,
  }) => throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot> startPracticeSession({
    String? deckId,
    List<String>? cardIds,
    bool forceAbandonOther = false,
  }) => throw UnimplementedError();

  @override
  Future<ReviewSessionSnapshot> submitRating({
    required String sessionId,
    required String actionToken,
    required Rating rating,
  }) => throw UnimplementedError();

  @override
  Stream<ReviewSessionSnapshot?> watchActiveSession({DateTime? now}) =>
      throw UnimplementedError();

  @override
  Stream<TodayProgress> watchTodayProgress({DateTime? now}) =>
      throw UnimplementedError();
}

Future<void> _cleanupSqliteTempDir(Directory dir, File dbFile) async {
  for (final suffix in const <String>['', '-wal', '-shm', '-journal']) {
    final candidate = File('${dbFile.path}$suffix');
    if (await candidate.exists()) {
      await candidate.delete();
    }
  }
  if (await dir.exists()) {
    await dir.delete();
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  group('DriftDeckRepository', () {
    late AppDatabase db;
    late FakeClock clock;
    late _RecordingReviewRepository reviewSpy;
    late List<Set<String>> callbackBatches;
    late DriftDeckRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      db = createTestDatabase();
      clock = FakeClock(DateTime(2026, 11, 26, 10, 0));
      reviewSpy = _RecordingReviewRepository();
      callbackBatches = <Set<String>>[];
      repo = DriftDeckRepository(
        db: db,
        clock: clock,
        prefs: prefs,
        reviewRepositoryResolver: () => reviewSpy,
        onCardsChanged: (affected) async {
          callbackBatches.add(Set<String>.from(affected));
        },
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'preserves multiline text, quotes, commas, and leading zeros verbatim',
      () async {
        final deck = await repo.createDeck(name: '  CS Fundamentals  ');
        expect(deck.name, 'CS Fundamentals');

        const multilineFront =
            '  Line 1: What is "RFC 4180", section 2?\n'
            'Line 2: Keep CRLF\r\n'
            'Line 3: 0012, "quoted"  ';
        const leadingZeroBack = '0012';

        final saved = await repo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: multilineFront,
            back: leadingZeroBack,
            tags: const <String>['  csv ', '0012', 'csv', '', ' "quoted" '],
          ),
        );

        expect(saved.front, multilineFront);
        expect(saved.back, '0012');
        expect(saved.frontNorm, multilineFront.trim());
        expect(saved.tags, const <String>['csv', '0012', '"quoted"']);
        expect(saved.sortOrder, 0);

        final second = await repo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: 'Postal code\nwith newline',
            back: '00042\n"second line", with comma',
          ),
        );
        expect(second.sortOrder, 1);

        final loadedFirst = await repo.getCardById(saved.id);
        expect(loadedFirst, isNotNull);
        expect(loadedFirst!.front, multilineFront);
        expect(loadedFirst.back, '0012');
        expect(loadedFirst.tags, const <String>['csv', '0012', '"quoted"']);

        final allInDeck = await repo.listCardsInDeck(deck.id);
        expect(allInDeck.map((c) => c.id).toList(), <String>[
          saved.id,
          second.id,
        ]);
        expect(allInDeck[1].back, '00042\n"second line", with comma');

        // Creating new cards should not trigger edit/delete session sync.
        expect(reviewSpy.syncedCardIdBatches, isEmpty);
        expect(callbackBatches, isEmpty);
      },
    );

    test(
      'persists across close and reopen on a real NativeDatabase SQLite file',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'mc00_flash_wp3_test_',
        );
        final dbFile = File(p.join(tempDir.path, 'cards_roundtrip.sqlite'));

        try {
          final fileClock = FakeClock(DateTime(2026, 11, 26, 9, 30));
          final dbWrite = AppDatabase(NativeDatabase(dbFile));
          final repoWrite = DriftDeckRepository(db: dbWrite, clock: fileClock);

          final deck = await repoWrite.createDeck(
            name: 'File Persistence Deck',
            description: 'Offline SQLite WAL roundtrip',
            fixedId: 'deck-fixed-001',
          );
          final card1 = await repoWrite.saveCard(
            SaveCardInput(
              id: 'card-fixed-001',
              deckId: deck.id,
              front: 'Question line 1\n"Question, line 2"',
              back: '0012',
              tags: const <String>['code', '0012'],
            ),
          );
          final card2 = await repoWrite.saveCard(
            SaveCardInput(
              deckId: deck.id,
              front: 'CRLF check\r\nSecond line',
              back: '0000\r\n"quoted, answer"',
              tags: const <String>['multiline'],
            ),
          );

          await dbWrite.into(dbWrite.cardReviewStates).insert(
            CardReviewStatesCompanion.insert(
              cardId: card1.id,
              streak: const Value<int>(3),
              intervalDays: const Value<int>(7),
              dueAtMs: DateTime(2026, 12, 3, 4).toUtc().millisecondsSinceEpoch,
              learningRemaining: const Value<int>(0),
              lastReviewedAtMs: fileClock.now().toUtc().millisecondsSinceEpoch,
              totalReviews: const Value<int>(6),
              lapseCount: const Value<int>(1),
            ),
          );

          await dbWrite.close();

          final dbRead = AppDatabase(NativeDatabase(dbFile));
          try {
            final repoRead = DriftDeckRepository(db: dbRead, clock: fileClock);
            final reopenedDeck = await repoRead.getDeckSummary(deck.id);
            expect(reopenedDeck, isNotNull);
            expect(reopenedDeck!.id, 'deck-fixed-001');
            expect(reopenedDeck.name, 'File Persistence Deck');
            expect(reopenedDeck.description, 'Offline SQLite WAL roundtrip');
            expect(reopenedDeck.totalCards, 2);
            expect(reopenedDeck.newCardCount, 1);

            final reopenedCards = await repoRead.listCardsInDeck(deck.id);
            expect(reopenedCards, hasLength(2));

            expect(reopenedCards[0].id, card1.id);
            expect(
              reopenedCards[0].front,
              'Question line 1\n"Question, line 2"',
            );
            expect(reopenedCards[0].back, '0012');
            expect(reopenedCards[0].tags, const <String>['code', '0012']);
            expect(reopenedCards[0].reviewState, isNotNull);
            expect(reopenedCards[0].reviewState!.streak, 3);
            expect(reopenedCards[0].reviewState!.intervalDays, 7);
            expect(reopenedCards[0].reviewState!.lapseCount, 1);

            expect(reopenedCards[1].id, card2.id);
            expect(reopenedCards[1].front, 'CRLF check\r\nSecond line');
            expect(reopenedCards[1].back, '0000\r\n"quoted, answer"');
            expect(reopenedCards[1].reviewState, isNull);
          } finally {
            await dbRead.close();
          }
        } finally {
          await _cleanupSqliteTempDir(tempDir, dbFile);
        }
      },
    );

    test(
      'renaming deck and editing card preserve original UUIDs, sortOrder, timestamps, and review states',
      () async {
        final deck = await repo.createDeck(
          name: 'Initial Name',
          description: 'Initial Desc',
        );
        final c0 = await repo.saveCard(
          SaveCardInput(deckId: deck.id, front: 'Q0', back: 'A0'),
        );
        final c1 = await repo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: 'Original Front',
            back: '0012',
            tags: const <String>['v1'],
          ),
        );

        final dueMs = DateTime(2026, 11, 28, 4).toUtc().millisecondsSinceEpoch;
        final state = CardReviewState(
          cardId: c1.id,
          streak: 2,
          intervalDays: 3,
          dueAtMs: dueMs,
          learningRemaining: 0,
          lastReviewedAtMs: clock.now().toUtc().millisecondsSinceEpoch,
          totalReviews: 5,
          lapseCount: 1,
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: state.cardId,
            streak: Value<int>(state.streak),
            intervalDays: Value<int>(state.intervalDays),
            dueAtMs: state.dueAtMs,
            learningRemaining: Value<int>(state.learningRemaining),
            lastReviewedAtMs: state.lastReviewedAtMs,
            totalReviews: Value<int>(state.totalReviews),
            lapseCount: Value<int>(state.lapseCount),
          ),
        );

        clock.advance(const Duration(minutes: 15));
        await repo.renameDeck(deckId: deck.id, name: '  Renamed Deck  ');

        final renamed = await repo.getDeckSummary(deck.id);
        expect(renamed, isNotNull);
        expect(renamed!.id, deck.id);
        expect(renamed.name, 'Renamed Deck');
        expect(renamed.description, 'Initial Desc');
        expect(renamed.createdAtMs, deck.createdAtMs);
        expect(renamed.updatedAtMs, greaterThan(deck.updatedAtMs));

        clock.advance(const Duration(minutes: 10));
        final edited = await repo.saveCard(
          SaveCardInput(
            id: c1.id,
            deckId: deck.id,
            front: '  Updated Front\nLine 2  ',
            back: '0099',
            tags: const <String>['v2', 'updated'],
          ),
        );

        expect(edited.id, c1.id);
        expect(edited.deckId, deck.id);
        expect(edited.sortOrder, c1.sortOrder);
        expect(edited.createdAtMs, c1.createdAtMs);
        expect(edited.updatedAtMs, greaterThan(c1.updatedAtMs));
        expect(edited.front, '  Updated Front\nLine 2  ');
        expect(edited.frontNorm, 'Updated Front\nLine 2');
        expect(edited.back, '0099');
        expect(edited.tags, const <String>['v2', 'updated']);
        expect(edited.reviewState, state);

        final cardsAfter = await repo.listCardsInDeck(deck.id);
        expect(cardsAfter.map((c) => c.id).toList(), <String>[c0.id, c1.id]);
        expect(cardsAfter[1].reviewState, state);

        expect(reviewSpy.syncedCardIdBatches, <Set<String>>[
          <String>{c1.id},
        ]);
        expect(callbackBatches, <Set<String>>[
          <String>{c1.id},
        ]);
      },
    );

    test(
      'batch deleteCards and moveCardsToDeck run atomically, only affect selected IDs, and notify session sync',
      () async {
        final deckA = await repo.createDeck(name: 'Deck A');
        final deckB = await repo.createDeck(name: 'Deck B');

        final a1 = await repo.saveCard(
          SaveCardInput(deckId: deckA.id, front: 'A1', back: '1'),
        );
        final a2 = await repo.saveCard(
          SaveCardInput(deckId: deckA.id, front: 'A2', back: '2'),
        );
        final a3 = await repo.saveCard(
          SaveCardInput(deckId: deckA.id, front: 'A3', back: '3'),
        );
        final a4 = await repo.saveCard(
          SaveCardInput(deckId: deckA.id, front: 'A4', back: '4'),
        );
        final b1 = await repo.saveCard(
          SaveCardInput(deckId: deckB.id, front: 'B1', back: '10'),
        );

        final nowMs = clock.now().toUtc().millisecondsSinceEpoch;
        for (final card in <Flashcard>[a1, a2, a3, a4]) {
          await db.into(db.cardReviewStates).insert(
            CardReviewStatesCompanion.insert(
              cardId: card.id,
              streak: const Value<int>(1),
              intervalDays: const Value<int>(1),
              dueAtMs: nowMs + 86400000,
              learningRemaining: const Value<int>(0),
              lastReviewedAtMs: nowMs,
              totalReviews: const Value<int>(4),
            ),
          );
        }

        // Batch move {a4, a2} to Deck B: only a2 and a4 move, appended after b1.
        clock.advance(const Duration(minutes: 5));
        await repo.moveCardsToDeck(<String>{a4.id, a2.id}, deckB.id);

        final deckACardsAfterMove = await repo.listCardsInDeck(deckA.id);
        expect(deckACardsAfterMove.map((c) => c.id).toList(), <String>[
          a1.id,
          a3.id,
        ]);
        expect(deckACardsAfterMove[0].reviewState, isNotNull);
        expect(deckACardsAfterMove[1].reviewState, isNotNull);

        final deckBCardsAfterMove = await repo.listCardsInDeck(deckB.id);
        expect(deckBCardsAfterMove.map((c) => c.id).toList(), <String>[
          b1.id,
          a2.id,
          a4.id,
        ]);
        expect(deckBCardsAfterMove[0].sortOrder, 0);
        expect(deckBCardsAfterMove[1].sortOrder, 1);
        expect(deckBCardsAfterMove[2].sortOrder, 2);
        expect(deckBCardsAfterMove[1].reviewState?.streak, 1);
        expect(deckBCardsAfterMove[2].reviewState?.streak, 1);

        expect(reviewSpy.syncedCardIdBatches.last, <String>{a2.id, a4.id});

        // Moving to a non-existent target deck fails atomically with no sync notification.
        final syncCountBeforeInvalidMove = reviewSpy.syncedCardIdBatches.length;
        await expectLater(
          repo.moveCardsToDeck(<String>{a1.id}, 'non-existent-deck'),
          throwsA(isA<StateError>()),
        );
        expect(
          reviewSpy.syncedCardIdBatches.length,
          syncCountBeforeInvalidMove,
        );
        expect(
          (await repo.getCardById(a1.id))?.deckId,
          deckA.id,
        );

        // Batch delete {a2, b1} from Deck B: a4 in Deck B and a1/a3 in Deck A remain untouched.
        await repo.deleteCards(<String>{a2.id, b1.id, 'ghost-id'});

        final deckBCardsAfterDelete = await repo.listCardsInDeck(deckB.id);
        expect(deckBCardsAfterDelete.map((c) => c.id).toList(), <String>[
          a4.id,
        ]);
        expect(deckBCardsAfterDelete.single.reviewState?.streak, 1);

        final deckACardsStillIntact = await repo.listCardsInDeck(deckA.id);
        expect(deckACardsStillIntact.map((c) => c.id).toList(), <String>[
          a1.id,
          a3.id,
        ]);

        // Cascade removed a2's review state while preserving a1, a3, a4 states.
        final remainingStateIds = (await db.select(db.cardReviewStates).get())
            .map((r) => r.cardId)
            .toSet();
        expect(remainingStateIds, <String>{a1.id, a3.id, a4.id});

        expect(reviewSpy.syncedCardIdBatches.last, <String>{a2.id, b1.id});

        // Deleting Deck A cascades its cards & states and reports {a1, a3}.
        await repo.deleteDeck(deckA.id);
        expect(await repo.getDeckSummary(deckA.id), isNull);
        expect(await repo.getCardById(a1.id), isNull);
        expect(await repo.getCardById(a3.id), isNull);
        expect(reviewSpy.syncedCardIdBatches.last, <String>{a1.id, a3.id});
      },
    );

    test(
      'supports case-insensitive search across front/back/tags, exact tagFilter, and deduplicated tag listing',
      () async {
        final deck = await repo.createDeck(name: 'Search Deck');
        final c1 = await repo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: 'Binary Search Tree',
            back: 'O(log n) average lookup',
            tags: const <String>['algo', 'tree', 'algo'],
          ),
        );
        final c2 = await repo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: 'HTTP Status',
            back: '0404 Not Found & 100% literal_match',
            tags: const <String>['network', 'tree-http'],
          ),
        );
        final c3 = await repo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: ' dynamic programming ',
            back: 'Memoization',
            tags: const <String>['Algo', 'DP', 'tree'],
          ),
        );

        // Deduplicated tag list preserves insertion order across cards.
        final tags = await repo.listTagsInDeck(deck.id);
        expect(tags, const <String>['algo', 'tree', 'network', 'tree-http', 'Algo', 'DP']);

        // Front case-insensitive search.
        final hitFront = await repo
            .watchCardsInDeck(deck.id, searchQuery: 'bInArY')
            .first;
        expect(hitFront.map((c) => c.id).toList(), <String>[c1.id]);

        // Back search with SQL LIKE wildcards (`%` and `_`) treated literally.
        final hitLiteralPercent = await repo
            .watchCardsInDeck(deck.id, searchQuery: '100% literal_match')
            .first;
        expect(hitLiteralPercent.map((c) => c.id).toList(), <String>[c2.id]);

        // JSON syntax characters like `[` do not falsely match tagsJson.
        final hitJsonBracket = await repo
            .watchCardsInDeck(deck.id, searchQuery: '[')
            .first;
        expect(hitJsonBracket, isEmpty);

        // Tag case-insensitive search matches both 'algo' and 'Algo'.
        final hitTagSearch = await repo
            .watchCardsInDeck(deck.id, searchQuery: 'ALGO')
            .first;
        expect(hitTagSearch.map((c) => c.id).toList(), <String>[c1.id, c3.id]);

        // Exact tagFilter matches 'tree' (c1, c3) and does NOT match 'tree-http' (c2).
        final hitExactTag = await repo
            .watchCardsInDeck(deck.id, tagFilter: 'tree')
            .first;
        expect(hitExactTag.map((c) => c.id).toList(), <String>[c1.id, c3.id]);

        // Combined searchQuery + tagFilter.
        final hitCombined = await repo
            .watchCardsInDeck(
              deck.id,
              searchQuery: 'memoization',
              tagFilter: 'tree',
            )
            .first;
        expect(hitCombined.map((c) => c.id).toList(), <String>[c3.id]);

        // getCardsByIds preserves requested unique order and skips unknown IDs.
        final orderedBatch = await repo.getCardsByIds(<String>[
          c3.id,
          'missing-id',
          c1.id,
          c3.id,
        ]);
        expect(orderedBatch.map((c) => c.id).toList(), <String>[c3.id, c1.id]);
      },
    );

    test(
      'computes DeckSummary counts, 04:00 logical day quota, clamping, and reactive watchDeckSummaries updates',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          kPrefDailyNewCardsPerDeck: 3,
        });
        final customPrefs = await SharedPreferences.getInstance();
        final summaryClock = FakeClock(DateTime(2026, 11, 26, 3, 59));
        final summaryRepo = DriftDeckRepository(
          db: db,
          clock: summaryClock,
          prefs: customPrefs,
        );

        final emissions = <List<DeckSummary>>[];
        final readyCompleter = Completer<void>();
        final sub = summaryRepo.watchDeckSummaries().listen((snapshot) {
          emissions.add(snapshot);
          if (!readyCompleter.isCompleted) {
            readyCompleter.complete();
          }
        });
        addTearDown(sub.cancel);

        await readyCompleter.future;
        expect(emissions.first, isEmpty);

        final deck1 = await summaryRepo.createDeck(name: 'Deck 1');
        final deck2 = await summaryRepo.createDeck(name: 'Deck 2');

        // 5 cards in Deck 1:
        // cLearn: learningRemaining = 2 -> learningCount
        // cDueGrad: learningRemaining = 0, dueAt <= now -> dueGraduatedCount
        // cFutureNear: learningRemaining = 0, dueAt = +1d -> nextDueAtMs
        // cFutureFar: learningRemaining = 0, dueAt = +3d
        // cNew: no card_review_states row -> newCardCount
        final cLearn = await summaryRepo.saveCard(
          SaveCardInput(deckId: deck1.id, front: 'Learn', back: 'A'),
        );
        final cDueGrad = await summaryRepo.saveCard(
          SaveCardInput(deckId: deck1.id, front: 'DueGrad', back: 'B'),
        );
        final cFutureNear = await summaryRepo.saveCard(
          SaveCardInput(deckId: deck1.id, front: 'FutureNear', back: 'C'),
        );
        final cFutureFar = await summaryRepo.saveCard(
          SaveCardInput(deckId: deck1.id, front: 'FutureFar', back: 'D'),
        );
        await summaryRepo.saveCard(
          SaveCardInput(deckId: deck1.id, front: 'NewCard', back: 'E'),
        );

        final nowAt0359Ms = summaryClock.now().toUtc().millisecondsSinceEpoch;
        final prevDay0400Ms = DateTime(
          2026,
          11,
          25,
          4,
        ).toUtc().millisecondsSinceEpoch;
        final futureNearMs = DateTime(
          2026,
          11,
          27,
          4,
        ).toUtc().millisecondsSinceEpoch;
        final futureFarMs = DateTime(
          2026,
          11,
          29,
          4,
        ).toUtc().millisecondsSinceEpoch;

        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cLearn.id,
            dueAtMs: prevDay0400Ms,
            learningRemaining: const Value<int>(2),
            learningDayKey: const Value<int>(20261125),
            lastReviewedAtMs: nowAt0359Ms - 1000,
            totalReviews: const Value<int>(2),
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cDueGrad.id,
            streak: const Value<int>(2),
            intervalDays: const Value<int>(3),
            dueAtMs: nowAt0359Ms,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: prevDay0400Ms,
            totalReviews: const Value<int>(5),
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cFutureNear.id,
            streak: const Value<int>(1),
            intervalDays: const Value<int>(1),
            dueAtMs: futureNearMs,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: nowAt0359Ms,
            totalReviews: const Value<int>(4),
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: cFutureFar.id,
            streak: const Value<int>(2),
            intervalDays: const Value<int>(3),
            dueAtMs: futureFarMs,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: nowAt0359Ms,
            totalReviews: const Value<int>(5),
          ),
        );

        // Insert a completed session and logs on logical day 2026-11-25 (at 22:30 local):
        // - cLearn introduced formally (phase = 'new', isPractice = 0) -> counts (1)
        // - duplicate 'new' log on cLearn -> deduplicated by DISTINCT card_id
        // - cFutureNear introduced formally -> counts (2)
        // - cDueGrad log with phase = 'review' -> ignored
        // - cFutureFar log with isPractice = 1 -> ignored
        // - log from previous logical day (2026-11-25 03:30) -> ignored
        await db.into(db.reviewSessions).insert(
          ReviewSessionsCompanion.insert(
            id: 'sess-1',
            scopeType: 'deck',
            deckId: Value<String>(deck1.id),
            queueJson: '[]',
            status: 'completed',
            logicalDayKey: 20261125,
            startedAtMs: prevDay0400Ms,
            updatedAtMs: nowAt0359Ms,
          ),
        );

        final sameLogicalDayEveningMs = DateTime(
          2026,
          11,
          25,
          22,
          30,
        ).toUtc().millisecondsSinceEpoch;
        final beforeLogicalDayStartMs = DateTime(
          2026,
          11,
          25,
          3,
          30,
        ).toUtc().millisecondsSinceEpoch;

        await db.batch((batch) {
          batch.insertAll(db.reviewLogs, <ReviewLogsCompanion>[
            ReviewLogsCompanion.insert(
              id: 'log-new-1',
              sessionId: 'sess-1',
              cardId: cLearn.id,
              actionToken: 'sess-1:0',
              rating: 'remembered',
              phase: 'new',
              prevStreak: 0,
              newStreak: 0,
              prevLearningRemaining: 4,
              newLearningRemaining: 3,
              reviewedAtMs: sameLogicalDayEveningMs,
            ),
            ReviewLogsCompanion.insert(
              id: 'log-new-1-dup',
              sessionId: 'sess-1',
              cardId: cLearn.id,
              actionToken: 'sess-1:1',
              rating: 'remembered',
              phase: 'new',
              prevStreak: 0,
              newStreak: 0,
              prevLearningRemaining: 3,
              newLearningRemaining: 2,
              reviewedAtMs: sameLogicalDayEveningMs + 1000,
            ),
            ReviewLogsCompanion.insert(
              id: 'log-new-2',
              sessionId: 'sess-1',
              cardId: cFutureNear.id,
              actionToken: 'sess-1:2',
              rating: 'remembered',
              phase: 'new',
              prevStreak: 0,
              newStreak: 0,
              prevLearningRemaining: 4,
              newLearningRemaining: 3,
              reviewedAtMs: sameLogicalDayEveningMs + 2000,
            ),
            ReviewLogsCompanion.insert(
              id: 'log-review-ignored',
              sessionId: 'sess-1',
              cardId: cDueGrad.id,
              actionToken: 'sess-1:3',
              rating: 'remembered',
              phase: 'review',
              prevStreak: 1,
              newStreak: 2,
              prevLearningRemaining: 0,
              newLearningRemaining: 0,
              reviewedAtMs: sameLogicalDayEveningMs + 3000,
            ),
            ReviewLogsCompanion.insert(
              id: 'log-practice-ignored',
              sessionId: 'sess-1',
              cardId: cFutureFar.id,
              actionToken: 'sess-1:4',
              rating: 'remembered',
              phase: 'new',
              prevStreak: 0,
              newStreak: 0,
              prevLearningRemaining: 4,
              newLearningRemaining: 4,
              isPractice: const Value<int>(1),
              reviewedAtMs: sameLogicalDayEveningMs + 4000,
            ),
            ReviewLogsCompanion.insert(
              id: 'log-prior-day-ignored',
              sessionId: 'sess-1',
              cardId: cFutureFar.id,
              actionToken: 'sess-1:5',
              rating: 'remembered',
              phase: 'new',
              prevStreak: 0,
              newStreak: 0,
              prevLearningRemaining: 4,
              newLearningRemaining: 3,
              reviewedAtMs: beforeLogicalDayStartMs,
            ),
          ]);
        });

        // Allow stream microtasks to settle after batch insert.
        await Future<void>.delayed(const Duration(milliseconds: 30));

        // At 03:59 on 2026-11-26, logical day is still 2026-11-25 -> 2 introduced today, quota = 3 - 2 = 1.
        final at0359 = await summaryRepo.listDeckSummaries();
        expect(at0359.map((d) => d.id).toList(), <String>[deck1.id, deck2.id]);
        final d1Summary0359 = at0359[0];
        expect(d1Summary0359.totalCards, 5);
        expect(d1Summary0359.learningCount, 1);
        expect(d1Summary0359.dueGraduatedCount, 1);
        expect(d1Summary0359.dueReviewCount, 2); // Strictly excludes newCardCount
        expect(d1Summary0359.newCardCount, 1);
        expect(d1Summary0359.remainingDailyNewQuota, 1);
        expect(d1Summary0359.nextDueAtMs, futureNearMs);

        final d2Summary0359 = at0359[1];
        expect(d2Summary0359.totalCards, 0);
        expect(d2Summary0359.dueReviewCount, 0);
        expect(d2Summary0359.newCardCount, 0);
        expect(d2Summary0359.remainingDailyNewQuota, 3);
        expect(d2Summary0359.nextDueAtMs, isNull);

        // Verify watchDeckSummaries emitted the latest state matching listDeckSummaries.
        expect(emissions.last, at0359);

        // Cross 04:00 rollover to 04:01 -> logical day becomes 2026-11-26, introducedToday resets to 0!
        summaryClock.setNow(DateTime(2026, 11, 26, 4, 1));
        final d1At0401 = await summaryRepo.getDeckSummary(deck1.id);
        expect(d1At0401, isNotNull);
        expect(d1At0401!.remainingDailyNewQuota, 3);

        // Verify quota clamping to 0..100 when out-of-range values are stored in SharedPreferences.
        await customPrefs.setInt(kPrefDailyNewCardsPerDeck, 250);
        summaryRepo.notifyExternalChange();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(emissions.last.first.remainingDailyNewQuota, 100);

        await customPrefs.setInt(kPrefDailyNewCardsPerDeck, -5);
        expect((await summaryRepo.getDeckSummary(deck1.id))!.remainingDailyNewQuota, 0);
      },
    );

    test('validates non-blank deck names and card front/back inputs', () async {
      await expectLater(
        repo.createDeck(name: '   \n\t  '),
        throwsArgumentError,
      );
      final deck = await repo.createDeck(name: 'Valid');
      await expectLater(
        repo.renameDeck(deckId: deck.id, name: '   '),
        throwsArgumentError,
      );
      await expectLater(
        repo.renameDeck(deckId: 'missing-deck', name: 'New Name'),
        throwsStateError,
      );
      await expectLater(
        repo.saveCard(
          SaveCardInput(deckId: deck.id, front: '  \n ', back: 'Answer'),
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.saveCard(
          SaveCardInput(deckId: deck.id, front: 'Question', back: '\t  '),
        ),
        throwsArgumentError,
      );
    });

    test(
      'orders decks and cards by sortOrder ASC, createdAtMs ASC and pushes live watchCardsInDeck updates on cascade delete',
      () async {
        await db.batch((batch) {
          batch.insertAll(db.decks, <DecksCompanion>[
            DecksCompanion.insert(
              id: 'd-late',
              name: 'Tie Later',
              sortOrder: const Value<int>(5),
              createdAtMs: 2000,
              updatedAtMs: 2000,
            ),
            DecksCompanion.insert(
              id: 'd-early',
              name: 'Tie Earlier',
              sortOrder: const Value<int>(5),
              createdAtMs: 1000,
              updatedAtMs: 1000,
            ),
            DecksCompanion.insert(
              id: 'd-first',
              name: 'Lowest Order',
              sortOrder: const Value<int>(1),
              createdAtMs: 9000,
              updatedAtMs: 9000,
            ),
          ]);
        });

        final decks = await repo.listDeckSummaries();
        expect(decks.map((d) => d.id).toList(), <String>[
          'd-first',
          'd-early',
          'd-late',
        ]);

        final cardSnapshots = <List<Flashcard>>[];
        final initialLoaded = Completer<void>();
        final cardSub = repo.watchCardsInDeck('d-first').listen((cards) {
          cardSnapshots.add(cards);
          if (!initialLoaded.isCompleted) {
            initialLoaded.complete();
          }
        });
        addTearDown(cardSub.cancel);
        await initialLoaded.future;
        expect(cardSnapshots.first, isEmpty);

        await db.batch((batch) {
          batch.insertAll(db.cards, <CardsCompanion>[
            CardsCompanion.insert(
              id: 'c-tie-late',
              deckId: 'd-first',
              front: 'Late',
              back: '2',
              frontNorm: 'Late',
              sortOrder: 0,
              createdAtMs: 5000,
              updatedAtMs: 5000,
            ),
            CardsCompanion.insert(
              id: 'c-tie-early',
              deckId: 'd-first',
              front: 'Early',
              back: '1',
              frontNorm: 'Early',
              sortOrder: 0,
              createdAtMs: 3000,
              updatedAtMs: 3000,
            ),
          ]);
        });
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(cardSnapshots.last.map((c) => c.id).toList(), <String>[
          'c-tie-early',
          'c-tie-late',
        ]);

        // Attach a session and log to d-first, then deleteDeck and verify cascade cleanup + empty stream emission.
        await db.into(db.reviewSessions).insert(
          ReviewSessionsCompanion.insert(
            id: 'sess-cascade',
            scopeType: 'deck',
            deckId: const Value<String>('d-first'),
            queueJson: '[]',
            status: 'completed',
            logicalDayKey: 20261126,
            startedAtMs: 3000,
            updatedAtMs: 3000,
          ),
        );
        await db.into(db.reviewLogs).insert(
          ReviewLogsCompanion.insert(
            id: 'log-cascade',
            sessionId: 'sess-cascade',
            cardId: 'c-tie-early',
            actionToken: 'sess-cascade:0',
            rating: 'remembered',
            phase: 'new',
            prevStreak: 0,
            newStreak: 0,
            prevLearningRemaining: 4,
            newLearningRemaining: 3,
            reviewedAtMs: 3500,
          ),
        );

        await repo.deleteDeck('d-first');
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(cardSnapshots.last, isEmpty);
        expect(await db.select(db.reviewSessions).get(), isEmpty);
        expect(await db.select(db.reviewLogs).get(), isEmpty);
      },
    );
  });
}
