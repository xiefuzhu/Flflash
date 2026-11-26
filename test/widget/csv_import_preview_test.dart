import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/app/l10n/app_ui_localizations.dart';
import 'package:mc00_flash/app/theme/theme_controller.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/csv_exchange/csv_import_analyzer.dart';
import 'package:mc00_flash/features/csv_exchange/csv_import_preview_sheet.dart';
import 'package:mc00_flash/features/csv_exchange/rfc4180_csv_codec.dart';
import 'package:mc00_flash/ui/prism.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/support.dart';

void _setViewportSize(WidgetTester tester, Size logicalSize) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(() {
    LiquidGlassHost.debugLastCapture = null;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

class _InMemoryCommitExchangeService implements CsvExchangeService {
  _InMemoryCommitExchangeService({
    required this.deckRepo,
    required this.codec,
  });

  final InMemoryDeckRepository deckRepo;
  final Rfc4180CsvCodec codec;

  @override
  Future<Uint8List> exportDeckCsv(String deckId) async {
    final cards = await deckRepo.listCardsInDeck(deckId);
    return exportCardsCsv(cards.map((c) => c.id));
  }

  @override
  Future<Uint8List> exportCardsCsv(Iterable<String> cardIds) async {
    final cards = await deckRepo.getCardsByIds(cardIds);
    return codec.encodeCsvRows(<List<String>>[
      kStandardCsvHeaders,
      for (final c in cards)
        <String>[c.id, c.deckId, '', c.front, c.back, c.tagsJson],
    ]);
  }

  @override
  Future<CsvImportCommitResult> commitImportPlan(CsvImportPlan plan) async {
    if (!plan.canCommit) {
      throw StateError('Plan cannot commit');
    }
    final createdDeckIds = <String>[];
    var inserted = 0;
    var updated = 0;
    var skipped = 0;
    String? primaryDeckId;

    Future<String> resolveDeckId(CsvImportItem item) async {
      final resolvedId = item.resolvedDeckId?.trim();
      if (resolvedId != null && resolvedId.isNotEmpty) {
        final existing = await deckRepo.getDeckSummary(resolvedId);
        if (existing != null) {
          return existing.id;
        }
        final created = await deckRepo.createDeck(
          name: item.resolvedDeckName ?? '导入卡组',
          fixedId: resolvedId,
        );
        createdDeckIds.add(created.id);
        return created.id;
      }
      final name =
          item.resolvedDeckName?.trim() ??
          plan.defaultTargetDeck?.deckName.trim() ??
          '导入卡组';
      final summaries = await deckRepo.listDeckSummaries();
      for (final d in summaries) {
        if (d.name == name && !(plan.defaultTargetDeck?.createIfMissing ?? false)) {
          return d.id;
        }
      }
      final created = await deckRepo.createDeck(name: name);
      createdDeckIds.add(created.id);
      return created.id;
    }

    for (final item in plan.items) {
      if (item.isError || item.category == CsvImportCategory.identicalSkip) {
        skipped++;
        continue;
      }
      if (item.category == CsvImportCategory.duplicateFrontSuspect) {
        final res = item.effectiveSuspectResolution(plan.batchSuspectResolution);
        if (res == DuplicateSuspectResolution.skip) {
          skipped++;
          continue;
        }
        final deckId = await resolveDeckId(item);
        primaryDeckId ??= deckId;
        await deckRepo.saveCard(
          SaveCardInput(
            deckId: deckId,
            front: item.front,
            back: item.back,
            tags: item.tags,
          ),
        );
        inserted++;
        continue;
      }
      if (item.category == CsvImportCategory.newCard) {
        final deckId = await resolveDeckId(item);
        primaryDeckId ??= deckId;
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
        continue;
      }
      if (item.category == CsvImportCategory.updateConflict) {
        final res = item.effectiveConflictResolution(
          plan.batchConflictResolution,
        );
        if (res == ConflictResolution.keepLocal) {
          skipped++;
          continue;
        }
        final deckId = await resolveDeckId(item);
        primaryDeckId ??= deckId;
        await deckRepo.saveCard(
          SaveCardInput(
            id: item.cardId,
            deckId: deckId,
            front: item.front,
            back: item.back,
            tags: item.tags,
          ),
        );
        updated++;
      }
    }

    return CsvImportCommitResult(
      createdDeckIds: createdDeckIds,
      insertedCount: inserted,
      updatedCount: updated,
      skippedCount: skipped,
      primaryDeckId: primaryDeckId ?? plan.defaultTargetDeck?.deckId,
    );
  }
}

class _PreviewTestEnv {
  _PreviewTestEnv._({
    required this.prefs,
    required this.clock,
    required this.deckRepo,
    required this.codec,
    required this.analyzer,
    required this.exchangeService,
    required this.launcher,
  });

  static Future<_PreviewTestEnv> create() async {
    SharedPreferences.setMockInitialValues(const <String, Object>{
      ThemeStorageKeys.liquidGlass: 'off',
    });
    final prefs = await SharedPreferences.getInstance();
    final clock = FakeClock(DateTime.utc(2026, 11, 26, 10));
    const codec = Rfc4180CsvCodec();
    final deckRepo = InMemoryDeckRepository(clock: clock);
    final analyzer = DefaultCsvImportAnalyzer(deckRepo);
    final exchangeService = _InMemoryCommitExchangeService(
      deckRepo: deckRepo,
      codec: codec,
    );
    final launcher = RecordingAppFeatureLauncher();
    return _PreviewTestEnv._(
      prefs: prefs,
      clock: clock,
      deckRepo: deckRepo,
      codec: codec,
      analyzer: analyzer,
      exchangeService: exchangeService,
      launcher: launcher,
    );
  }

  final SharedPreferences prefs;
  final FakeClock clock;
  final InMemoryDeckRepository deckRepo;
  final Rfc4180CsvCodec codec;
  final DefaultCsvImportAnalyzer analyzer;
  final _InMemoryCommitExchangeService exchangeService;
  final RecordingAppFeatureLauncher launcher;

  static final ThemeData _testTheme = ThemeData(
    colorScheme: seededColorScheme(
      seedColor: kDefaultSeedColor,
      brightness: Brightness.light,
    ),
    platform: TargetPlatform.windows,
  );

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(clock),
        deckRepositoryProvider.overrideWithValue(deckRepo),
        csvCodecProvider.overrideWithValue(codec),
        csvImportAnalyzerProvider.overrideWithValue(analyzer),
        csvExchangeServiceProvider.overrideWithValue(exchangeService),
        appFeatureLauncherProvider.overrideWithValue(launcher),
      ],
      child: PrismApp(
        title: 'mc00Flash Test',
        debugShowCheckedModeBanner: false,
        theme: _testTheme,
        darkTheme: _testTheme,
        themeMode: ThemeMode.light,
        liquidGlass: null,
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppUiLocalizationsDelegate.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppUiLocalizationsDelegate.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          final size = MediaQuery.sizeOf(context);
          return ViewScope(
            size: size,
            isMobile: size.width < 640,
            child: child ?? const SizedBox.shrink(),
          );
        },
        home: const _PreviewHostPage(),
      ),
    );
  }

  void dispose() {
    deckRepo.dispose();
  }
}

class _PreviewHostPage extends StatelessWidget {
  const _PreviewHostPage();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand();
  }
}

void main() {
  setUp(() {
    LiquidGlassHost.debugLastCapture = null;
  });

  testWidgets(
    'displays GBK fallback & Excel 0012 risk warning and supports manual encoding switching',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 860));
      final env = await _PreviewTestEnv.create();
      addTearDown(env.dispose);

      final deck = await env.deckRepo.createDeck(
        name: '默认测试组',
        fixedId: 'deck-default',
      );

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      const gbkCodec = GbkCodec(allowMalformed: false);
      final gbkBytes = Uint8List.fromList(
        gbkCodec.encode('正面,背面\r\n计算机端口题,0012\r\n'),
      );

      final homeContext = tester.element(find.byType(_PreviewHostPage));
      unawaited(
        showCsvImportPreviewSheet(
          homeContext,
          fileName: 'excel_export.csv',
          bytes: gbkBytes,
          initialDeckId: deck.id,
        ),
      );
      await tester.pumpAndSettle();

      // Verify Excel 0012 leading-zero and encoding risk banner is displayed.
      expect(
        find.byKey(const ValueKey<String>('csv_excel_risk_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Excel'), findsWidgets);
      expect(find.textContaining('0012'), findsWidgets);

      // Verify automatic GBK fallback badge.
      expect(find.text('已按 GBK 编码读取（UTF-8 回退）'), findsOneWidget);
      expect(find.text('背面：0012'), findsOneWidget);

      // Switch to forced UTF-8 -> shows encoding decode error and disables commit.
      await tester.tap(find.text('强制 UTF-8'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('csv_decode_error_card')),
        findsOneWidget,
      );
      final disabledConfirm = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('csv_confirm_import_button')),
      );
      expect(disabledConfirm.onPressed, isNull);

      // Switch to forced GBK -> restores clean preview and enables commit.
      await tester.tap(find.text('强制 GBK'));
      await tester.pumpAndSettle();
      expect(find.text('当前识别：GBK'), findsOneWidget);
      expect(find.text('背面：0012'), findsOneWidget);
      final enabledConfirm = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('csv_confirm_import_button')),
      );
      expect(enabledConfirm.onPressed, isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'nested deck picker & inline deck creator preserve column mapping, category filter, row override, and ScrollController offset 100%',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 860));
      final env = await _PreviewTestEnv.create();
      addTearDown(env.dispose);

      final deckA = await env.deckRepo.createDeck(
        name: '基础词汇组',
        fixedId: 'deck-a',
      );
      final deckB = await env.deckRepo.createDeck(
        name: '进阶阅读组',
        fixedId: 'deck-b',
      );
      await env.deckRepo.saveCard(
        SaveCardInput(
          id: 'c-conflict-1',
          deckId: deckA.id,
          front: '冲突题面 1',
          back: '本地旧答案',
        ),
      );

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      // Build a 16-row CSV with a custom column ('备注列') so scroll view has ample scrollable height.
      final buffer = StringBuffer('card_id,front,back,custom_tag_col\r\n');
      buffer.write('c-conflict-1,冲突题面 1,文件新答案,重点;必考\r\n');
      for (var i = 2; i <= 16; i++) {
        buffer.write(',新卡片题面 #$i,00$i,标签$i\r\n');
      }
      final csvBytes = Uint8List.fromList(utf8.encode(buffer.toString()));

      final homeContext = tester.element(find.byType(_PreviewHostPage));
      unawaited(
        showCsvImportPreviewSheet(
          homeContext,
          fileName: 'batch.csv',
          bytes: csvBytes,
          initialDeckId: deckA.id,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Customize column mapping: map role `tags` to column index 3 (`custom_tag_col`).
      final tagsRoleCard = tester.widget<Card>(
        find.byKey(
          const ValueKey<String>('csv_role_row_tags'),
          skipOffstage: false,
        ),
      );
      tagsRoleCard.onPressed!.call();
      await tester.pumpAndSettle();

      final col3Chip = tester.widget<Chip>(
        find.byKey(
          const ValueKey<String>('csv_role_tags_col_3'),
          skipOffstage: false,
        ),
      );
      col3Chip.onPressed!.call();
      await tester.pumpAndSettle();

      // 2. Toggle per-row override on record #1 (`updateConflict`) to `keepLocal`.
      final keepRow1Chip = tester.widget<Chip>(
        find.byKey(
          const ValueKey<String>('csv_item_conflict_keep_1'),
          skipOffstage: false,
        ),
      );
      keepRow1Chip.onPressed!.call();
      await tester.pumpAndSettle();

      // 3. Activate category filter `newCard` (15 items, still plenty of scroll extent)
      //    wait — first verify keepRow1Chip is selected, then test with filter `newCard`!
      expect(
        tester
            .widget<Chip>(
              find.byKey(
                const ValueKey<String>('csv_item_conflict_keep_1'),
                skipOffstage: false,
              ),
            )
            .selected,
        isTrue,
      );

      final newCardFilterChip = tester.widget<Chip>(
        find.byKey(
          const ValueKey<String>('csv_filter_newCard'),
          skipOffstage: false,
        ),
      );
      newCardFilterChip.onPressed!.call();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Chip>(
              find.byKey(
                const ValueKey<String>('csv_filter_newCard'),
                skipOffstage: false,
              ),
            )
            .selected,
        isTrue,
      );

      // 4. Scroll down to a specific non-zero offset.
      final scrollFinder = find.byKey(
        const ValueKey<String>('csv_preview_scroll_view'),
      );
      final scrollController = tester
          .widget<SingleChildScrollView>(scrollFinder)
          .controller!;
      scrollController.jumpTo(260.0);
      await tester.pump();
      final targetOffset = scrollController.offset;
      expect(targetOffset, greaterThanOrEqualTo(200.0));

      // 5. Push nested target deck picker inside the same NestedPagedSheet and select deckB.
      final targetDeckTile = tester.widget<Card>(
        find.byKey(
          const ValueKey<String>('csv_target_deck_tile'),
          skipOffstage: false,
        ),
      );
      targetDeckTile.onPressed!.call();
      await tester.pumpAndSettle();

      expect(find.byType(CsvTargetDeckPickerSheetPage), findsOneWidget);

      final pickDeckB = tester.widget<Card>(
        find.byKey(
          ValueKey<String>('csv_pick_deck_${deckB.id}'),
          skipOffstage: false,
        ),
      );
      pickDeckB.onPressed!.call();
      await tester.pumpAndSettle();

      // Verify back on CsvImportPreviewSheet with target deck updated AND
      // column mapping, category filter, per-row override, and scroll offset 100% intact!
      expect(find.byType(CsvImportPreviewSheet), findsOneWidget);
      expect(
        find.text('已选卡组：进阶阅读组', skipOffstage: false),
        findsOneWidget,
      );
      expect(scrollController.offset, closeTo(targetOffset, 0.5));
      expect(
        tester
            .widget<Chip>(
              find.byKey(
                const ValueKey<String>('csv_role_tags_col_3'),
                skipOffstage: false,
              ),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<Chip>(
              find.byKey(
                const ValueKey<String>('csv_filter_newCard'),
                skipOffstage: false,
              ),
            )
            .selected,
        isTrue,
      );

      // 6. Push nested picker again and inline-create a new deck without premature DB write.
      final targetDeckTileAgain = tester.widget<Card>(
        find.byKey(
          const ValueKey<String>('csv_target_deck_tile'),
          skipOffstage: false,
        ),
      );
      targetDeckTileAgain.onPressed!.call();
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('csv_create_deck_name_input')),
        '内嵌新建专业组',
      );
      await tester.pump();
      final confirmCreateBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('csv_create_deck_confirm_button')),
      );
      confirmCreateBtn.onPressed!.call();
      await tester.pumpAndSettle();

      expect(
        find.textContaining('将新建卡组：内嵌新建专业组', skipOffstage: false),
        findsOneWidget,
      );
      expect(scrollController.offset, closeTo(targetOffset, 0.5));
      // Before clicking Confirm Import, DB still only has the original 2 decks (cancel-safe).
      expect((await env.deckRepo.listDeckSummaries()).length, 2);

      // Switch filter back to All and verify per-row override on record #1 is STILL preserved!
      tester
          .widget<Chip>(
            find.byKey(
              const ValueKey<String>('csv_filter_all'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Chip>(
              find.byKey(
                const ValueKey<String>('csv_item_conflict_keep_1'),
                skipOffstage: false,
              ),
            )
            .selected,
        isTrue,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'resolves same-name deck conflict, expands diff, acknowledges error lines, commits atomically, and launches deck review',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 860));
      final env = await _PreviewTestEnv.create();
      addTearDown(env.dispose);

      final localDeck = await env.deckRepo.createDeck(
        name: '高数核心',
        fixedId: 'local-math',
      );
      await env.deckRepo.saveCard(
        SaveCardInput(
          id: 'math-1',
          deckId: localDeck.id,
          front: '导数定义',
          back: '旧定义文本',
        ),
      );

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      // CSV includes:
      // Line 2 (Record #1): updateConflict on math-1
      // Line 3 (Record #2): newCard with same deck name '高数核心' but different deck_id 'remote-math'
      // Line 4 (Record #3): validationError (empty back)
      const csv =
          'card_id,deck_id,deck,front,back,tags\r\n'
          'math-1,local-math,高数核心,导数定义,极限差商新定义,"[""微积分""]"\r\n'
          'math-2,remote-math,高数核心,泰勒展开余项,0012,[]\r\n'
          'math-bad,local-math,高数核心,缺少答案题,   ,[]\r\n';

      final homeContext = tester.element(find.byType(_PreviewHostPage));
      unawaited(
        showCsvImportPreviewSheet(
          homeContext,
          fileName: 'math.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
        ),
      );
      await tester.pumpAndSettle();

      // Confirm button is initially blocked by both unresolved same-name deck conflict and error row.
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey<String>('csv_confirm_import_button')),
            )
            .onPressed,
        isNull,
      );

      // Physical line number of the error row (line 4) is displayed.
      expect(
        find.byKey(
          const ValueKey<String>('csv_error_summary_card'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('物理第 4 行', skipOffstage: false),
        findsWidgets,
      );

      // Expand per-row diff on record #1 and verify both Local and File versions show up.
      tester
          .widget<TextButton>(
            find.byKey(
              const ValueKey<String>('csv_item_diff_toggle_1'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey<String>('csv_item_diff_panel_1'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      expect(find.text('背面：旧定义文本', skipOffstage: false), findsOneWidget);

      // Resolve same-name deck conflict -> merge into local deck.
      tester
          .widget<Chip>(
            find.byKey(
              const ValueKey<String>('csv_same_name_merge_remote-math'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();

      // Still blocked until skipErrorItems is explicitly enabled.
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey<String>('csv_confirm_import_button')),
            )
            .onPressed,
        isNull,
      );

      // Enable skipErrorItems switch.
      tester
          .widget<Switch>(
            find.byKey(
              const ValueKey<String>('csv_skip_error_items_switch'),
              skipOffstage: false,
            ),
          )
          .onChanged!
          .call(true);
      await tester.pumpAndSettle();

      final confirmBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('csv_confirm_import_button')),
      );
      expect(confirmBtn.onPressed, isNotNull);

      // Commit import.
      confirmBtn.onPressed!.call();
      await tester.pumpAndSettle();

      // Result summary card is shown with accurate counts (1 inserted, 1 updated, 1 skipped).
      expect(
        find.byKey(const ValueKey<String>('csv_import_result_card')),
        findsOneWidget,
      );
      expect(find.text('1 张'), findsNWidgets(2));
      expect(find.text('1 条'), findsOneWidget);

      // Tap "一键开始复习" -> invokes AppFeatureLauncher.openDeckReview(context, 'local-math').
      final reviewBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('csv_start_review_button')),
      );
      reviewBtn.onPressed!.call();
      await tester.pumpAndSettle();

      expect(env.launcher.openedDeckReviewIds, equals(<String>['local-math']));

      final cardsInLocal = await env.deckRepo.listCardsInDeck('local-math');
      expect(cardsInLocal.length, 2);
      expect(cardsInLocal[0].back, '极限差商新定义');
      expect(cardsInLocal[1].back, '0012');

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'supports toggling headerless mode and remapping front/back columns',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 860));
      final env = await _PreviewTestEnv.create();
      addTearDown(env.dispose);

      final deck = await env.deckRepo.createDeck(
        name: '双列词表',
        fixedId: 'deck-two-col',
      );

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      const headerlessCsv = '0012,状态码答案在首列\r\n0034,第二条记录\r\n';
      final homeContext = tester.element(find.byType(_PreviewHostPage));
      unawaited(
        showCsvImportPreviewSheet(
          homeContext,
          fileName: 'two_col.csv',
          bytes: Uint8List.fromList(utf8.encode(headerlessCsv)),
          initialDeckId: deck.id,
        ),
      );
      await tester.pumpAndSettle();

      // Toggle `hasHeader` off so both rows are imported.
      tester
          .widget<Switch>(
            find.byKey(
              const ValueKey<String>('csv_has_header_switch'),
              skipOffstage: false,
            ),
          )
          .onChanged!
          .call(false);
      await tester.pumpAndSettle();

      expect(find.text('全部 2', skipOffstage: false), findsOneWidget);

      // Swap front -> col 1 and back -> col 0.
      tester
          .widget<Card>(
            find.byKey(
              const ValueKey<String>('csv_role_row_front'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();
      tester
          .widget<Chip>(
            find.byKey(
              const ValueKey<String>('csv_role_front_col_1'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();

      tester
          .widget<Card>(
            find.byKey(
              const ValueKey<String>('csv_role_row_back'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();
      tester
          .widget<Chip>(
            find.byKey(
              const ValueKey<String>('csv_role_back_col_0'),
              skipOffstage: false,
            ),
          )
          .onPressed!
          .call();
      await tester.pumpAndSettle();

      expect(
        find.text('正面：状态码答案在首列', skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('背面：0012', skipOffstage: false), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
