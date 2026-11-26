import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mc00_flash/app/application.dart';
import 'package:mc00_flash/app/l10n/app_ui_localizations.dart';
import 'package:mc00_flash/app/theme/theme_controller.dart';
import 'package:mc00_flash/app/window/window_header_shell.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/ai_quiz/ai_quiz_page.dart';
import 'package:mc00_flash/features/ai_quiz/ai_quiz_service.dart';
import 'package:mc00_flash/features/ai_quiz/ai_settings_controller.dart';
import 'package:mc00_flash/features/ai_quiz/ai_settings_section.dart';
import 'package:mc00_flash/features/ai_quiz/openai_compatible_client.dart';
import 'package:mc00_flash/features/decks/deck_repository.dart';
import 'package:mc00_flash/ui/home_shell.dart';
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

class _TestQuizHost extends ConsumerWidget {
  const _TestQuizHost({
    required this.home,
  });

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final themeController = ref.read(themeControllerProvider.notifier);

    return PrismApp(
      title: 'mc00Flash Test',
      debugShowCheckedModeBanner: false,
      theme: themeController.lightTheme(platform: TargetPlatform.windows),
      darkTheme: themeController.darkTheme(platform: TargetPlatform.windows),
      themeMode: themeState.themeMode,
      liquidGlass: null,
      bannerTopInset: bannerBarClearance,
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppUiLocalizationsDelegate.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppUiLocalizationsDelegate.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return WindowHeaderShell(
          platformOverride: TargetPlatform.windows,
          child: KeyboardInsetHold(
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: home,
    );
  }
}

class _ControllableAiQuizService implements AiQuizService {
  ({
    String? baseUrlOverride,
    String? modelOverride,
    String? apiKeyOverride,
    AiCancellationToken? cancelToken,
  })? lastTestCall;

  final List<({
    List<Flashcard> cards,
    int questionCount,
    AiCancellationToken? cancelToken,
  })> generateCalls = <({
    List<Flashcard> cards,
    int questionCount,
    AiCancellationToken? cancelToken,
  })>[];

  Completer<void>? pendingTestCompleter;
  Completer<QuizGenerationResult>? pendingGenerateCompleter;
  AiQuizException? nextTestError;
  AiQuizException? nextGenerateError;
  QuizGenerationResult? nextGenerateResult;

  @override
  Future<void> testConnection({
    String? baseUrlOverride,
    String? modelOverride,
    String? apiKeyOverride,
    AiCancellationToken? cancelToken,
  }) async {
    lastTestCall = (
      baseUrlOverride: baseUrlOverride,
      modelOverride: modelOverride,
      apiKeyOverride: apiKeyOverride,
      cancelToken: cancelToken,
    );
    final completer = pendingTestCompleter;
    if (completer != null) {
      await Future.any<void>(<Future<void>>[
        completer.future,
        if (cancelToken != null) cancelToken.onCancel,
      ]);
    }
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消连接测试',
      );
    }
    if (nextTestError != null) {
      throw nextTestError!;
    }
  }

  @override
  Future<QuizGenerationResult> generateQuiz({
    required List<Flashcard> cards,
    required int questionCount,
    AiCancellationToken? cancelToken,
  }) async {
    generateCalls.add((
      cards: List<Flashcard>.unmodifiable(cards),
      questionCount: questionCount,
      cancelToken: cancelToken,
    ));
    final completer = pendingGenerateCompleter;
    if (completer != null) {
      return Future.any<QuizGenerationResult>(<Future<QuizGenerationResult>>[
        completer.future,
        if (cancelToken != null)
          cancelToken.onCancel.then<QuizGenerationResult>(
            (_) => throw const AiQuizException(
              kind: AiQuizErrorKind.cancelled,
              userMessage: '已取消出题请求',
            ),
          ),
      ]);
    }
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消出题请求',
      );
    }
    if (nextGenerateError != null) {
      throw nextGenerateError!;
    }
    if (nextGenerateResult != null) {
      return nextGenerateResult!;
    }
    return QuizGenerationResult(
      questions: cards
          .take(questionCount)
          .map(
            (c) => QuizQuestion(
              cardId: c.id,
              question: '问题：${c.front}',
              options: <String>[c.back, '错误项 1', '错误项 2', '错误项 3'],
              answerIndex: 0,
              explanation: '原卡答案：${c.back}',
            ),
          )
          .toList(),
      requestedCount: questionCount,
    );
  }
}

http.Response _mockOpenAiChatResponse(String contentJson) {
  final payload = jsonEncode(<String, Object>{
    'id': 'chatcmpl-widget-test',
    'object': 'chat.completion',
    'choices': <Map<String, Object>>[
      <String, Object>{
        'index': 0,
        'message': <String, String>{
          'role': 'assistant',
          'content': contentJson,
        },
        'finish_reason': 'stop',
      },
    ],
  });
  return http.Response.bytes(
    utf8.encode(payload),
    200,
    headers: const <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
  );
}

Widget _mountWithOverrides({
  required List<Override> overrides,
  required Widget home,
}) {
  return ProviderScope(
    overrides: overrides,
    child: _TestQuizHost(home: home),
  );
}

void main() {
  setUp(() {
    LiquidGlassHost.debugLastCapture = null;
  });

  testWidgets(
    'AiSettingsSection mounts in SettingsPage, warns on remote http://, toggles password mask, saves and clears API key',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 960));
      final harness = await TestAppHarness.create();
      addTearDown(harness.dispose);
      await harness.prefs.setString(ThemeStorageKeys.liquidGlass, 'off');

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            ...harness.overrides,
            aiSettingsSectionBuilderProvider.overrideWithValue(
              (_) => const AiSettingsSection(),
            ),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      final shellContext = tester.element(find.byType(HomeShell));
      ProviderScope.containerOf(
        shellContext,
      ).read(homeTabIndexProvider.notifier).select(2);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('ai_settings_section_root')),
        findsOneWidget,
      );
      expect(find.text('待配置'), findsOneWidget);

      // Default https://api.openai.com/v1 should NOT show cleartext warning.
      final warningFinder = find.byKey(
        const ValueKey<String>('ai_settings_cleartext_http_warning'),
      );
      expect(warningFinder, findsNothing);

      final baseUrlFinder = find.byKey(
        const ValueKey<String>('ai_settings_base_url_input'),
      );
      await tester.ensureVisible(baseUrlFinder);

      // Loopback http:// hosts must NOT trigger cleartext warning.
      for (final loopbackUrl in const <String>[
        'http://localhost:11434/v1',
        'http://127.0.0.1:11434/v1',
        'http://[::1]:11434/v1',
      ]) {
        await tester.enterText(baseUrlFinder, loopbackUrl);
        await tester.pump();
        expect(
          warningFinder,
          findsNothing,
          reason: 'Loopback URL $loopbackUrl should not show cleartext warning',
        );
      }

      // Non-loopback http:// host must immediately display cleartext warning.
      await tester.enterText(baseUrlFinder, 'http://192.168.1.88:11434/v1');
      await tester.pump();
      expect(warningFinder, findsOneWidget);
      expect(find.textContaining('明文传输'), findsOneWidget);
      expect(find.textContaining('仅建议在可信局域网使用'), findsOneWidget);

      // Switch back to HTTPS and verify warning disappears.
      await tester.enterText(baseUrlFinder, 'https://api.example.com/v1');
      await tester.pump();
      expect(warningFinder, findsNothing);

      // API key field defaults to obscured and toggles visibility.
      final apiKeyFinder = find.byKey(
        const ValueKey<String>('ai_settings_api_key_input'),
      );
      expect(tester.widget<TextField>(apiKeyFinder).obscureText, isTrue);

      const testKey = 'mock_key_alpha_901';
      await tester.enterText(apiKeyFinder, testKey);
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyFinder).obscureText, isTrue);

      final toggleVisFinder = find.byKey(
        const ValueKey<String>('ai_settings_toggle_api_key_visibility'),
      );
      await tester.ensureVisible(toggleVisFinder);
      await tester.tap(toggleVisFinder);
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyFinder).obscureText, isFalse);

      await tester.tap(toggleVisFinder);
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyFinder).obscureText, isTrue);

      // Fill model and save settings.
      final modelFinder = find.byKey(
        const ValueKey<String>('ai_settings_model_input'),
      );
      await tester.enterText(modelFinder, 'deepseek-chat');
      await tester.pump();

      final saveBtnFinder = find.byKey(
        const ValueKey<String>('ai_settings_save_button'),
      );
      await tester.ensureVisible(saveBtnFinder);
      await tester.tap(saveBtnFinder);
      await tester.pumpAndSettle();

      final savedSettings = await harness.aiSettings.loadSettings();
      expect(savedSettings.baseUrl, 'https://api.example.com/v1');
      expect(savedSettings.model, 'deepseek-chat');
      expect(savedSettings.hasApiKey, isTrue);
      expect(savedSettings.isConfigured, isTrue);
      expect(await harness.aiSettings.readApiKey(), testKey);
      expect(find.text('已配置'), findsOneWidget);
      expect(find.text('已保存密钥'), findsOneWidget);

      // Clear saved API key while keeping Base URL + Model configured.
      final clearKeyFinder = find.byKey(
        const ValueKey<String>('ai_settings_clear_api_key_button'),
      );
      await tester.ensureVisible(clearKeyFinder);
      await tester.tap(clearKeyFinder);
      await tester.pumpAndSettle();

      final afterClear = await harness.aiSettings.loadSettings();
      expect(afterClear.hasApiKey, isFalse);
      expect(afterClear.isConfigured, isTrue);
      expect(await harness.aiSettings.readApiKey(), isNull);
      expect(find.text('未保存密钥'), findsOneWidget);

      // Advance banner auto-dismiss timer cleanly.
      await tester.pump(const Duration(seconds: 7));
    },
  );

  testWidgets(
    'AiSettingsSection tests connection with draft values, supports cancellation, and redacts API key from errors',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 900));
      final harness = await TestAppHarness.create();
      addTearDown(harness.dispose);
      final quizService = _ControllableAiQuizService();

      await tester.pumpWidget(
        _mountWithOverrides(
          overrides: harness.overrides,
          home: ProviderScope(
            overrides: <Override>[
              aiQuizServiceProvider.overrideWithValue(quizService),
            ],
            child: const Center(
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: AiSettingsSection(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const draftSecret = 'draft_secret_token_never_echo_42';
      await tester.enterText(
        find.byKey(const ValueKey<String>('ai_settings_base_url_input')),
        'https://probe.example.com/v1',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('ai_settings_model_input')),
        'qwen2.5-coder',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('ai_settings_api_key_input')),
        draftSecret,
      );
      await tester.pump();

      // 1. Start in-flight connection probe and cancel it.
      quizService.pendingTestCompleter = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_settings_test_button')),
      );
      await tester.pump();

      expect(quizService.lastTestCall?.baseUrlOverride, 'https://probe.example.com/v1');
      expect(quizService.lastTestCall?.modelOverride, 'qwen2.5-coder');
      expect(quizService.lastTestCall?.apiKeyOverride, draftSecret);
      final firstToken = quizService.lastTestCall!.cancelToken!;
      expect(firstToken.isCancelled, isFalse);

      final cancelTestBtn = find.byKey(
        const ValueKey<String>('ai_settings_cancel_test_button'),
      );
      expect(cancelTestBtn, findsOneWidget);
      await tester.tap(cancelTestBtn);
      await tester.pumpAndSettle();

      expect(firstToken.isCancelled, isTrue);
      expect(find.textContaining('已取消连接测试'), findsWidgets);

      // 2. Successful connection test shows Chinese BannerHost & inline status.
      quizService.pendingTestCompleter = null;
      quizService.nextTestError = null;
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_settings_test_button')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('连接测试成功'), findsWidgets);

      // 3. Failing connection test never echoes draft or stored API key.
      quizService.nextTestError = const AiQuizException(
        kind: AiQuizErrorKind.unauthorized401,
        userMessage: '密钥校验失败：draft_secret_token_never_echo_42 无权限',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_settings_test_button')),
      );
      await tester.pumpAndSettle();

      // Clear input controller focus/text so we inspect rendered status & banners.
      await tester.enterText(
        find.byKey(const ValueKey<String>('ai_settings_api_key_input')),
        '',
      );
      await tester.pump();

      expect(find.textContaining('密钥校验失败'), findsWidgets);
      expect(find.textContaining(draftSecret), findsNothing);

      await tester.pump(const Duration(seconds: 7));
    },
  );

  testWidgets(
    'AiQuizPage shows unconfigured guide, sends zero requests, switches to Settings tab, and pops pushed route',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 820));
      final harness = await TestAppHarness.create();
      addTearDown(harness.dispose);

      final deck = await harness.deckRepo.createDeck(name: '计算机网络');
      await harness.deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: 'TCP 三次握手目的',
          back: '同步双方序列号并确认收发能力',
        ),
      );

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: harness.overrides,
          child: Application(
            navigatorKey: navKey,
            platformOverride: TargetPlatform.windows,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Push AiQuizPage onto navigation stack while AI is unconfigured.
      final homeContext = tester.element(find.byType(HomeShell));
      unawaited(
        BaseNavigator.push<void>(
          homeContext,
          AiQuizPage(deckId: deck.id),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('ai_quiz_unconfigured_card')),
        findsOneWidget,
      );
      expect(harness.aiQuiz.generateCallCount, 0);

      final goSettingsBtn = find.byKey(
        const ValueKey<String>('ai_quiz_go_settings_button'),
      );
      expect(goSettingsBtn, findsOneWidget);
      await tester.tap(goSettingsBtn);
      await tester.pumpAndSettle();

      expect(harness.launcher.switchedTabs, equals(<int>[2]));
      expect(find.byType(AiQuizPage), findsNothing);
    },
  );

  testWidgets(
    'AiQuizPage prompts outbound privacy confirmation only once and aborts when cancelled',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 860));
      final harness = await TestAppHarness.create();
      addTearDown(harness.dispose);

      await harness.aiSettings.saveSettings(
        baseUrl: 'https://llm.privacy-check.example/v1',
        model: 'gpt-4o-mini',
      );
      final deck = await harness.deckRepo.createDeck(name: '操作系统');
      await harness.deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: '死锁四个必要条件',
          back: '互斥、占有且等待、不可抢占、循环等待',
        ),
      );

      await tester.pumpWidget(
        _mountWithOverrides(
          overrides: harness.overrides,
          home: AiQuizPage(deckId: deck.id),
        ),
      );
      await tester.pumpAndSettle();

      // 1. First click -> shows privacy dialog; Cancel -> sends nothing.
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_start_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('ai_quiz_privacy_dialog')),
        findsOneWidget,
      );
      expect(
        find.textContaining('https://llm.privacy-check.example/v1'),
        findsWidgets,
      );
      expect(find.textContaining('40'), findsWidgets);

      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_privacy_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(harness.aiQuiz.generateCallCount, 0);
      expect((await harness.aiSettings.loadSettings()).privacyConfirmed, isFalse);

      // 2. Click again -> Confirm -> persists privacyConfirmed=true & generates quiz.
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_start_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_privacy_confirm_button')),
      );
      await tester.pumpAndSettle();

      expect((await harness.aiSettings.loadSettings()).privacyConfirmed, isTrue);
      expect(harness.aiQuiz.generateCallCount, 1);
      expect(
        find.byKey(const ValueKey<String>('ai_quiz_answering_view')),
        findsOneWidget,
      );

      // Finish the 1-question quiz and click Regenerate -> NO privacy dialog!
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_option_0')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_next_button')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_regenerate_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('ai_quiz_privacy_dialog')),
        findsNothing,
      );
      expect(harness.aiQuiz.generateCallCount, 2);
    },
  );

  testWidgets(
    'AiQuizPage supports 5/10/20 count selection, partial count notice, manual cancel, and dispose cancellation',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 860));
      final harness = await TestAppHarness.create();
      addTearDown(harness.dispose);
      final quizService = _ControllableAiQuizService();

      await harness.aiSettings.saveSettings(
        baseUrl: 'https://api.example.com/v1',
        model: 'deepseek-chat',
      );
      await harness.aiSettings.setPrivacyConfirmed(true);

      final deck = await harness.deckRepo.createDeck(name: '算法基础');
      final card1 = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: deck.id, front: '二分查找时间复杂度', back: 'O(log n)'),
      );
      final card2 = await harness.deckRepo.saveCard(
        SaveCardInput(deckId: deck.id, front: '归并排序空间复杂度', back: 'O(n)'),
      );

      await tester.pumpWidget(
        _mountWithOverrides(
          overrides: harness.overrides,
          home: ProviderScope(
            overrides: <Override>[
              aiQuizServiceProvider.overrideWithValue(quizService),
            ],
            child: AiQuizPage(deckId: deck.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Select 10 questions tier.
      await tester.tap(find.text('10 题'));
      await tester.pumpAndSettle();

      // Start generation with pending completer and cancel via UI button.
      quizService.pendingGenerateCompleter = Completer<QuizGenerationResult>();
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_start_button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(quizService.generateCalls, hasLength(1));
      expect(quizService.generateCalls.first.questionCount, 10);
      final firstToken = quizService.generateCalls.first.cancelToken!;
      expect(firstToken.isCancelled, isFalse);
      expect(
        find.byKey(const ValueKey<String>('ai_quiz_generating_card')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(firstToken.isCancelled, isTrue);
      expect(
        find.byKey(const ValueKey<String>('ai_quiz_setup_view')),
        findsOneWidget,
      );

      // Select 20 questions tier and verify partial result badge when only 2 valid.
      quizService.pendingGenerateCompleter = null;
      quizService.nextGenerateResult = QuizGenerationResult(
        questions: <QuizQuestion>[
          QuizQuestion(
            cardId: card1.id,
            question: '二分查找的时间复杂度是多少？',
            options: const <String>['O(log n)', 'O(n)', 'O(1)', 'O(n^2)'],
            answerIndex: 0,
            explanation: '每次折半缩小区间',
          ),
          QuizQuestion(
            cardId: card2.id,
            question: '归并排序的辅助空间复杂度是多少？',
            options: const <String>['O(1)', 'O(n)', 'O(log n)', 'O(n log n)'],
            answerIndex: 1,
            explanation: '合并两个有序子数组需要线性空间',
          ),
        ],
        requestedCount: 20,
        discardedCount: 2,
      );

      await tester.tap(find.text('20 题'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_start_button')),
      );
      await tester.pumpAndSettle();

      expect(quizService.generateCalls.last.questionCount, 20);
      expect(
        find.byKey(const ValueKey<String>('ai_quiz_partial_badge')),
        findsOneWidget,
      );
      expect(find.text('仅生成 2 题'), findsWidgets);

      // Verify dispose() cancels an in-flight generation request.
      await tester.pumpWidget(
        _mountWithOverrides(
          overrides: harness.overrides,
          home: ProviderScope(
            overrides: <Override>[
              aiQuizServiceProvider.overrideWithValue(quizService),
            ],
            child: AiQuizPage(
              key: const ValueKey<String>('second_quiz_instance'),
              deckId: deck.id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      quizService.pendingGenerateCompleter = Completer<QuizGenerationResult>();
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_start_button')),
      );
      await tester.pump();
      final disposeToken = quizService.generateCalls.last.cancelToken!;
      expect(disposeToken.isCancelled, isFalse);

      // Unmount AiQuizPage while request is still in-flight.
      await tester.pumpWidget(
        _mountWithOverrides(
          overrides: harness.overrides,
          home: const SizedBox.shrink(),
        ),
      );
      await tester.pump();
      expect(disposeToken.isCancelled, isTrue);

      await tester.pump(const Duration(seconds: 7));
    },
  );

  testWidgets(
    'Full flow with in-memory AppDatabase: selectedCardIds, click & 1-4 shortcuts, multiline/0012 source card, wrong-cards practice, and zero review table rows',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 920));
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final db = createTestDatabase();

      final deckRepo = DriftDeckRepository(db: db, prefs: prefs);
      final secureStore = InMemorySecureKeyValueStore();
      final settingsStore = DefaultAiSettingsStore(
        prefs: prefs,
        secureStore: secureStore,
      );
      addTearDown(settingsStore.dispose);

      await settingsStore.saveSettings(
        baseUrl: 'https://mock-llm.example/v1',
        model: 'gpt-4o-mini',
        apiKey: 'mock_test_key_isolated',
        updateApiKey: true,
      );
      await settingsStore.setPrivacyConfirmed(true);

      final deck = await deckRepo.createDeck(name: '密码学与编码');
      final multilineZeroCard = await deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: '第一行：某四位校验码是多少？\n第二行：请保留全部前导零',
          back: '0012',
          tags: const <String>['前导零', '多行原卡'],
        ),
      );
      final secondSelectedCard = await deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: 'SHA-256 输出摘要长度\n（按比特计）',
          back: '256',
          tags: const <String>['哈希'],
        ),
      );
      final excludedCard = await deckRepo.saveCard(
        SaveCardInput(
          deckId: deck.id,
          front: '未被多选包含的卡片',
          back: '不应发送给服务端',
        ),
      );

      String? capturedRequestBody;
      final mockHttp = MockClient((request) async {
        capturedRequestBody = request.body;
        final replyJson = jsonEncode(<String, Object>{
          'questions': <Map<String, Object>>[
            <String, Object>{
              'cardId': multilineZeroCard.id,
              'question': '该四位校验码的完整字符串表示是什么？',
              'options': <String>['0012', '12', '0120', '1200'],
              'answerIndex': 0,
              'explanation': '必须保留前两位前导零，不能写成整数 12。',
            },
            <String, Object>{
              'cardId': multilineZeroCard.id,
              'question': '同一来源卡追问：前导零校验码共有几位字符？',
              'options': <String>['2 位', '3 位', '4 位', '5 位'],
              'answerIndex': 2,
              'explanation': '0012 共包含 4 个字符。',
            },
            <String, Object>{
              'cardId': secondSelectedCard.id,
              'question': 'SHA-256 输出摘要的比特长度是多少？',
              'options': <String>['128', '256', '384', '512'],
              'answerIndex': 1,
              'explanation': 'SHA-256 固定输出 256 比特摘要。',
            },
          ],
        });
        return _mockOpenAiChatResponse(replyJson);
      });

      final client = OpenAiCompatibleClient(httpClient: mockHttp);
      addTearDown(client.close);
      final aiQuizService = DefaultAiQuizService(
        settingsStore: settingsStore,
        client: client,
      );
      final launcher = RecordingAppFeatureLauncher();

      await tester.pumpWidget(
        _mountWithOverrides(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            deckRepositoryProvider.overrideWithValue(deckRepo),
            secureKeyValueStoreProvider.overrideWithValue(secureStore),
            aiSettingsStoreProvider.overrideWithValue(settingsStore),
            aiQuizServiceProvider.overrideWithValue(aiQuizService),
            appFeatureLauncherProvider.overrideWithValue(launcher),
          ],
          home: AiQuizPage(
            deckId: deck.id,
            selectedCardIds: <String>[
              multilineZeroCard.id,
              secondSelectedCard.id,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('已选 2 张闪卡'), findsOneWidget);

      // Start quiz generation.
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_start_button')),
      );
      await tester.pumpAndSettle();

      // Verify outbound request only included the 2 selected cards, never excludedCard.
      expect(capturedRequestBody, isNotNull);
      expect(capturedRequestBody, contains(multilineZeroCard.id));
      expect(capturedRequestBody, contains(secondSelectedCard.id));
      expect(capturedRequestBody, isNot(contains(excludedCard.id)));

      // Question 1: Tap wrong option 1 ('12'), verify instant grading + explanation + source card viewer.
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_option_1')),
      );
      await tester.pumpAndSettle();

      expect(find.text('回答错误'), findsOneWidget);
      expect(find.text('必须保留前两位前导零，不能写成整数 12。'), findsOneWidget);

      // Open source card viewer and verify multiline front & '0012' leading zero preserved verbatim.
      final viewSourceBtn = find.byKey(
        const ValueKey<String>('ai_quiz_view_source_card_button'),
      );
      await tester.ensureVisible(viewSourceBtn);
      await tester.tap(viewSourceBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('ai_quiz_source_card_sheet')),
        findsOneWidget,
      );
      final frontTextWidget = tester.widget<SelectableText>(
        find.byKey(const ValueKey<String>('ai_quiz_source_card_front_text')),
      );
      final backTextWidget = tester.widget<SelectableText>(
        find.byKey(const ValueKey<String>('ai_quiz_source_card_back_text')),
      );
      expect(frontTextWidget.data, '第一行：某四位校验码是多少？\n第二行：请保留全部前导零');
      expect(backTextWidget.data, '0012');

      // Close source card viewer sheet.
      await tester.tap(
        find.byKey(const ValueKey<String>('ai_quiz_source_card_close_button')),
      );
      await tester.pumpAndSettle();

      // Advance to Question 2.
      final nextBtn1 = find.byKey(const ValueKey<String>('ai_quiz_next_button'));
      await tester.ensureVisible(nextBtn1);
      await tester.tap(nextBtn1);
      await tester.pumpAndSettle();

      // Question 2 (also multilineZeroCard): answer WRONG via keyboard key '1' (index 0, correct is index 2).
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pumpAndSettle();
      expect(find.text('回答错误'), findsOneWidget);
      expect(find.text('0012 共包含 4 个字符。'), findsOneWidget);

      // Advance to Question 3 via Enter shortcut.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // Question 3 (secondSelectedCard): answer RIGHT via keyboard key '2' (index 1 = '256').
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pumpAndSettle();
      expect(find.text('回答正确'), findsOneWidget);

      // Finish quiz to summary screen.
      final finishBtn = find.byKey(
        const ValueKey<String>('ai_quiz_next_button'),
      );
      await tester.ensureVisible(finishBtn);
      await tester.tap(finishBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('ai_quiz_completed_view')),
        findsOneWidget,
      );
      expect(find.text('得分 1 / 3'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('ai_quiz_wrong_item_0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('ai_quiz_wrong_item_1')),
        findsOneWidget,
      );

      // Both wrong questions originated from multilineZeroCard -> deduplicated to 1 cardId!
      final practiceWrongBtn = find.byKey(
        const ValueKey<String>('ai_quiz_practice_wrong_button'),
      );
      expect(find.text('错题对应卡片自由加练（1 张）'), findsOneWidget);
      await tester.ensureVisible(practiceWrongBtn);
      await tester.tap(practiceWrongBtn);
      await tester.pumpAndSettle();

      expect(launcher.practiceLaunches, hasLength(1));
      expect(launcher.practiceLaunches.single.deckId, deck.id);
      expect(
        launcher.practiceLaunches.single.cardIds,
        equals(<String>[multilineZeroCard.id]),
      );

      // IRON RULE: card_review_states and review_logs must both have strictly 0 rows!
      final reviewStateRows = await db.select(db.cardReviewStates).get();
      final reviewLogRows = await db.select(db.reviewLogs).get();
      expect(reviewStateRows, isEmpty);
      expect(reviewLogRows, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 7));
      await tester.runAsync(db.close);
    },
  );
}
