import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/database/app_database.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/csv_exchange/csv_exchange_service.dart';
import 'package:mc00_flash/features/csv_exchange/csv_import_analyzer.dart';
import 'package:mc00_flash/features/csv_exchange/rfc4180_csv_codec.dart';
import 'package:mc00_flash/features/decks/deck_repository.dart';

import '../support/support.dart';

void main() {
  const codec = Rfc4180CsvCodec();

  group('DriftCsvExchangeService export & atomic import', () {
    test(
      'exports standard 6-column UTF-8 BOM + CRLF CSV preserving 0012, multiline, commas, quotes, and JSON tags',
      () async {
        final db = createTestDatabase();
        addTearDown(db.close);
        final clock = FakeClock(DateTime.utc(2026, 11, 26, 8));
        final deckRepo = DriftDeckRepository(db: db, clock: clock);
        final service = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
        );

        final deckA = await deckRepo.createDeck(
          name: '计算机网络',
          fixedId: 'deck-net',
        );
        final deckB = await deckRepo.createDeck(
          name: '操作系统',
          fixedId: 'deck-os',
        );

        final c1 = await deckRepo.saveCard(
          SaveCardInput(
            id: 'card-01',
            deckId: deckA.id,
            front: '第一行问题\n第二行补充, 含英文逗号与 "双引号"',
            back: '0012',
            tags: const <String>['高频', '易错', '高频'],
          ),
        );
        final c2 = await deckRepo.saveCard(
          SaveCardInput(
            id: 'card-02',
            deckId: deckA.id,
            front: '=SUM(A1:A2) 公式前缀原样保留',
            back: 'Line A\r\nLine B',
            tags: const <String>[],
          ),
        );
        final c3 = await deckRepo.saveCard(
          SaveCardInput(
            id: 'card-03',
            deckId: deckB.id,
            front: '页表作用',
            back: '虚拟页号到物理页框映射',
            tags: const <String>['内存管理'],
          ),
        );

        final deckBytes = await service.exportDeckCsv(deckA.id);
        expect(deckBytes.sublist(0, 3), equals(<int>[0xEF, 0xBB, 0xBF]));

        final rawCsvText = utf8.decode(deckBytes.sublist(3));
        expect(rawCsvText.contains('\r\n'), isTrue);
        expect(
          rawCsvText.startsWith('card_id,deck_id,deck,front,back,tags\r\n'),
          isTrue,
        );

        final decoded = codec.decodeCsvBytes(deckBytes);
        expect(decoded.hadUtf8Bom, isTrue);
        expect(decoded.rows.length, 3);
        expect(decoded.rows[0], equals(kStandardCsvHeaders));
        expect(
          decoded.rows[1],
          equals(<String>[
            c1.id,
            deckA.id,
            '计算机网络',
            '第一行问题\n第二行补充, 含英文逗号与 "双引号"',
            '0012',
            '["高频","易错"]',
          ]),
        );
        expect(
          decoded.rows[2],
          equals(<String>[
            c2.id,
            deckA.id,
            '计算机网络',
            '=SUM(A1:A2) 公式前缀原样保留',
            'Line A\r\nLine B',
            '[]',
          ]),
        );

        // Multi-select export preserves requested order, deduplicates, and resolves cross-deck names.
        final selectedBytes = await service.exportCardsCsv(<String>[
          c3.id,
          c1.id,
          c3.id,
        ]);
        final selectedDecoded = codec.decodeCsvBytes(selectedBytes);
        expect(selectedDecoded.rows.length, 3);
        expect(selectedDecoded.rows[1][0], c3.id);
        expect(selectedDecoded.rows[1][2], '操作系统');
        expect(selectedDecoded.rows[2][0], c1.id);
        expect(selectedDecoded.rows[2][2], '计算机网络');
        expect(selectedDecoded.rows[2][4], '0012');
      },
    );

    test(
      'consecutive imports of the same CSV keep deck and card counts strictly constant',
      () async {
        final db = createTestDatabase();
        addTearDown(db.close);
        final clock = FakeClock(DateTime.utc(2026, 11, 26, 9));
        final deckRepo = DriftDeckRepository(db: db, clock: clock);
        final analyzer = DefaultCsvImportAnalyzer(deckRepo);
        final service = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
        );

        const csvText =
            'card_id,deck_id,deck,front,back,tags\r\n'
            'c-1,d-fixed,离散数学,"集合 A, B 的对称差",0012,"[""集合论"",""基础""]"\r\n'
            'c-2,d-fixed,离散数学,"多行命题\n第二行","真值 ""T""",[]\r\n'
            'c-3,d-fixed,离散数学,欧拉图充要条件,连通且所有顶点度数为偶数,"[""图论""]"\r\n';
        final csvBytes = Uint8List.fromList(utf8.encode(csvText));
        final decoded = codec.decodeCsvBytes(csvBytes);

        // First import into empty database.
        final firstPlan = await analyzer.buildImportPlan(
          sourceFileName: 'discrete.csv',
          decoded: decoded,
        );
        expect(firstPlan.canCommit, isTrue);
        final firstResult = await service.commitImportPlan(firstPlan);
        expect(firstResult.createdDeckIds, equals(<String>['d-fixed']));
        expect(firstResult.insertedCount, 3);
        expect(firstResult.updatedCount, 0);
        expect(firstResult.skippedCount, 0);
        expect(firstResult.primaryDeckId, 'd-fixed');

        final cardsAfterFirst = await deckRepo.listCardsInDeck('d-fixed');
        expect(cardsAfterFirst.length, 3);
        expect(cardsAfterFirst[0].back, '0012');
        expect(cardsAfterFirst[1].front, '多行命题\n第二行');
        expect(cardsAfterFirst[1].back, '真值 "T"');

        // Advance clock and import the exact same CSV a second time.
        clock.advance(const Duration(hours: 2));
        final secondPlan = await analyzer.buildImportPlan(
          sourceFileName: 'discrete.csv',
          decoded: decoded,
        );
        expect(secondPlan.identicalSkipCount, 3);
        expect(secondPlan.canCommit, isTrue);

        final secondResult = await service.commitImportPlan(secondPlan);
        expect(secondResult.createdDeckIds, isEmpty);
        expect(secondResult.insertedCount, 0);
        expect(secondResult.updatedCount, 0);
        expect(secondResult.skippedCount, 3);
        expect(secondResult.primaryDeckId, 'd-fixed');

        final decksAfterSecond = await deckRepo.listDeckSummaries();
        final cardsAfterSecond = await deckRepo.listCardsInDeck('d-fixed');
        expect(decksAfterSecond.length, 1);
        expect(cardsAfterSecond.length, 3);
        // Identical skip must not even bump updatedAtMs.
        expect(
          cardsAfterSecond.map((c) => c.updatedAtMs).toList(),
          equals(cardsAfterFirst.map((c) => c.updatedAtMs).toList()),
        );
      },
    );

    test(
      'partial import never deletes unmentioned cards and never touches card_review_states or review_logs',
      () async {
        final db = createTestDatabase();
        addTearDown(db.close);
        final clock = FakeClock(DateTime.utc(2026, 11, 26, 10));
        final syncedBatches = <Set<String>>[];
        final fakeReviewRepo = InMemoryReviewRepository(
          deckRepo: InMemoryDeckRepository(clock: clock),
          clock: clock,
          scheduler: const FakeReviewScheduler(),
        );
        addTearDown(fakeReviewRepo.dispose);

        final deckRepo = DriftDeckRepository(db: db, clock: clock);
        final analyzer = DefaultCsvImportAnalyzer(deckRepo);
        final service = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
          onCardsChanged: (ids) async {
            syncedBatches.add(ids);
          },
          reviewRepositoryResolver: () => fakeReviewRepo,
        );

        final deck = await deckRepo.createDeck(
          name: '数据结构',
          fixedId: 'deck-ds',
        );
        await deckRepo.saveCard(
          SaveCardInput(
            id: 'keep-untouched-1',
            deckId: deck.id,
            front: '红黑树性质',
            back: '根叶黑、不红红、黑路同',
          ),
        );
        await deckRepo.saveCard(
          SaveCardInput(
            id: 'keep-untouched-2',
            deckId: deck.id,
            front: 'B+ 树特点',
            back: '非叶仅索引，叶子链表相连',
          ),
        );
        await deckRepo.saveCard(
          SaveCardInput(
            id: 'conflict-reviewed',
            deckId: deck.id,
            front: 'AVL 平衡因子范围',
            back: '旧答案：-1 到 1',
          ),
        );
        await deckRepo.saveCard(
          SaveCardInput(
            id: 'identical-reviewed',
            deckId: deck.id,
            front: '哈希冲突开放定址',
            back: '0012',
          ),
        );

        // Seed personal review states and review logs in SQLite.
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: 'conflict-reviewed',
            streak: const Value<int>(3),
            intervalDays: const Value<int>(7),
            dueAtMs: 1800000000000,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: 1799400000000,
            totalReviews: const Value<int>(6),
            lapseCount: const Value<int>(1),
          ),
        );
        await db.into(db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: 'keep-untouched-1',
            streak: const Value<int>(0),
            intervalDays: const Value<int>(0),
            dueAtMs: 1799300000000,
            learningRemaining: const Value<int>(2),
            learningDayKey: const Value<int>(20261126),
            lastReviewedAtMs: 1799350000000,
            totalReviews: const Value<int>(2),
            lapseCount: const Value<int>(0),
          ),
        );
        await db.into(db.reviewSessions).insert(
          ReviewSessionsCompanion.insert(
            id: 'sess-1',
            scopeType: 'deck',
            deckId: Value<String>(deck.id),
            queueJson: '[]',
            status: 'completed',
            logicalDayKey: 20261126,
            startedAtMs: 1799300000000,
            updatedAtMs: 1799400000000,
          ),
        );
        await db.into(db.reviewLogs).insert(
          ReviewLogsCompanion.insert(
            id: 'log-1',
            sessionId: 'sess-1',
            cardId: 'conflict-reviewed',
            actionToken: 'sess-1:0',
            rating: 'remembered',
            phase: 'review',
            prevStreak: 2,
            newStreak: 3,
            prevLearningRemaining: 0,
            newLearningRemaining: 0,
            scheduledDueAtMs: const Value<int>(1800000000000),
            reviewedAtMs: 1799400000000,
          ),
        );

        final statesBefore = await (db.select(
          db.cardReviewStates,
        )..orderBy([(s) => OrderingTerm.asc(s.cardId)])).get();
        final logsBefore = await db.select(db.reviewLogs).get();

        // Partial CSV mentions only 2 existing cards + 1 new card (leaves 2 other cards unmentioned).
        const partialCsv =
            'card_id,deck_id,deck,front,back,tags\r\n'
            'conflict-reviewed,deck-ds,数据结构,AVL 平衡因子范围,"新答案：{-1, 0, +1}","[""树""]"\r\n'
            'identical-reviewed,deck-ds,数据结构,哈希冲突开放定址,0012,[]\r\n'
            'added-card,deck-ds,数据结构,堆排序空间复杂度,O(1),[]\r\n';

        final plan = await analyzer.buildImportPlan(
          sourceFileName: 'partial.csv',
          decoded: codec.decodeCsvBytes(
            Uint8List.fromList(utf8.encode(partialCsv)),
          ),
        );
        final commitResult = await service.commitImportPlan(plan);

        expect(commitResult.insertedCount, 1);
        expect(commitResult.updatedCount, 1);
        expect(commitResult.skippedCount, 1);

        // Unmentioned cards remain completely intact; total is now 5.
        final allCards = await deckRepo.listCardsInDeck(deck.id);
        expect(allCards.length, 5);
        expect(
          allCards.map((c) => c.id),
          containsAll(<String>[
            'keep-untouched-1',
            'keep-untouched-2',
            'conflict-reviewed',
            'identical-reviewed',
            'added-card',
          ]),
        );
        final updatedCard = await deckRepo.getCardById('conflict-reviewed');
        expect(updatedCard!.back, '新答案：{-1, 0, +1}');
        expect(updatedCard.reviewState?.streak, 3);
        expect(updatedCard.reviewState?.dueAtMs, 1800000000000);
        expect(updatedCard.reviewState?.lapseCount, 1);

        // Ironclad check: card_review_states and review_logs are 100% untouched!
        final statesAfter = await (db.select(
          db.cardReviewStates,
        )..orderBy([(s) => OrderingTerm.asc(s.cardId)])).get();
        final logsAfter = await db.select(db.reviewLogs).get();
        expect(statesAfter, equals(statesBefore));
        expect(logsAfter, equals(logsBefore));

        // Session sync callbacks invoked with updated card ID.
        expect(syncedBatches, equals(<Set<String>>[<String>{'conflict-reviewed'}]));
        expect(
          fakeReviewRepo.syncCalls,
          equals(<Set<String>>[<String>{'conflict-reviewed'}]),
        );
      },
    );

    test(
      'preserves local deck on cross-deck overwrite by default and moves deck when syncDeckOnOverwrite is true',
      () async {
        final db = createTestDatabase();
        addTearDown(db.close);
        final clock = FakeClock(DateTime.utc(2026, 11, 26, 11));
        final deckRepo = DriftDeckRepository(db: db, clock: clock);
        final analyzer = DefaultCsvImportAnalyzer(deckRepo);
        final service = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
        );

        final localDeck = await deckRepo.createDeck(
          name: '本地原卡组',
          fixedId: 'deck-local',
        );
        await deckRepo.saveCard(
          SaveCardInput(
            id: 'card-cross',
            deckId: localDeck.id,
            front: 'OSI 七层模型',
            back: '旧背诵口诀',
          ),
        );

        const crossCsv =
            'card_id,deck_id,deck,front,back,tags\r\n'
            'card-cross,deck-remote,远端新卡组,OSI 七层模型,物数网传会表应,[]\r\n';
        final decoded = codec.decodeCsvBytes(
          Uint8List.fromList(utf8.encode(crossCsv)),
        );

        // 1. Default syncDeckOnOverwrite = false: updates content, stays in deck-local, does NOT create deck-remote.
        final keepDeckPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cross.csv',
          decoded: decoded,
          syncDeckOnOverwrite: false,
        );
        final res1 = await service.commitImportPlan(keepDeckPlan);
        expect(res1.updatedCount, 1);
        expect(res1.createdDeckIds, isEmpty);
        final afterKeepDeck = await deckRepo.getCardById('card-cross');
        expect(afterKeepDeck!.deckId, 'deck-local');
        expect(afterKeepDeck.back, '物数网传会表应');
        expect(await deckRepo.getDeckSummary('deck-remote'), isNull);

        // 2. syncDeckOnOverwrite = true: creates deck-remote and moves card-cross into deck-remote.
        final moveDeckPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cross.csv',
          decoded: decoded,
          syncDeckOnOverwrite: true,
        );
        final res2 = await service.commitImportPlan(moveDeckPlan);
        expect(res2.updatedCount, 1);
        expect(res2.createdDeckIds, equals(<String>['deck-remote']));
        final afterMoveDeck = await deckRepo.getCardById('card-cross');
        expect(afterMoveDeck!.deckId, 'deck-remote');
      },
    );

    test(
      'handles headerless new-deck creation, same-name conflict resolutions, per-item overrides, and skipErrorItems',
      () async {
        final db = createTestDatabase();
        addTearDown(db.close);
        final clock = FakeClock(DateTime.utc(2026, 11, 26, 12));
        final deckRepo = DriftDeckRepository(db: db, clock: clock);
        final analyzer = DefaultCsvImportAnalyzer(deckRepo);
        final service = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
        );

        // 1. Uncommittable plans must throw immediately with zero DB writes.
        const invalidCsv = 'front,back\r\n,缺少正面\r\n有效正面,0012\r\n';
        final decodedInvalid = codec.decodeCsvBytes(
          Uint8List.fromList(utf8.encode(invalidCsv)),
        );
        final blockedPlan = await analyzer.buildImportPlan(
          sourceFileName: 'invalid.csv',
          decoded: decodedInvalid,
          defaultTargetDeck: const CsvTargetDeckChoice(
            deckName: '词汇本',
            createIfMissing: true,
          ),
          skipErrorItems: false,
        );
        expect(blockedPlan.canCommit, isFalse);
        await expectLater(
          service.commitImportPlan(blockedPlan),
          throwsA(isA<StateError>()),
        );
        expect(await deckRepo.listDeckSummaries(), isEmpty);

        // 2. Enabling skipErrorItems creates single new deck with UUID v4 and imports valid row.
        final allowedPlan = blockedPlan.copyWith(skipErrorItems: true);
        expect(allowedPlan.canCommit, isTrue);
        final res = await service.commitImportPlan(allowedPlan);
        expect(res.createdDeckIds.length, 1);
        expect(res.insertedCount, 1);
        expect(res.skippedCount, 1);
        final createdDeckId = res.createdDeckIds.single;
        final createdCards = await deckRepo.listCardsInDeck(createdDeckId);
        expect(createdCards.length, 1);
        expect(createdCards.single.back, '0012');

        // 3. Same-name / different deck_id: createSeparateWithFileId preserves fileDeckId.
        const sameNameCsv =
            'card_id,deck_id,deck,front,back,tags\r\n'
            'remote-1,fixed-remote-id,词汇本,异端同组名卡,0099,[]\r\n';
        final sameNamePlan = await analyzer.buildImportPlan(
          sourceFileName: 'same_name.csv',
          decoded: codec.decodeCsvBytes(
            Uint8List.fromList(utf8.encode(sameNameCsv)),
          ),
          sameNameResolutions: const <String, SameNameDeckResolution>{
            'fixed-remote-id': SameNameDeckResolution.createSeparateWithFileId,
          },
        );
        final separateRes = await service.commitImportPlan(sameNamePlan);
        expect(
          separateRes.createdDeckIds,
          equals(<String>['fixed-remote-id']),
        );
        expect(
          (await deckRepo.listDeckSummaries()).length,
          2,
        );
      },
    );

    test(
      'rolls back 100% of created decks, inserted cards, and updated cards on any mid-transaction failure',
      () async {
        final db = createTestDatabase();
        addTearDown(db.close);
        final clock = FakeClock(DateTime.utc(2026, 11, 26, 13));
        final syncedBatches = <Set<String>>[];
        final deckRepo = DriftDeckRepository(db: db, clock: clock);
        final analyzer = DefaultCsvImportAnalyzer(deckRepo);

        final existingDeck = await deckRepo.createDeck(
          name: '既有卡组',
          fixedId: 'deck-existing',
        );
        await deckRepo.saveCard(
          SaveCardInput(
            id: 'card-existing',
            deckId: existingDeck.id,
            front: '原始题面',
            back: '0012',
          ),
        );

        const batchCsv =
            'card_id,deck_id,deck,front,back,tags\r\n'
            'card-existing,deck-existing,既有卡组,被覆盖题面,9999,[]\r\n'
            'new-card-1,deck-brand-new,新建事务卡组,新卡一,答案一,[]\r\n'
            'new-card-2,deck-brand-new,新建事务卡组,TRIGGER_ABORT_ROW,答案二,[]\r\n';
        final plan = await analyzer.buildImportPlan(
          sourceFileName: 'rollback.csv',
          decoded: codec.decodeCsvBytes(
            Uint8List.fromList(utf8.encode(batchCsv)),
          ),
        );
        expect(plan.canCommit, isTrue);

        // Case A: Injected Dart exception mid-batch after updating card-existing and creating deck-brand-new + new-card-1.
        final faultyService = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
          onCardsChanged: (ids) async => syncedBatches.add(ids),
          debugBeforeItemWrite: (index, item) {
            if (index == 2) {
              throw StateError('Simulated mid-transaction crash at item #2');
            }
          },
        );

        await expectLater(
          faultyService.commitImportPlan(plan),
          throwsA(isA<StateError>()),
        );

        expect(await deckRepo.getDeckSummary('deck-brand-new'), isNull);
        expect(await deckRepo.getCardById('new-card-1'), isNull);
        expect(await deckRepo.getCardById('new-card-2'), isNull);
        final intactAfterDartThrow = await deckRepo.getCardById('card-existing');
        expect(intactAfterDartThrow!.front, '原始题面');
        expect(intactAfterDartThrow.back, '0012');
        expect(syncedBatches, isEmpty);

        // Case B: Native SQLite trigger ABORT mid-transaction on 3rd row.
        await db.customStatement(
          'CREATE TEMP TRIGGER abort_on_third_card '
          'BEFORE INSERT ON cards '
          "WHEN NEW.front = 'TRIGGER_ABORT_ROW' "
          'BEGIN '
          "  SELECT RAISE(ABORT, 'sqlite trigger abort'); "
          'END;',
        );

        final cleanService = DriftCsvExchangeService(
          db: db,
          codec: codec,
          clock: clock,
          onCardsChanged: (ids) async => syncedBatches.add(ids),
        );

        await expectLater(
          cleanService.commitImportPlan(plan),
          throwsA(anything),
        );

        expect(await deckRepo.getDeckSummary('deck-brand-new'), isNull);
        expect(await deckRepo.getCardById('new-card-1'), isNull);
        expect(await deckRepo.getCardById('new-card-2'), isNull);
        final intactAfterSqlAbort = await deckRepo.getCardById('card-existing');
        expect(intactAfterSqlAbort!.front, '原始题面');
        expect(intactAfterSqlAbort.back, '0012');
        expect(syncedBatches, isEmpty);
      },
    );
  });
}
