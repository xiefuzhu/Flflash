import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/application.dart';
import 'app/window/desktop_window_manager.dart';
import 'core/contracts/contracts.dart';
import 'core/models/models.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sharedPreferences = await SharedPreferences.getInstance();
  await DesktopWindowManager.instance.initialize(sharedPreferences);

  final scene = Platform.environment['MC00_CAPTURE_SCENE'];
  if (scene == null || scene.isEmpty) {
    runApp(
      ProviderScope(
        overrides: buildAppProviderOverrides(
          sharedPreferences: sharedPreferences,
        ),
        child: const Application(),
      ),
    );
    return;
  }

  final navKey = GlobalKey<NavigatorState>();
  final container = ProviderContainer(
    overrides: buildAppProviderOverrides(
      sharedPreferences: sharedPreferences,
    ),
  );

  if (scene == 'settings') {
    await container.read(aiSettingsStoreProvider).saveSettings(
      baseUrl: 'http://192.168.1.88:11434/v1',
      model: 'qwen2.5:14b',
      apiKey: 'sk-demo-masked-key',
      updateApiKey: true,
    );
  } else if (scene == 'ai_quiz') {
    await container.read(aiSettingsStoreProvider).clearApiKey();
    await container.read(aiSettingsStoreProvider).saveSettings(
      baseUrl: 'https://api.openai.com/v1',
      model: '',
    );
  } else if (scene == 'review_revealed') {
    final active = await container.read(reviewRepositoryProvider).getActiveSession();
    if (active != null) {
      await container.read(reviewRepositoryProvider).markCurrentCardRevealed(
        active.sessionId,
      );
    }
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: Application(navigatorKey: navKey),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final ctx = navKey.currentContext;
    if (ctx == null || !ctx.mounted) {
      return;
    }
    final launcher = container.read(appFeatureLauncherProvider);
    switch (scene) {
      case 'review_front':
      case 'review_revealed':
        unawaited(launcher.resumeActiveReview(ctx));
      case 'settings':
        container.read(homeTabIndexProvider.notifier).select(2);
      case 'csv_preview':
        final decks = await container.read(deckRepositoryProvider).listDeckSummaries();
        final deckId = decks.isNotEmpty ? decks.first.id : null;
        final cards = deckId != null
            ? await container.read(deckRepositoryProvider).listCardsInDeck(deckId)
            : const <Flashcard>[];
        final firstId = cards.isNotEmpty ? cards.first.id : '';
        final rows = <String>[
          'deck_name,card_id,front,back,tags',
          '计算机核心验收卡组,$firstId,端口编号前导零测试题（外部修订）,0012,计算机网络;前导零',
          '计算机核心验收卡组,,新增闪卡：B+ 树聚簇索引叶子节点特点,叶子节点包含完整数据记录且按主键双向链表连接,数据库;索引',
          '计算机核心验收卡组,,"TCP 三次握手：\n1. SYN, seq=x\n2. SYN+ACK, ack=x+1","客户端回复 ACK, ack=y+1，连接建立",TCP;多行',
        ];
        final csvBytes = Uint8List.fromList(
          utf8.encode('\ufeff${rows.join('\r\n')}\r\n'),
        );
        unawaited(
          launcher.openCsvImportFlow(
            ctx,
            defaultDeckId: deckId,
            preloadedFile: PickedCsvFile(
              fileName: 'cross_device_sync.csv',
              bytes: csvBytes,
            ),
          ),
        );
      case 'ai_quiz':
        final decks = await container.read(deckRepositoryProvider).listDeckSummaries();
        unawaited(
          launcher.openAiQuiz(
            ctx,
            deckId: decks.isNotEmpty ? decks.first.id : null,
          ),
        );
    }
  });
}
