import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/csv_exchange/csv_import_analyzer.dart';
import 'package:mc00_flash/features/csv_exchange/rfc4180_csv_codec.dart';

import '../support/support.dart';

/// Wrapper around [DeckRepository] that fails the test immediately if any
/// mutating method is invoked during read-only import analysis.
class _ReadOnlyGuardDeckRepository implements DeckRepository {
  _ReadOnlyGuardDeckRepository(this._inner);

  final DeckRepository _inner;

  Never _forbidWrite(String method) {
    throw StateError('CsvImportAnalyzer must not call write method: $method');
  }

  @override
  Stream<List<DeckSummary>> watchDeckSummaries({DateTime? now}) =>
      _inner.watchDeckSummaries(now: now);

  @override
  Future<List<DeckSummary>> listDeckSummaries({DateTime? now}) =>
      _inner.listDeckSummaries(now: now);

  @override
  Future<DeckSummary?> getDeckSummary(String deckId, {DateTime? now}) =>
      _inner.getDeckSummary(deckId, now: now);

  @override
  Stream<List<Flashcard>> watchCardsInDeck(
    String deckId, {
    String searchQuery = '',
    String? tagFilter,
  }) => _inner.watchCardsInDeck(
    deckId,
    searchQuery: searchQuery,
    tagFilter: tagFilter,
  );

  @override
  Future<List<Flashcard>> listCardsInDeck(String deckId) =>
      _inner.listCardsInDeck(deckId);

  @override
  Future<Flashcard?> getCardById(String cardId) => _inner.getCardById(cardId);

  @override
  Future<List<Flashcard>> getCardsByIds(Iterable<String> cardIds) =>
      _inner.getCardsByIds(cardIds);

  @override
  Future<List<String>> listTagsInDeck(String deckId) =>
      _inner.listTagsInDeck(deckId);

  @override
  Future<DeckSummary> createDeck({
    required String name,
    String description = '',
    String? fixedId,
  }) => _forbidWrite('createDeck');

  @override
  Future<void> renameDeck({
    required String deckId,
    required String name,
    String? description,
  }) => _forbidWrite('renameDeck');

  @override
  Future<void> deleteDeck(String deckId) => _forbidWrite('deleteDeck');

  @override
  Future<Flashcard> saveCard(SaveCardInput input) => _forbidWrite('saveCard');

  @override
  Future<void> deleteCards(Set<String> cardIds) => _forbidWrite('deleteCards');

  @override
  Future<void> moveCardsToDeck(Set<String> cardIds, String targetDeckId) =>
      _forbidWrite('moveCardsToDeck');
}

CsvDecodeResult _decodeCsv(String text) {
  const codec = Rfc4180CsvCodec();
  return codec.decodeCsvBytes(Uint8List.fromList(utf8.encode(text)));
}

void main() {
  late InMemoryDeckRepository backingRepo;
  late DefaultCsvImportAnalyzer analyzer;

  setUp(() {
    backingRepo = InMemoryDeckRepository();
    analyzer = DefaultCsvImportAnalyzer(
      _ReadOnlyGuardDeckRepository(backingRepo),
    );
  });

  tearDown(() {
    backingRepo.dispose();
  });

  group('DefaultCsvImportAnalyzer inferColumnMapping', () {
    test('matches standard 6 columns, English/Chinese aliases, and ignores duplicate roles', () {
      final standard = analyzer.inferColumnMapping(<List<String>>[
        <String>[' Card-ID ', 'Deck_ID', 'Deck Name', 'Front', 'Back', 'Tags'],
      ]);
      expect(standard.hasHeader, isTrue);
      expect(standard.columnRoles, <int, CsvFieldRole>{
        0: CsvFieldRole.cardId,
        1: CsvFieldRole.deckId,
        2: CsvFieldRole.deckName,
        3: CsvFieldRole.front,
        4: CsvFieldRole.back,
        5: CsvFieldRole.tags,
      });

      final chineseAndDuplicate = analyzer.inferColumnMapping(<List<String>>[
        <String>['ID', '卡组名', '题面', '正面', '答案', '背面', '标签', '备注'],
      ]);
      expect(chineseAndDuplicate.columnRoles, <int, CsvFieldRole>{
        0: CsvFieldRole.cardId,
        1: CsvFieldRole.deckName,
        2: CsvFieldRole.front,
        3: CsvFieldRole.ignore,
        4: CsvFieldRole.back,
        5: CsvFieldRole.ignore,
        6: CsvFieldRole.tags,
        7: CsvFieldRole.ignore,
      });

      final qaAliases = analyzer.inferColumnMapping(<List<String>>[
        <String>['Question', 'Answer', 'Tag', '卡组'],
      ]);
      expect(qaAliases.columnRoles, <int, CsvFieldRole>{
        0: CsvFieldRole.front,
        1: CsvFieldRole.back,
        2: CsvFieldRole.tags,
        3: CsvFieldRole.deckName,
      });
    });

    test('maps columns 0/1/2 by position when hasHeader is false', () {
      final twoCols = analyzer.inferColumnMapping(
        <List<String>>[
          <String>['apple', '苹果'],
        ],
        hasHeader: false,
      );
      expect(twoCols.hasHeader, isFalse);
      expect(twoCols.columnRoles, <int, CsvFieldRole>{
        0: CsvFieldRole.front,
        1: CsvFieldRole.back,
      });

      final fourCols = analyzer.inferColumnMapping(
        <List<String>>[
          <String>['apple', '苹果', '名词;水果', 'extra'],
        ],
        hasHeader: false,
      );
      expect(fourCols.hasHeader, isFalse);
      expect(fourCols.columnRoles, <int, CsvFieldRole>{
        0: CsvFieldRole.front,
        1: CsvFieldRole.back,
        2: CsvFieldRole.tags,
        3: CsvFieldRole.ignore,
      });
    });
  });

  group('DefaultCsvImportAnalyzer parseTagsCell', () {
    test('parses standard JSON string array and falls back to multi-delimiter splitting with deduplication', () {
      expect(analyzer.parseTagsCell(''), isEmpty);
      expect(analyzer.parseTagsCell('[]'), isEmpty);
      expect(
        analyzer.parseTagsCell(encodeTagsJson(<String>['高频', ' 易错 ', '高频'])),
        equals(<String>['高频', '易错']),
      );
      expect(
        analyzer.parseTagsCell(' 英语 ; 四级 ； 高频 , 易错 、 核心 | 必考 ; 英语 ; '),
        equals(<String>['英语', '四级', '高频', '易错', '核心', '必考']),
      );
      // Bracketed plain tags that are not valid JSON arrays still split cleanly.
      expect(
        analyzer.parseTagsCell('[CET4];[高频]'),
        equals(<String>['[CET4]', '[高频]']),
      );
    });
  });

  group('DefaultCsvImportAnalyzer 6-category classification & headerless mode', () {
    test('classifies all 6 categories accurately in a single import plan', () async {
      final deck = await backingRepo.createDeck(
        name: '计算机基础',
        fixedId: 'deck-cs',
      );
      await backingRepo.saveCard(
        SaveCardInput(
          id: 'card-same',
          deckId: deck.id,
          front: 'HTTP 默认端口',
          back: '0080',
          tags: const <String>['网络', '基础'],
        ),
      );
      await backingRepo.saveCard(
        SaveCardInput(
          id: 'card-conflict',
          deckId: deck.id,
          front: 'HTTPS 默认端口',
          back: '443（旧）',
          tags: const <String>['网络'],
        ),
      );
      await backingRepo.saveCard(
        SaveCardInput(
          id: 'card-existing-front',
          deckId: deck.id,
          front: 'TCP 三次握手',
          back: 'SYN -> SYN/ACK -> ACK',
        ),
      );

      const csv =
          'card_id,deck_id,deck,front,back,tags\r\n'
          'card-new,deck-cs,计算机基础,UDP 特点,无连接,"[""网络""]"\r\n'
          'card-same,deck-cs,计算机基础,HTTP 默认端口,0080,网络;基础\r\n'
          'card-conflict,deck-cs,计算机基础,HTTPS 默认端口,0443,"[""网络"",""安全""]"\r\n'
          ',deck-cs,计算机基础,  TCP 三次握手  ,重复题面测试,[]\r\n'
          ',deck-cs,计算机基础,DNS 作用,域名解析,[]\r\n'
          ',deck-cs,计算机基础,DNS 作用 ,文件内前序新卡同题测试,[]\r\n'
          'card-dup-id,deck-cs,计算机基础,同ID版本A,答案A,[]\r\n'
          'card-dup-id,deck-cs,计算机基础,同ID版本B,答案B,[]\r\n'
          'card-bad,deck-cs,计算机基础,   ,缺少题面,[]\r\n';

      final plan = await analyzer.buildImportPlan(
        sourceFileName: 'cs.csv',
        decoded: _decodeCsv(csv),
      );

      expect(plan.newCount, 2); // card-new + first DNS 作用
      expect(plan.identicalSkipCount, 1); // card-same
      expect(plan.updateConflictCount, 1); // card-conflict
      expect(plan.duplicateSuspectCount, 2); // TCP 三次握手 + second DNS 作用
      expect(plan.inFileDuplicateErrorCount, 2); // both card-dup-id rows
      expect(plan.validationErrorCount, 1); // card-bad
      expect(plan.totalErrorCount, 3);
      expect(plan.canCommit, isFalse);

      // Enabling skipErrorItems allows committing valid items when errors exist.
      final skippablePlan = await analyzer.buildImportPlan(
        sourceFileName: 'cs.csv',
        decoded: _decodeCsv(csv),
        skipErrorItems: true,
      );
      expect(skippablePlan.canCommit, isTrue);

      // Verify inFileDuplicateIdError partner indices and physical line numbers.
      final dupItems = plan.items
          .where((e) => e.category == CsvImportCategory.inFileDuplicateIdError)
          .toList();
      expect(dupItems.length, 2);
      expect(dupItems[0].recordIndex, 7);
      expect(dupItems[0].lineNumber, 8);
      expect(dupItems[0].conflictPartnerRecordIndices, equals(<int>[8]));
      expect(dupItems[0].conflictPartnerLineNumbers, equals(<int>[9]));
      expect(dupItems[1].recordIndex, 8);
      expect(dupItems[1].lineNumber, 9);
      expect(dupItems[1].conflictPartnerRecordIndices, equals(<int>[7]));
      expect(dupItems[1].conflictPartnerLineNumbers, equals(<int>[8]));
    });

    test('merges completely identical in-file duplicate card_id rows without error', () async {
      const csv =
          'card_id,deck_id,deck,front,back,tags\r\n'
          'c-100,d-1,线性代数,矩阵的秩,0012,"[""重点""]"\r\n'
          'c-100,d-1,线性代数,矩阵的秩,0012,重点\r\n';

      final plan = await analyzer.buildImportPlan(
        sourceFileName: 'algebra.csv',
        decoded: _decodeCsv(csv),
      );

      expect(plan.inFileDuplicateErrorCount, 0);
      expect(plan.items.length, 1);
      expect(plan.items.single.category, CsvImportCategory.newCard);
      expect(plan.items.single.back, '0012');
      expect(plan.canCommit, isTrue);
    });

    test('supports headerless 3-column CSV and enforces defaultTargetDeck for missing deck', () async {
      const csv = 'apple,苹果,水果;基础\r\nbanana,香蕉,水果\r\n';
      final decoded = _decodeCsv(csv);
      final noHeaderMapping = analyzer.inferColumnMapping(
        decoded.rows,
        hasHeader: false,
      );

      final missingDeckPlan = await analyzer.buildImportPlan(
        sourceFileName: 'words.csv',
        decoded: decoded,
        mappingOverride: noHeaderMapping,
      );
      expect(missingDeckPlan.items.length, 2);
      expect(missingDeckPlan.hasMissingTargetDeck, isTrue);
      expect(missingDeckPlan.canCommit, isFalse);

      final withTargetPlan = await analyzer.buildImportPlan(
        sourceFileName: 'words.csv',
        decoded: decoded,
        mappingOverride: noHeaderMapping,
        defaultTargetDeck: const CsvTargetDeckChoice(
          deckName: '新建词汇本',
          createIfMissing: true,
        ),
      );
      expect(withTargetPlan.hasMissingTargetDeck, isFalse);
      expect(withTargetPlan.canCommit, isTrue);
      expect(withTargetPlan.items[0].resolvedDeckName, '新建词汇本');
      expect(withTargetPlan.items[0].tags, equals(<String>['水果', '基础']));
    });
  });

  group('DefaultCsvImportAnalyzer same-name / different-deck_id conflict', () {
    test(
      'blocks canCommit when unresolved and applies mergeIntoLocalDeck vs createSeparateWithFileId',
      () async {
        final localDeck = await backingRepo.createDeck(
          name: '英语四级',
          fixedId: 'local-cet4',
        );
        await backingRepo.saveCard(
          SaveCardInput(
            id: 'local-c1',
            deckId: localDeck.id,
            front: 'abandon',
            back: '放弃',
          ),
        );

        const csv =
            'card_id,deck_id,deck,front,back,tags\r\n'
            ',remote-cet4,英语四级,abandon,放弃（异端无ID）,[]\r\n'
            'remote-c2,remote-cet4,英语四级,precise,精确的,[]\r\n';
        final decoded = _decodeCsv(csv);

        // 1. Default unresolved: blocks commit.
        final unresolvedPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cet4.csv',
          decoded: decoded,
        );
        expect(unresolvedPlan.hasUnresolvedSameNameDeckConflict, isTrue);
        expect(unresolvedPlan.canCommit, isFalse);
        final conflict = unresolvedPlan.sameNameDeckConflicts['remote-cet4'];
        expect(conflict, isNotNull);
        expect(conflict!.localDeckId, 'local-cet4');
        expect(conflict.deckName, '英语四级');
        expect(conflict.resolution, SameNameDeckResolution.unresolved);

        // 2. mergeIntoLocalDeck: resolves to local-cet4 and detects duplicate front 'abandon'.
        final mergedPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cet4.csv',
          decoded: decoded,
          sameNameResolutions: const <String, SameNameDeckResolution>{
            'remote-cet4': SameNameDeckResolution.mergeIntoLocalDeck,
          },
        );
        expect(mergedPlan.hasUnresolvedSameNameDeckConflict, isFalse);
        expect(mergedPlan.canCommit, isTrue);
        expect(mergedPlan.items[0].resolvedDeckId, 'local-cet4');
        expect(
          mergedPlan.items[0].category,
          CsvImportCategory.duplicateFrontSuspect,
        );
        expect(mergedPlan.items[1].resolvedDeckId, 'local-cet4');
        expect(mergedPlan.items[1].category, CsvImportCategory.newCard);

        // 3. createSeparateWithFileId: keeps remote-cet4 as separate deck, so 'abandon' is newCard.
        final separatePlan = await analyzer.buildImportPlan(
          sourceFileName: 'cet4.csv',
          decoded: decoded,
          sameNameResolutions: const <String, SameNameDeckResolution>{
            'remote-cet4': SameNameDeckResolution.createSeparateWithFileId,
          },
        );
        expect(separatePlan.hasUnresolvedSameNameDeckConflict, isFalse);
        expect(separatePlan.canCommit, isTrue);
        expect(separatePlan.items[0].resolvedDeckId, 'remote-cet4');
        expect(separatePlan.items[0].category, CsvImportCategory.newCard);
        expect(separatePlan.items[1].resolvedDeckId, 'remote-cet4');
      },
    );
  });

  group('DefaultCsvImportAnalyzer cross-deck ownership & batch/item overrides', () {
    test(
      'preserves local deck by default on same card_id and moves deck only when syncDeckOnOverwrite is true and overwriting',
      () async {
        final deckA = await backingRepo.createDeck(
          name: '本地原卡组',
          fixedId: 'deck-a',
        );
        final deckB = await backingRepo.createDeck(
          name: 'CSV目标卡组',
          fixedId: 'deck-b',
        );

        await backingRepo.saveCard(
          SaveCardInput(
            id: 'card-1',
            deckId: deckA.id,
            front: '题面1',
            back: '旧答案',
          ),
        );
        await backingRepo.saveCard(
          SaveCardInput(
            id: 'card-2',
            deckId: deckA.id,
            front: '题面2',
            back: '未改答案',
          ),
        );

        final csv =
            'card_id,deck_id,deck,front,back,tags\r\n'
            'card-1,${deckB.id},${deckB.name},题面1,新答案,[]\r\n'
            'card-2,${deckB.id},${deckB.name},题面2,未改答案,[]\r\n';
        final decoded = _decodeCsv(csv);

        // Default syncDeckOnOverwrite = false:
        // card-1 is updateConflict staying in deck-a; card-2 is identicalSkip staying in deck-a.
        final defaultPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cross.csv',
          decoded: decoded,
        );
        expect(defaultPlan.items[0].category, CsvImportCategory.updateConflict);
        expect(defaultPlan.items[0].crossDeckConflict, isTrue);
        expect(defaultPlan.items[0].resolvedDeckId, deckA.id);
        expect(defaultPlan.items[1].category, CsvImportCategory.identicalSkip);
        expect(defaultPlan.items[1].crossDeckConflict, isTrue);
        expect(defaultPlan.items[1].resolvedDeckId, deckA.id);

        // syncDeckOnOverwrite = true (with overwriteLocal):
        // both card-1 and card-2 become updateConflict targeting deck-b!
        final syncPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cross.csv',
          decoded: decoded,
          syncDeckOnOverwrite: true,
        );
        expect(syncPlan.items[0].category, CsvImportCategory.updateConflict);
        expect(syncPlan.items[0].resolvedDeckId, deckB.id);
        expect(syncPlan.items[1].category, CsvImportCategory.updateConflict);
        expect(syncPlan.items[1].resolvedDeckId, deckB.id);

        // Per-item override keepLocal on record 1 keeps deck-a while record 2 moves to deck-b.
        final overriddenSyncPlan = await analyzer.buildImportPlan(
          sourceFileName: 'cross.csv',
          decoded: decoded,
          syncDeckOnOverwrite: true,
          itemConflictOverrides: const <int, ConflictResolution>{
            1: ConflictResolution.keepLocal,
          },
        );
        expect(
          overriddenSyncPlan.items[0].effectiveConflictResolution(
            overriddenSyncPlan.batchConflictResolution,
          ),
          ConflictResolution.keepLocal,
        );
        expect(overriddenSyncPlan.items[0].resolvedDeckId, deckA.id);
        expect(overriddenSyncPlan.items[1].resolvedDeckId, deckB.id);
      },
    );

    test('applies batch and individual overrides for updateConflict and duplicateFrontSuspect', () async {
      final deck = await backingRepo.createDeck(
        name: '物理',
        fixedId: 'deck-phys',
      );
      await backingRepo.saveCard(
        SaveCardInput(
          id: 'p-1',
          deckId: deck.id,
          front: '光速近似值',
          back: '3e8 m/s',
        ),
      );
      await backingRepo.saveCard(
        SaveCardInput(
          id: 'p-2',
          deckId: deck.id,
          front: '普朗克常量',
          back: '6.626e-34 J*s',
        ),
      );

      const csv =
          'card_id,deck_id,deck,front,back,tags\r\n'
          'p-1,deck-phys,物理,光速近似值,299792458 m/s,[]\r\n'
          'p-2,deck-phys,物理,普朗克常量,6.63e-34 J*s,[]\r\n'
          ',deck-phys,物理,光速近似值,无ID重复1,[]\r\n'
          ',deck-phys,物理,普朗克常量,无ID重复2,[]\r\n';

      final plan = await analyzer.buildImportPlan(
        sourceFileName: 'phys.csv',
        decoded: _decodeCsv(csv),
        batchConflictResolution: ConflictResolution.keepLocal,
        batchSuspectResolution: DuplicateSuspectResolution.skip,
        itemConflictOverrides: const <int, ConflictResolution>{
          2: ConflictResolution.overwriteLocal,
        },
        itemSuspectOverrides: const <int, DuplicateSuspectResolution>{
          4: DuplicateSuspectResolution.keepBoth,
        },
      );

      expect(
        plan.items[0].effectiveConflictResolution(plan.batchConflictResolution),
        ConflictResolution.keepLocal,
      );
      expect(
        plan.items[1].effectiveConflictResolution(plan.batchConflictResolution),
        ConflictResolution.overwriteLocal,
      );
      expect(
        plan.items[2].effectiveSuspectResolution(plan.batchSuspectResolution),
        DuplicateSuspectResolution.skip,
      );
      expect(
        plan.items[3].effectiveSuspectResolution(plan.batchSuspectResolution),
        DuplicateSuspectResolution.keepBoth,
      );
    });

    test('falls back to source file basename when deck_id is new and deck name is blank, and blocks commit when all rows are errors', () async {
      const csvFallbackName =
          'card_id,deck_id,deck,front,back,tags\r\n'
          'c-new,deck-uuid-99,,微积分基本定理,牛顿-莱布尼茨公式,[]\r\n';
      final fallbackPlan = await analyzer.buildImportPlan(
        sourceFileName: 'C:/Downloads/高等数学上册.CSV',
        decoded: _decodeCsv(csvFallbackName),
      );
      expect(fallbackPlan.canCommit, isTrue);
      expect(fallbackPlan.items.single.resolvedDeckId, 'deck-uuid-99');
      expect(fallbackPlan.items.single.resolvedDeckName, '高等数学上册');

      const allErrorsCsv = 'unknown1,unknown2\r\nfoo,bar\r\n';
      final allErrorsPlan = await analyzer.buildImportPlan(
        sourceFileName: 'broken.csv',
        decoded: _decodeCsv(allErrorsCsv),
        skipErrorItems: true,
      );
      expect(allErrorsPlan.validationErrorCount, 1);
      expect(allErrorsPlan.canCommit, isFalse);
    });
  });
}
