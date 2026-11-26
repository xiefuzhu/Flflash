import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/app/application.dart';
import 'package:mc00_flash/app/theme/theme_controller.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/database/app_database.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/ai_quiz/ai_settings_section.dart';
import 'package:mc00_flash/features/csv_exchange/csv_import_preview_sheet.dart';
import 'package:mc00_flash/features/review/review_home_section.dart';
import 'package:mc00_flash/features/review/review_page.dart';
import 'package:mc00_flash/features/review/review_settings_section.dart';
import 'package:mc00_flash/ui/home_shell.dart';
import 'package:mc00_flash/ui/prism.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/support.dart';

class _SimulatedDevice {
  _SimulatedDevice._({
    required this.name,
    required this.db,
    required this.clock,
    required this.container,
  });

  final String name;
  final AppDatabase db;
  final FakeClock clock;
  final ProviderContainer container;

  static Future<_SimulatedDevice> create(
    String name, {
    required DateTime initialTime,
  }) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final db = createTestDatabase();
    final clock = FakeClock(initialTime);
    final container = ProviderContainer(
      overrides: buildAppProviderOverrides(
        sharedPreferences: prefs,
        database: db,
        clock: clock,
      ),
    );
    return _SimulatedDevice._(
      name: name,
      db: db,
      clock: clock,
      container: container,
    );
  }

  DeckRepository get deckRepo => container.read(deckRepositoryProvider);
  ReviewRepository get reviewRepo => container.read(reviewRepositoryProvider);
  CsvCodec get csvCodec => container.read(csvCodecProvider);
  CsvImportAnalyzer get csvAnalyzer =>
      container.read(csvImportAnalyzerProvider);
  CsvExchangeService get csvExchange =>
      container.read(csvExchangeServiceProvider);

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test(
    'Cross-device CSV roundtrip: Windows Device A -> Android Device B -> macOS Device C -> Device A preserve schedule -> 2-card subset export & non-destructive import',
    () async {
      final deviceA = await _SimulatedDevice.create(
        'Windows-A',
        initialTime: DateTime(2026, 11, 26, 9, 30),
      );
      final deviceB = await _SimulatedDevice.create(
        'Android-B',
        initialTime: DateTime(2026, 11, 26, 10, 0),
      );
      final deviceC = await _SimulatedDevice.create(
        'macOS-C',
        initialTime: DateTime(2026, 11, 26, 10, 15),
      );

      addTearDown(() async {
        await deviceC.dispose();
        await deviceB.dispose();
        await deviceA.dispose();
      });

      // ======================================================================
      // Step 1: Device A (Windows) creates deck + 4 characteristic cards,
      // reviews Card 1 to establish formal review state & logs, exports CSV.
      // ======================================================================
      final deckA = await deviceA.deckRepo.createDeck(
        name: '跨端网络与编码验收组',
        description: '覆盖中文、逗号、双引号、多行换行与 0012 前导零',
      );

      final card1 = await deviceA.deckRepo.saveCard(
        SaveCardInput(
          deckId: deckA.id,
          front: '第 1 题：HTTP 响应头 "Cache-Control: no-cache, no-store"\n代表什么含义？',
          back: '禁止直接使用缓存，且不得将响应报文写入持久化存储。',
          tags: const <String>['HTTP', '缓存,控制'],
        ),
      );
      final card2 = await deviceA.deckRepo.saveCard(
        SaveCardInput(
          deckId: deckA.id,
          front: '第 2 题：四位端口偏移校验码（必须保留前导零）',
          back: '0012',
          tags: const <String>['前导零', '0012'],
        ),
      );
      final card3 = await deviceA.deckRepo.saveCard(
        SaveCardInput(
          deckId: deckA.id,
          front: '第 3 题：C 字面量 "a, \\"b\\""\n包含几个双引号字符？',
          back: '第一行：字面量内容含 2 个双引号\n第二行：外层为语法定界符',
          tags: const <String>['C语言', '转义'],
        ),
      );
      final card4 = await deviceA.deckRepo.saveCard(
        SaveCardInput(
          deckId: deckA.id,
          front: '第 4 题：进程调度中，先来先服务, 短作业优先, 时间片轮转各有何侧重？',
          back: '分别侧重公平简单、平均周转时间最短与交互响应及时。',
          tags: const <String>['操作系统'],
        ),
      );

      // Limit daily new cards to 1 so only Card 1 is drawn & reviewed on Device A.
      await deviceA.reviewRepo.setDailyNewCardsPerDeck(1);
      var sessionA = await deviceA.reviewRepo.startOrResumeDeckSession(
        deckA.id,
      );
      expect(sessionA.queue.map((q) => q.cardId), equals(<String>[card1.id]));

      // Complete 4 "remembered" learning reps on Day 1 -> Card 1 graduates (streak=1, interval=1).
      while (!sessionA.isCompleted) {
        final revealed = await deviceA.reviewRepo.markCurrentCardRevealed(
          sessionA.sessionId,
        );
        sessionA = await deviceA.reviewRepo.submitRating(
          sessionId: revealed.sessionId,
          actionToken: revealed.actionToken,
          rating: Rating.remembered,
        );
      }

      // Advance Device A clock past next day 04:00 (with daily new limit = 0) and
      // pass 1 due review -> streak = 2, intervalDays = 3, totalReviews = 5.
      await deviceA.reviewRepo.setDailyNewCardsPerDeck(0);
      deviceA.clock.setNow(DateTime(2026, 11, 27, 8, 0));
      var day2SessionA = await deviceA.reviewRepo.startOrResumeDeckSession(
        deckA.id,
      );
      expect(
        day2SessionA.queue.map((q) => q.cardId),
        equals(<String>[card1.id]),
      );
      final revealedDay2 = await deviceA.reviewRepo.markCurrentCardRevealed(
        day2SessionA.sessionId,
      );
      day2SessionA = await deviceA.reviewRepo.submitRating(
        sessionId: revealedDay2.sessionId,
        actionToken: revealedDay2.actionToken,
        rating: Rating.remembered,
      );
      expect(day2SessionA.isCompleted, isTrue);

      final card1StateBefore = await (deviceA.db.select(
        deviceA.db.cardReviewStates,
      )..where((s) => s.cardId.equals(card1.id))).getSingle();
      expect(card1StateBefore.streak, 2);
      expect(card1StateBefore.intervalDays, 3);
      expect(card1StateBefore.totalReviews, 5);

      final card1LogsBefore =
          await (deviceA.db.select(deviceA.db.reviewLogs)
                ..where((l) => l.cardId.equals(card1.id))
                ..orderBy(<OrderClauseGenerator<$ReviewLogsTable>>[
                  (l) => OrderingTerm.asc(l.reviewedAtMs),
                  (l) => OrderingTerm.asc(l.id),
                ]))
              .get();
      expect(card1LogsBefore, hasLength(5));

      // Export full deck CSV from Device A.
      final exportedFromA = await deviceA.csvExchange.exportDeckCsv(deckA.id);
      expect(
        exportedFromA.sublist(0, 3),
        equals(const <int>[0xEF, 0xBB, 0xBF]),
      );
      final rawTextA = utf8.decode(exportedFromA.sublist(3));
      expect(rawTextA, contains('\r\n'));

      // ======================================================================
      // Step 2: Device B (Android) imports CSV, edits Card 1 front, re-exports.
      // ======================================================================
      final decodedOnB = deviceB.csvCodec.decodeCsvBytes(exportedFromA);
      expect(decodedOnB.hadUtf8Bom, isTrue);
      final planOnB = await deviceB.csvAnalyzer.buildImportPlan(
        sourceFileName: 'deck_a.csv',
        decoded: decodedOnB,
      );
      expect(planOnB.canCommit, isTrue);
      final commitOnB = await deviceB.csvExchange.commitImportPlan(planOnB);
      expect(commitOnB.createdDeckIds, equals(<String>[deckA.id]));
      expect(commitOnB.insertedCount, 4);
      expect(commitOnB.updatedCount, 0);
      expect(commitOnB.skippedCount, 0);

      const revisedCard1Front =
          '第 1 题（Android 修订）：HTTP 响应头 "Cache-Control: no-cache, no-store"\n在浏览器与代理中代表什么精确语义？';
      final card1OnB = await deviceB.deckRepo.getCardById(card1.id);
      expect(card1OnB, isNotNull);
      await deviceB.deckRepo.saveCard(
        SaveCardInput(
          id: card1.id,
          deckId: deckA.id,
          front: revisedCard1Front,
          back: card1OnB!.back,
          tags: card1OnB.tags,
        ),
      );

      final exportedFromB = await deviceB.csvExchange.exportDeckCsv(deckA.id);

      // ======================================================================
      // Step 3: Empty Device C (macOS) imports revised CSV -> 4 inserted,
      // 0 review states/logs, verbatim '0012' / quotes / commas / newlines.
      // ======================================================================
      final decodedOnC = deviceC.csvCodec.decodeCsvBytes(exportedFromB);
      final planOnC = await deviceC.csvAnalyzer.buildImportPlan(
        sourceFileName: 'deck_b_revised.csv',
        decoded: decodedOnC,
      );
      final commitOnC = await deviceC.csvExchange.commitImportPlan(planOnC);
      expect(commitOnC.insertedCount, 4);
      expect(commitOnC.updatedCount, 0);
      expect(commitOnC.skippedCount, 0);

      final statesOnC = await deviceC.db.select(deviceC.db.cardReviewStates).get();
      final logsOnC = await deviceC.db.select(deviceC.db.reviewLogs).get();
      expect(statesOnC, isEmpty);
      expect(logsOnC, isEmpty);

      final cardsOnC = <String, Flashcard>{
        for (final c in await deviceC.deckRepo.listCardsInDeck(deckA.id))
          c.id: c,
      };
      expect(cardsOnC, hasLength(4));
      expect(cardsOnC[card1.id]!.front, equals(revisedCard1Front));
      expect(cardsOnC[card2.id]!.back, equals('0012'));
      expect(cardsOnC[card2.id]!.tags, equals(const <String>['前导零', '0012']));
      expect(cardsOnC[card3.id]!.front, equals(card3.front));
      expect(cardsOnC[card3.id]!.back, equals(card3.back));
      expect(cardsOnC[card4.id]!.front, equals(card4.front));

      // ======================================================================
      // Step 4: Re-import revised CSV back into Device A -> 1 updated,
      // 3 skipped, total still 4, Card 1 review schedule & logs 100% intact.
      // ======================================================================
      final decodedBackOnA = deviceA.csvCodec.decodeCsvBytes(exportedFromB);
      final planBackOnA = await deviceA.csvAnalyzer.buildImportPlan(
        sourceFileName: 'deck_b_revised.csv',
        decoded: decodedBackOnA,
      );
      expect(
        planBackOnA.countByCategory(CsvImportCategory.updateConflict),
        equals(1),
      );
      expect(
        planBackOnA.countByCategory(CsvImportCategory.identicalSkip),
        equals(3),
      );

      final commitBackOnA = await deviceA.csvExchange.commitImportPlan(
        planBackOnA,
      );
      expect(commitBackOnA.insertedCount, 0);
      expect(commitBackOnA.updatedCount, 1);
      expect(commitBackOnA.skippedCount, 3);

      final cardsBackOnA = await deviceA.deckRepo.listCardsInDeck(deckA.id);
      expect(cardsBackOnA, hasLength(4));
      final updatedCard1OnA = await deviceA.deckRepo.getCardById(card1.id);
      expect(updatedCard1OnA!.front, equals(revisedCard1Front));

      final card1StateAfter = await (deviceA.db.select(
        deviceA.db.cardReviewStates,
      )..where((s) => s.cardId.equals(card1.id))).getSingle();
      expect(card1StateAfter.dueAtMs, equals(card1StateBefore.dueAtMs));
      expect(card1StateAfter.streak, equals(card1StateBefore.streak));
      expect(
        card1StateAfter.intervalDays,
        equals(card1StateBefore.intervalDays),
      );
      expect(
        card1StateAfter.learningRemaining,
        equals(card1StateBefore.learningRemaining),
      );
      expect(
        card1StateAfter.totalReviews,
        equals(card1StateBefore.totalReviews),
      );
      expect(card1StateAfter.lapseCount, equals(card1StateBefore.lapseCount));
      expect(
        card1StateAfter.lastReviewedAtMs,
        equals(card1StateBefore.lastReviewedAtMs),
      );

      final card1LogsAfter =
          await (deviceA.db.select(deviceA.db.reviewLogs)
                ..where((l) => l.cardId.equals(card1.id))
                ..orderBy(<OrderClauseGenerator<$ReviewLogsTable>>[
                  (l) => OrderingTerm.asc(l.reviewedAtMs),
                  (l) => OrderingTerm.asc(l.id),
                ]))
              .get();
      expect(card1LogsAfter, equals(card1LogsBefore));

      // ======================================================================
      // Step 5: Select 2 cards for partial CSV export -> preview lists strictly
      // 2 items, and committing into 4-card deck never deletes the other 2.
      // ======================================================================
      await deviceA.deckRepo.saveCard(
        SaveCardInput(
          id: card3.id,
          deckId: deckA.id,
          front: card3.front,
          back: '${card3.back}\n第三行：Windows 补充批注',
          tags: card3.tags,
        ),
      );

      final partialBytes = await deviceA.csvExchange.exportCardsCsv(<String>[
        card2.id,
        card3.id,
      ]);
      final decodedPartialOnC = deviceC.csvCodec.decodeCsvBytes(partialBytes);
      // 1 header row + 2 data rows = 3 physical CSV records.
      expect(decodedPartialOnC.rows, hasLength(3));

      final partialPlanOnC = await deviceC.csvAnalyzer.buildImportPlan(
        sourceFileName: 'selected_2_cards.csv',
        decoded: decodedPartialOnC,
      );
      expect(partialPlanOnC.items, hasLength(2));
      expect(
        partialPlanOnC.countByCategory(CsvImportCategory.identicalSkip),
        equals(1),
      );
      expect(
        partialPlanOnC.countByCategory(CsvImportCategory.updateConflict),
        equals(1),
      );

      final partialCommitOnC = await deviceC.csvExchange.commitImportPlan(
        partialPlanOnC,
      );
      expect(partialCommitOnC.insertedCount, 0);
      expect(partialCommitOnC.updatedCount, 1);
      expect(partialCommitOnC.skippedCount, 1);

      final remainingCardsOnC = await deviceC.deckRepo.listCardsInDeck(
        deckA.id,
      );
      expect(remainingCardsOnC, hasLength(4));
      expect(
        remainingCardsOnC.map((c) => c.id).toSet(),
        equals(<String>{card1.id, card2.id, card3.id, card4.id}),
      );
      final updatedCard3OnC = await deviceC.deckRepo.getCardById(card3.id);
      expect(updatedCard3OnC!.back, endsWith('第三行：Windows 补充批注'));
    },
  );

  testWidgets(
    'Full Application integration: wires slots, handles IncomingCsvSource into CsvImportPreviewSheet, launches ReviewPage, and resumes on HomePage',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 860);
      addTearDown(() {
        LiquidGlassHost.debugLastCapture = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemeStorageKeys.liquidGlass: 'off',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = createTestDatabase();
      final clock = FakeClock(DateTime(2026, 11, 26, 14, 0));
      final incomingCsvSource = FakeIncomingCsvSource();
      final secureStore = InMemorySecureKeyValueStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildAppProviderOverrides(
            sharedPreferences: prefs,
            secureKeyValueStore: secureStore,
            database: db,
            clock: clock,
            incomingCsvSource: incomingCsvSource,
          ),
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      // Empty library onboarding rendered via wired HomePage.
      expect(find.text('欢迎使用 mc00Flash 离线闪卡'), findsOneWidget);

      // Simulate Android warm-resume incoming CSV intent with '0012' leading zero.
      const csvContent =
          '\uFEFFcard_id,deck_id,deck,front,back,tags\r\n'
          'c-ext-1,d-ext-1,外部导入测试组,"多行题面\n保留前导零",0012,"[""前导零""]"\r\n';
      incomingCsvSource.emitIncoming(
        IncomingCsvPayload(
          path: '/tmp/shared_cards.csv',
          displayName: 'shared_cards.csv',
          bytes: Uint8List.fromList(utf8.encode(csvContent)),
        ),
      );
      await tester.pumpAndSettle();

      // CsvImportPreviewSheet opened automatically inside HomeShell.
      expect(find.byType(CsvImportPreviewSheet), findsOneWidget);

      // Commit import inside preview sheet.
      final commitBtn = find.byKey(
        const ValueKey<String>('csv_confirm_import_button'),
      );
      await tester.ensureVisible(commitBtn);
      await tester.tap(commitBtn);
      await tester.pumpAndSettle();

      // Tap "一键开始复习" inside commit summary -> closes sheet & pushes ReviewPage!
      final startReviewBtn = find.byKey(
        const ValueKey<String>('csv_start_review_button'),
      );
      await tester.ensureVisible(startReviewBtn);
      await tester.tap(startReviewBtn);
      await tester.pumpAndSettle();

      expect(find.byType(ReviewPage), findsOneWidget);
      expect(find.textContaining('多行题面'), findsOneWidget);

      // Reveal via Space shortcut and verify '0012' answer is displayed verbatim.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('0012'), findsOneWidget);

      // Press Escape to exit ReviewPage back to HomePage while keeping active session.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(ReviewHomeSection), findsOneWidget);
      expect(find.textContaining('继续上次复习'), findsOneWidget);

      // Switch to Settings tab (index 2) and verify both wired settings sections mount.
      container.read(homeTabIndexProvider.notifier).select(2);
      await tester.pumpAndSettle();

      expect(find.byType(ReviewSettingsSection), findsOneWidget);
      expect(find.byType(AiSettingsSection), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 7));
      incomingCsvSource.dispose();
      await tester.runAsync(db.close);
    },
  );
}
