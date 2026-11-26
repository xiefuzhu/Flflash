import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/app/application.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/decks/card_editor_sheet.dart';
import 'package:mc00_flash/features/decks/deck_detail_page.dart';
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

Future<TestAppHarness> _createHarness(WidgetTester tester) async {
  final harness = await TestAppHarness.create(
    initialNow: DateTime(2026, 5, 10, 10, 0),
    initialPrefs: const <String, Object>{
      'mc00.theme.liquid_glass': 'off',
    },
  );
  addTearDown(harness.dispose);
  return harness;
}

Future<void> _pumpDeckDetailHost(
  WidgetTester tester, {
  required TestAppHarness harness,
  required String deckId,
  required String deckName,
  Size viewport = const Size(800, 820),
}) async {
  _setViewportSize(tester, viewport);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        homePageBuilderProvider.overrideWithValue(
          (_) => DeckDetailPage(deckId: deckId, initialDeckName: deckName),
        ),
      ],
      child: const Application(platformOverride: TargetPlatform.windows),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    LiquidGlassHost.debugLastCapture = null;
  });

  testWidgets(
    'creates and edits cards preserving multiline text, commas, quotes, leading zero 0012, and card_id',
    (tester) async {
      final harness = await _createHarness(tester);
      final deck = await harness.deckRepo.createDeck(name: '网络协议精要');
      await _pumpDeckDetailHost(
        tester,
        harness: harness,
        deckId: deck.id,
        deckName: deck.name,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_new_card_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);

      const rawFront = '第一行题干：TCP 报文标识\n第二行补充, "引号字段", 逗号测试';
      const rawBack = '0012';

      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        rawFront,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        rawBack,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_tag_input')),
        '高频考点',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_add_tag_button')),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_save_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CardEditorSheet), findsNothing);

      final createdList = await harness.deckRepo.listCardsInDeck(deck.id);
      expect(createdList, hasLength(1));
      final createdCard = createdList.single;
      expect(createdCard.front, equals(rawFront));
      expect(createdCard.back, equals('0012'));
      expect(createdCard.tags, equals(const <String>['高频考点']));

      // Open existing card in edit mode and verify card_id is preserved.
      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${createdCard.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);

      const editedBack = '0012\n补充说明, "保留引号"';
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        editedBack,
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_save_button')),
      );
      await tester.pumpAndSettle();

      final updatedList = await harness.deckRepo.listCardsInDeck(deck.id);
      expect(updatedList, hasLength(1));
      expect(updatedList.single.id, equals(createdCard.id));
      expect(updatedList.single.front, equals(rawFront));
      expect(updatedList.single.back, equals(editedBack));
      expect(updatedList.single.tags, equals(const <String>['高频考点']));
    },
  );

  testWidgets(
    'intercepts unsaved edits across close button, PopScope/Esc, and SheetDismissScope without polluting DB',
    (tester) async {
      final harness = await _createHarness(tester);
      final deck = await harness.deckRepo.createDeck(name: '操作系统');
      final original = await harness.deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: '原始正面',
          back: '0012',
          tags: const <String>['基础'],
        ),
      );

      await _pumpDeckDetailHost(
        tester,
        harness: harness,
        deckId: deck.id,
        deckName: deck.name,
      );

      await tester.tap(
        find.byKey(ValueKey<String>('deck_card_item_${original.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        '未保存的新修改内容',
      );
      await tester.pump();

      // Trigger Path 1: Close button -> choose "继续编辑" -> inputs stay intact.
      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_close_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存修改？'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_keep_editing')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_front_input')),
            )
            .controller
            ?.text,
        equals('未保存的新修改内容'),
      );

      // Trigger Path 2a: System route pop (PopScope / PopGuard) -> keep editing.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存修改？'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_keep_editing')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);

      // Trigger Path 2b: Escape key while editing -> keep editing.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存修改？'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_keep_editing')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorSheet), findsOneWidget);

      // Trigger Path 3: SheetDismissScope handler (barrier / drag dismiss) ->
      // first keep editing, then confirm discard and verify DB is unpolluted.
      final editorContext = tester.element(find.byType(CardEditorSheet));
      final dismissScope = SheetDismissScope.of(editorContext);
      expect(dismissScope?.value, isNotNull);

      final firstDismissFuture = dismissScope!.value!.call();
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存修改？'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_keep_editing')),
      );
      await tester.pumpAndSettle();
      await firstDismissFuture;
      expect(find.byType(CardEditorSheet), findsOneWidget);

      final secondDismissFuture = dismissScope.value!.call();
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存修改？'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('discard_dialog_confirm_discard')),
      );
      await tester.pumpAndSettle();
      await secondDismissFuture;

      expect(find.byType(CardEditorSheet), findsNothing);

      final stored = await harness.deckRepo.getCardById(original.id);
      expect(stored, isNotNull);
      expect(stored!.front, equals('原始正面'));
      expect(stored.back, equals('0012'));
    },
  );

  testWidgets(
    'preserves user input and displays BannerHost error when saveCard throws',
    (tester) async {
      final harness = await _createHarness(tester);
      final deck = await harness.deckRepo.createDeck(name: '异常恢复验证');
      await _pumpDeckDetailHost(
        tester,
        harness: harness,
        deckId: deck.id,
        deckName: deck.name,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_new_card_button')),
      );
      await tester.pumpAndSettle();

      harness.deckRepo.nextSaveError = Exception('模拟数据库写入异常');

      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        '异常时不丢失的正面\n第二行',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        '0012',
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_save_button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(CardEditorSheet), findsOneWidget);
      expect(find.textContaining('模拟数据库写入异常'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_front_input')),
            )
            .controller
            ?.text,
        equals('异常时不丢失的正面\n第二行'),
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_back_input')),
            )
            .controller
            ?.text,
        equals('0012'),
      );

      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'supports Save & New button, Ctrl+Enter, and Ctrl+S shortcuts while returning focus to front field',
    (tester) async {
      final harness = await _createHarness(tester);
      final deck = await harness.deckRepo.createDeck(name: '连续键盘制卡');
      await _pumpDeckDetailHost(
        tester,
        harness: harness,
        deckId: deck.id,
        deckName: deck.name,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_new_card_button')),
      );
      await tester.pumpAndSettle();

      // Card 1 via Ctrl + Enter shortcut while focused in back field.
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        '第一张问题',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        '0001',
      );
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final frontFieldAfterCtrlEnter = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
      );
      expect(frontFieldAfterCtrlEnter.controller?.text, isEmpty);
      expect(frontFieldAfterCtrlEnter.focusNode?.hasFocus, isTrue);

      // Card 2 via "保存并新建" button -> also returns focus to front input.
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        '第二张问题',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        '0002',
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_save_and_new_button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final frontFieldAfterButton = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
      );
      expect(frontFieldAfterButton.controller?.text, isEmpty);
      expect(frontFieldAfterButton.focusNode?.hasFocus, isTrue);

      // Card 3 via Ctrl + S shortcut -> saves and closes the editor sheet.
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        '第三张问题',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        '0003',
      );
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byType(CardEditorSheet), findsNothing);

      final savedCards = await harness.deckRepo.listCardsInDeck(deck.id);
      expect(savedCards, hasLength(3));
      expect(
        savedCards.map((c) => c.back).toList(),
        equals(const <String>['0001', '0002', '0003']),
      );

      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets(
    'pushes nested deck picker page inside editor and preserves multiline inputs after popping back',
    (tester) async {
      final harness = await _createHarness(tester);
      final deckA = await harness.deckRepo.createDeck(name: '初始卡组 A');
      final deckB = await harness.deckRepo.createDeck(name: '目标卡组 B');

      await _pumpDeckDetailHost(
        tester,
        harness: harness,
        deckId: deckA.id,
        deckName: deckA.name,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('deck_detail_new_card_button')),
      );
      await tester.pumpAndSettle();

      const multilineFront = '跨卡组归属问题第一行\n跨卡组归属问题第二行';
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_front_input')),
        multilineFront,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('card_editor_back_input')),
        '0012',
      );
      await tester.pump();

      final deckTile = tester.widget<Card>(
        find.byKey(const ValueKey<String>('card_editor_deck_tile')),
      );
      deckTile.onPressed!.call();
      await tester.pumpAndSettle();

      expect(find.byType(DeckPickerSheetPage), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey<String>('deck_picker_item_${deckB.id}')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CardEditorSheet), findsOneWidget);
      expect(find.text('目标卡组 B'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_front_input')),
            )
            .controller
            ?.text,
        equals(multilineFront),
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('card_editor_back_input')),
            )
            .controller
            ?.text,
        equals('0012'),
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('card_editor_save_button')),
      );
      await tester.pumpAndSettle();

      expect(await harness.deckRepo.listCardsInDeck(deckA.id), isEmpty);
      final cardsInB = await harness.deckRepo.listCardsInDeck(deckB.id);
      expect(cardsInB, hasLength(1));
      expect(cardsInB.single.front, equals(multilineFront));
      expect(cardsInB.single.back, equals('0012'));
    },
  );
}
