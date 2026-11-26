import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/app/application.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/decks/card_editor_sheet.dart';
import 'package:mc00_flash/features/decks/deck_detail_page.dart';
import 'package:mc00_flash/features/decks/decks_page.dart';
import 'package:mc00_flash/features/home/home_page.dart';
import 'package:mc00_flash/ui/home_shell.dart';
import 'package:mc00_flash/ui/prism.dart';

import '../support/in_memory_fakes.dart';

void _setViewportSize(WidgetTester tester, Size logicalSize) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(() {
    LiquidGlassHost.debugLastCapture = null;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<TestAppHarness> _createHarness() async {
  final harness = await TestAppHarness.create(
    initialNow: DateTime(2026, 5, 10, 10, 0),
    initialPrefs: const <String, Object>{
      'mc00.theme.liquid_glass': 'off',
    },
  );
  addTearDown(harness.dispose);
  return harness;
}

void main() {
  setUp(() {
    LiquidGlassHost.debugLastCapture = null;
  });

  testWidgets(
    'filters cards in real time by SearchField keyword and tag Chips',
    (tester) async {
      final harness = await _createHarness();
      final deck = await harness.deckRepo.createDeck(name: '计算机网络');
      final tcpCard = await harness.deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: 'TCP 三次握手序列号机制',
          back: 'SYN 与 ACK 确认',
          tags: const <String>['传输层', '高频'],
        ),
      );
      final udpCard = await harness.deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: 'UDP 首部固定字节数',
          back: '0008',
          tags: const <String>['传输层', '轻量'],
        ),
      );
      final dnsCard = await harness.deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: 'DNS 递归与迭代查询',
          back: '53 端口域名解析',
          tags: const <String>['应用层'],
        ),
      );

      _setViewportSize(tester, const Size(820, 860));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...harness.overrides,
            homePageBuilderProvider.overrideWithValue(
              (_) => DeckDetailPage(
                deckId: deck.id,
                initialDeckName: deck.name,
              ),
            ),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey<String>('deck_card_item_${tcpCard.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${udpCard.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${dnsCard.id}')),
        findsOneWidget,
      );

      // 1. SearchField keyword filtering (matches back leading-zero text '0008').
      await tester.enterText(
        find.byKey(const ValueKey<String>('deck_detail_search_field')),
        '0008',
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey<String>('deck_card_item_${udpCard.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${tcpCard.id}')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${dnsCard.id}')),
        findsNothing,
      );

      // Clear search query.
      await tester.enterText(
        find.byKey(const ValueKey<String>('deck_detail_search_field')),
        '',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${tcpCard.id}')),
        findsOneWidget,
      );

      // 2. Tag Chip filtering.
      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_tag_filter_应用层')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${dnsCard.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${tcpCard.id}')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${udpCard.id}')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_tag_filter_传输层')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${tcpCard.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${udpCard.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${dnsCard.id}')),
        findsNothing,
      );

      // Reset via "全部" chip.
      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_tag_filter_all')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('deck_card_item_${dnsCard.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'executes multi-select batch move and batch delete strictly on selected cards while keeping unselected cards intact',
    (tester) async {
      final harness = await _createHarness();
      final sourceDeck = await harness.deckRepo.createDeck(name: '源卡组');
      final targetDeck = await harness.deckRepo.createDeck(name: '归档目标卡组');

      final card1 = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: sourceDeck.id, front: '卡片 1', back: 'A1'),
      );
      final card2 = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: sourceDeck.id, front: '卡片 2', back: 'A2'),
      );
      final card3 = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: sourceDeck.id, front: '卡片 3', back: 'A3'),
      );
      final card4 = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: sourceDeck.id, front: '卡片 4', back: 'A4'),
      );

      _setViewportSize(tester, const Size(860, 860));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...harness.overrides,
            homePageBuilderProvider.overrideWithValue(
              (_) => DeckDetailPage(
                deckId: sourceDeck.id,
                initialDeckName: sourceDeck.name,
              ),
            ),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      // Enter multi-selection mode.
      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_toggle_select_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FloatingFootBar), findsOneWidget);

      // Select ONLY card1 and card3; leave card2 and card4 unselected.
      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${card1.id}')),
      );
      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${card3.id}')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey<String>('card_selected_badge_${card1.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('card_unselected_badge_${card2.id}')),
        findsOneWidget,
      );

      // Batch move selected (card1 & card3) to targetDeck.
      await tester.tap(
        find.byKey(const ValueKey<String>('footbar_move_cards_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('deck_picker_item_${targetDeck.id}')),
      );
      await tester.pumpAndSettle();

      final remainingAfterMove = await harness.deckRepo.listCardsInDeck(
        sourceDeck.id,
      );
      final movedInTarget = await harness.deckRepo.listCardsInDeck(
        targetDeck.id,
      );
      expect(
        remainingAfterMove.map((c) => c.id).toSet(),
        equals(<String>{card2.id, card4.id}),
      );
      expect(
        movedInTarget.map((c) => c.id).toSet(),
        equals(<String>{card1.id, card3.id}),
      );

      // Re-enter selection mode, select ONLY card2, and batch delete it;
      // verify card4 remains completely untouched.
      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_toggle_select_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${card2.id}')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('footbar_delete_cards_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('delete_cards_confirm_button')),
      );
      await tester.pumpAndSettle();

      final remainingAfterDelete = await harness.deckRepo.listCardsInDeck(
        sourceDeck.id,
      );
      expect(remainingAfterDelete, hasLength(1));
      expect(remainingAfterDelete.single.id, equals(card4.id));
      expect(remainingAfterDelete.single.front, equals('卡片 4'));
      expect(await harness.deckRepo.listCardsInDeck(targetDeck.id), hasLength(2));

      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets(
    'switches between narrow (<1024, 600x800) sheet editing and wide (>=1024, 1280x800) split-pane editing with dirty guard',
    (tester) async {
      final harness = await _createHarness();
      final deck = await harness.deckRepo.createDeck(name: '响应式布局测试组');
      final cardA = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: deck.id, front: '卡片 A 正面', back: '0010'),
      );
      final cardB = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: deck.id, front: '卡片 B 正面', back: '0020'),
      );

      // 1. Narrow viewport (600x800 < 1024): single-column list + modal/page sheet editor.
      _setViewportSize(tester, const Size(600, 800));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...harness.overrides,
            homePageBuilderProvider.overrideWithValue(
              (_) => const HomePage(),
            ),
            decksPageBuilderProvider.overrideWithValue(
              (_) => const DecksPage(),
            ),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(ValueKey<String>('home_deck_manage_${deck.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DeckDetailPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('card_editor_embedded_pane')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${cardA.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_close_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsNothing);

      // 2. Resize to wide viewport (1280x800 >= 1024): permanent side-by-side split pane.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('card_editor_embedded_pane')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${cardA.id}')),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_front_input')),
            )
            .controller
            ?.text,
        equals('卡片 A 正面'),
      );

      // Make unsaved change on cardA, then click cardB -> intercepts before switching!
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        '卡片 A 未保存草稿',
      );
      await tester.pump();

      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${cardB.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存修改？'), findsOneWidget);

      // Choose "继续编辑" -> stays on cardA draft.
      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_keep_editing')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_front_input')),
            )
            .controller
            ?.text,
        equals('卡片 A 未保存草稿'),
      );

      // Click cardB again and confirm discard -> switches to cardB cleanly.
      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${cardB.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_confirm_discard')),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_front_input')),
            )
            .controller
            ?.text,
        equals('卡片 B 正面'),
      );
      expect(
        (await harness.deckRepo.getCardById(cardA.id))!.front,
        equals('卡片 A 正面'),
      );
    },
  );

  testWidgets(
    'renders empty-library onboarding on HomePage and preserves deck_id on DecksPage rename',
    (tester) async {
      final harness = await _createHarness();
      _setViewportSize(tester, const Size(1100, 820));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...harness.overrides,
            homePageBuilderProvider.overrideWithValue(
              (_) => const HomePage(),
            ),
            decksPageBuilderProvider.overrideWithValue(
              (_) => const DecksPage(),
            ),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey<String>('home_onboarding_create_deck_button'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey<String>('home_onboarding_import_csv_button'),
        ),
        findsOneWidget,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      container.read(homeTabIndexProvider.notifier).select(1);
      await tester.pumpAndSettle();

      final created = await harness.deckRepo.createDeck(
        name: '原始卡组名',
        description: '初始简介',
      );
      await tester.pumpAndSettle();

      expect(find.text('原始卡组名'), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_menu_${created.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('重命名卡组'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('deck_form_name_input')),
        '重命名后卡组',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('deck_form_submit_button')),
      );
      await tester.pumpAndSettle();

      final summaries = await harness.deckRepo.listDeckSummaries();
      expect(summaries, hasLength(1));
      expect(summaries.single.id, equals(created.id));
      expect(summaries.single.name, equals('重命名后卡组'));

      await tester.pump(const Duration(seconds: 4));
    },
  );
}
