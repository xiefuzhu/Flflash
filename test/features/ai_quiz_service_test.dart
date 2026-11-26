import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/ai_quiz/ai_quiz_service.dart';
import 'package:mc00_flash/features/ai_quiz/ai_settings_controller.dart';
import 'package:mc00_flash/features/ai_quiz/openai_compatible_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/support.dart';

http.Response _jsonChatResponse(
  String assistantContent, {
  int statusCode = 200,
}) {
  final body = jsonEncode(<String, Object>{
    'id': 'chatcmpl-mock-1',
    'object': 'chat.completion',
    'choices': <Map<String, Object>>[
      <String, Object>{
        'index': 0,
        'message': <String, String>{
          'role': 'assistant',
          'content': assistantContent,
        },
        'finish_reason': 'stop',
      },
    ],
  });
  return http.Response.bytes(
    utf8.encode(body),
    statusCode,
    headers: const <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
  );
}

Flashcard _makeCard(
  int index, {
  String? front,
  String? back,
}) {
  return Flashcard(
    id: 'card-$index',
    deckId: 'deck-1',
    front: front ?? '问题 $index',
    back: back ?? '答案 $index',
    tags: const <String>['测试'],
    sortOrder: index,
    createdAtMs: 1000 + index,
    updatedAtMs: 1000 + index,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiSettingsStore & FlutterSecureKeyValueStore', () {
    late SharedPreferences prefs;
    late InMemorySecureKeyValueStore secureStore;
    late DefaultAiSettingsStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      secureStore = InMemorySecureKeyValueStore();
      store = DefaultAiSettingsStore(
        prefs: prefs,
        secureStore: secureStore,
      );
    });

    tearDown(() {
      store.dispose();
    });

    test(
      'persists baseUrl/model/privacyConfirmed in SharedPreferences and isolates API key in SecureKeyValueStore',
      () async {
        const mockCredential = 'unit_test_credential_isolated_01';

        final initial = await store.loadSettings();
        expect(initial.baseUrl, kDefaultAiBaseUrl);
        expect(initial.model, isEmpty);
        expect(initial.hasApiKey, isFalse);
        expect(initial.privacyConfirmed, isFalse);
        expect(initial.isConfigured, isFalse);

        final emitted = <AiSettings>[];
        final sub = store.watchSettings().listen(emitted.add);
        addTearDown(sub.cancel);

        // Allow initial snapshot emission.
        await Future<void>.delayed(Duration.zero);

        await store.saveSettings(
          baseUrl: '  https://api.example.com/v1  ',
          model: '  deepseek-chat  ',
          apiKey: '  $mockCredential  ',
          updateApiKey: true,
        );

        await store.setPrivacyConfirmed(true);

        expect(prefs.getString(kPrefAiBaseUrl), 'https://api.example.com/v1');
        expect(prefs.getString(kPrefAiModel), 'deepseek-chat');
        expect(prefs.getBool(kPrefAiPrivacyConfirmed), isTrue);

        // API key must never be stored in SharedPreferences under any key.
        for (final key in prefs.getKeys()) {
          final rawVal = prefs.get(key);
          expect('$rawVal', isNot(contains(mockCredential)));
        }

        // API key lives exclusively in SecureKeyValueStore.
        expect(await secureStore.read(kSecureAiApiKey), mockCredential);
        expect(await store.readApiKey(), mockCredential);

        // Updating URL/model with updateApiKey == false preserves existing key.
        await store.saveSettings(
          baseUrl: 'http://localhost:11434/v1',
          model: 'qwen2.5:7b',
          apiKey: '',
          updateApiKey: false,
        );
        expect(await store.readApiKey(), mockCredential);

        // Reloading from a fresh store instance sees identical persisted state.
        final reloadedStore = DefaultAiSettingsStore(
          prefs: prefs,
          secureStore: secureStore,
        );
        addTearDown(reloadedStore.dispose);
        final reloaded = await reloadedStore.loadSettings();
        expect(reloaded.baseUrl, 'http://localhost:11434/v1');
        expect(reloaded.model, 'qwen2.5:7b');
        expect(reloaded.hasApiKey, isTrue);
        expect(reloaded.privacyConfirmed, isTrue);
        expect(reloaded.isConfigured, isTrue);

        // Passing empty string with updateApiKey == true deletes key from secure store.
        await store.saveSettings(
          baseUrl: 'http://localhost:11434/v1',
          model: 'qwen2.5:7b',
          apiKey: '   ',
          updateApiKey: true,
        );
        expect(await secureStore.read(kSecureAiApiKey), isNull);
        expect(await store.readApiKey(), isNull);
        expect((await store.loadSettings()).hasApiKey, isFalse);

        // Re-add and verify clearApiKey().
        await store.saveSettings(
          baseUrl: 'http://localhost:11434/v1',
          model: 'qwen2.5:7b',
          apiKey: mockCredential,
          updateApiKey: true,
        );
        expect((await store.loadSettings()).hasApiKey, isTrue);
        await store.clearApiKey();
        expect(await store.readApiKey(), isNull);
        expect((await store.loadSettings()).hasApiKey, isFalse);

        await Future<void>.delayed(Duration.zero);
        expect(emitted, isNotEmpty);
        expect(emitted.last.hasApiKey, isFalse);
        expect(emitted.last.privacyConfirmed, isTrue);
      },
    );

    test(
      'FlutterSecureKeyValueStore wraps FlutterSecureStorage with legacy macOS keychain option',
      () async {
        FlutterSecureStorage.setMockInitialValues(<String, String>{});
        const wrapper = FlutterSecureKeyValueStore();

        expect(await wrapper.read(kSecureAiApiKey), isNull);
        await wrapper.write(
          key: kSecureAiApiKey,
          value: 'mock_platform_key_value',
        );
        expect(await wrapper.read(kSecureAiApiKey), 'mock_platform_key_value');

        await wrapper.delete(kSecureAiApiKey);
        expect(await wrapper.read(kSecureAiApiKey), isNull);
      },
    );

    test(
      'AiSettingsController and aiSettingsStreamProvider sync changes via Riverpod',
      () async {
        final fakeQuizService = FakeAiQuizService();
        final container = ProviderContainer(
          overrides: [
            aiSettingsStoreProvider.overrideWithValue(store),
            aiQuizServiceProvider.overrideWithValue(fakeQuizService),
          ],
        );
        addTearDown(container.dispose);

        final initial = await container.read(
          aiSettingsControllerProvider.future,
        );
        expect(initial.isConfigured, isFalse);

        final notifier = container.read(aiSettingsControllerProvider.notifier);
        final saved = await notifier.saveSettings(
          baseUrl: 'https://api.example.org/v1',
          model: 'gpt-4o-mini',
          apiKey: 'controller_mock_key',
          updateApiKey: true,
        );
        expect(saved.isConfigured, isTrue);
        expect(saved.hasApiKey, isTrue);
        expect(await notifier.readApiKey(), 'controller_mock_key');

        await notifier.setPrivacyConfirmed(true);
        expect(
          container.read(aiSettingsControllerProvider).value?.privacyConfirmed,
          isTrue,
        );

        await notifier.testConnection(
          baseUrlOverride: 'http://localhost:11434/v1',
          modelOverride: 'llama3',
        );
        expect(fakeQuizService.testConnectionCallCount, 1);

        final cleared = await notifier.clearApiKey();
        expect(cleared.hasApiKey, isFalse);
      },
    );
  });

  group('OpenAiCompatibleClient URL normalization, headers, and payload', () {
    test(
      'strips multiple trailing slashes, avoids duplicate /chat/completions, and validates URL scheme',
      () async {
        final recordedUrls = <String>[];
        final mockHttp = MockClient((request) async {
          recordedUrls.add(request.url.toString());
          return _jsonChatResponse('OK');
        });
        final client = OpenAiCompatibleClient(httpClient: mockHttp);

        final cases = <(String, String)>[
          (
            'https://api.openai.com/v1',
            'https://api.openai.com/v1/chat/completions',
          ),
          (
            'https://api.openai.com/v1/',
            'https://api.openai.com/v1/chat/completions',
          ),
          (
            'https://api.openai.com/v1////',
            'https://api.openai.com/v1/chat/completions',
          ),
          (
            'http://localhost:11434',
            'http://localhost:11434/chat/completions',
          ),
          (
            'http://localhost:11434///',
            'http://localhost:11434/chat/completions',
          ),
          (
            'https://api.openai.com/v1/chat/completions',
            'https://api.openai.com/v1/chat/completions',
          ),
          (
            'https://api.openai.com/v1/chat/completions///',
            'https://api.openai.com/v1/chat/completions',
          ),
        ];

        for (final (inputUrl, expectedUrl) in cases) {
          recordedUrls.clear();
          final reply = await client.createChatCompletion(
            baseUrl: inputUrl,
            model: 'test-model',
            systemPrompt: 'sys',
            userPrompt: 'usr',
          );
          expect(reply, 'OK');
          expect(recordedUrls.single, expectedUrl);
        }

        // Disallowed schemes or malformed URLs throw unconfigured.
        for (final invalidUrl in <String>[
          '',
          '   ',
          'ftp://api.example.com/v1',
          'file:///etc/hosts',
          'ws://localhost:11434/v1',
          'api.openai.com/v1',
          'https://',
        ]) {
          await expectLater(
            () => client.createChatCompletion(
              baseUrl: invalidUrl,
              model: 'test-model',
              systemPrompt: 'sys',
              userPrompt: 'usr',
            ),
            throwsA(
              isA<AiQuizException>().having(
                (e) => e.kind,
                'kind',
                AiQuizErrorKind.unconfigured,
              ),
            ),
          );
        }
      },
    );

    test(
      'sets Authorization header when key is non-empty and omits it when empty, without response_format',
      () async {
        late http.Request capturedRequest;
        final mockHttp = MockClient((request) async {
          capturedRequest = request;
          return _jsonChatResponse('pong');
        });
        final client = OpenAiCompatibleClient(httpClient: mockHttp);

        // With non-empty key.
        await client.createChatCompletion(
          baseUrl: 'https://api.example.com/v1',
          model: '  qwen-turbo  ',
          apiKey: '  mock_bearer_key_123  ',
          systemPrompt: 'system instruction',
          userPrompt: 'user prompt',
        );

        expect(capturedRequest.method, 'POST');
        expect(capturedRequest.headers['Content-Type'], 'application/json');
        expect(
          capturedRequest.headers['Authorization'],
          'Bearer mock_bearer_key_123',
        );

        final bodyMap =
            jsonDecode(capturedRequest.body) as Map<String, Object?>;
        expect(bodyMap['model'], 'qwen-turbo');
        expect(bodyMap['temperature'], 0.3);
        expect(bodyMap.containsKey('response_format'), isFalse);
        final messages = bodyMap['messages'] as List<Object?>;
        expect(messages, hasLength(2));
        expect(messages[0], <String, Object?>{
          'role': 'system',
          'content': 'system instruction',
        });
        expect(messages[1], <String, Object?>{
          'role': 'user',
          'content': 'user prompt',
        });

        // With blank/null key (local Ollama mode).
        for (final emptyKey in <String?>[null, '', '   ']) {
          await client.createChatCompletion(
            baseUrl: 'http://localhost:11434/v1',
            model: 'llama3.2',
            apiKey: emptyKey,
            systemPrompt: 'sys',
            userPrompt: 'usr',
          );
          final lowerHeaderKeys = capturedRequest.headers.keys
              .map((k) => k.toLowerCase())
              .toSet();
          expect(lowerHeaderKeys, isNot(contains('authorization')));
        }
      },
    );
  });

  group('DefaultAiQuizService sampling, truncation, parsing, and validation', () {
    test(
      'samples at most 40 unique cards without replacement and truncates fields safely at 500 runes',
      () async {
        final settingsStore = InMemoryAiSettingsStore(
          initial: const AiSettings(
            baseUrl: 'https://api.example.com/v1',
            model: 'quiz-model',
            hasApiKey: true,
          ),
          initialApiKey: 'test_sampling_key',
        );
        addTearDown(settingsStore.dispose);

        // Build 55 cards; card 0 has >500 runes including supplementary-plane CJK ideograph U+20000 at boundary.
        const cjkExtBIdeograph = '\u{20000}';
        final longFront = '${'甲' * 499}$cjkExtBIdeograph${'乙' * 60}';
        final longBack = '${'丙' * 499}$cjkExtBIdeograph${'丁' * 80}';
        expect(longFront.runes.length, 560);
        expect(longBack.runes.length, 580);

        final allCards = List<Flashcard>.generate(55, (index) {
          if (index == 0) {
            return _makeCard(0, front: longFront, back: longBack);
          }
          return _makeCard(index);
        });

        late List<Map<String, Object?>> sentCardsJson;
        final mockHttp = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, Object?>;
          final messages = body['messages'] as List<Object?>;
          final userMsg =
              (messages[1] as Map<String, Object?>)['content'] as String;
          final payloadStart = userMsg.indexOf('{');
          final promptJson =
              jsonDecode(userMsg.substring(payloadStart))
                  as Map<String, Object?>;
          sentCardsJson = (promptJson['cards'] as List<Object?>)
              .cast<Map<String, Object?>>();

          final firstSentId = sentCardsJson.first['cardId'] as String;
          // Also include a card ID that exists in the 55-card deck, but was NOT sampled in the 40 sent cards!
          final sentIdSet = sentCardsJson
              .map((c) => c['cardId'] as String)
              .toSet();
          final unsampledCard = allCards.firstWhere(
            (c) => !sentIdSet.contains(c.id),
          );

          final replyPayload = jsonEncode(<String, Object>{
            'questions': <Map<String, Object>>[
              <String, Object>{
                'cardId': firstSentId,
                'question': '有效抽样题干？',
                'options': <String>['选项1', '选项2', '选项3', '选项4'],
                'answerIndex': 1,
                'explanation': '抽样内卡片有效',
              },
              <String, Object>{
                'cardId': unsampledCard.id,
                'question': '未发送卡片题干？',
                'options': <String>['A', 'B', 'C', 'D'],
                'answerIndex': 0,
                'explanation': '未在本次抽样集合中，应当丢弃',
              },
            ],
          });
          return _jsonChatResponse(replyPayload);
        });

        // Seed 7 ensures card-0 is included in the 40 sampled cards; verify or test truncation directly as well.
        final service = DefaultAiQuizService(
          settingsStore: settingsStore,
          client: OpenAiCompatibleClient(httpClient: mockHttp),
          random: Random(7),
        );

        final result = await service.generateQuiz(
          cards: allCards,
          questionCount: 5,
        );

        expect(sentCardsJson, hasLength(kMaxAiQuizSampleCards));
        final sentIds = sentCardsJson.map((c) => c['cardId'] as String).toList();
        expect(sentIds.toSet(), hasLength(kMaxAiQuizSampleCards));
        expect(
          allCards.map((c) => c.id).toSet().containsAll(sentIds),
          isTrue,
        );

        // Unsampled card question was discarded; result is partial (1 < 5).
        expect(result.questions, hasLength(1));
        expect(result.discardedCount, 1);
        expect(result.isPartial, isTrue);

        // Verify 500-rune truncation on single-card call with surrogate pair at rune #500.
        await service.generateQuiz(
          cards: <Flashcard>[allCards.first],
          questionCount: 1,
        );
        final sentLongCard = sentCardsJson.single;
        final truncatedFront = sentLongCard['front'] as String;
        final truncatedBack = sentLongCard['back'] as String;
        expect(truncatedFront.runes.length, kMaxAiCardFieldChars);
        expect(truncatedBack.runes.length, kMaxAiCardFieldChars);
        expect(truncatedFront.endsWith(cjkExtBIdeograph), isTrue);
        expect(truncatedBack.endsWith(cjkExtBIdeograph), isTrue);
        // Must encode cleanly as valid UTF-8 with no unpaired surrogates.
        expect(() => utf8.encode(truncatedFront), returnsNormally);
      },
    );

    test(
      'tolerates pure JSON, ```json code fences, and surrounding explanatory prose',
      () async {
        final settingsStore = InMemoryAiSettingsStore(
          initial: const AiSettings(
            baseUrl: 'http://localhost:11434/v1',
            model: 'local-model',
          ),
        );
        addTearDown(settingsStore.dispose);

        const coreJson =
            '{"questions":[{"cardId":"card-1","question":"1+1等于几？","options":["1","2","3","4"],"answerIndex":1,"explanation":"基础加法"}]}';

        final rawFormats = <String>[
          coreJson,
          '```json\n$coreJson\n```',
          '```\n$coreJson\n```',
          '好的，已为您根据闪卡生成测验题目如下：\n$coreJson\n希望以上题目对复习有帮助。',
          '说明：输出遵循 {schema} 约定。\n```JSON\n$coreJson\n```\n以上共 1 题。',
        ];

        var formatIndex = 0;
        final mockHttp = MockClient((_) async {
          final reply = rawFormats[formatIndex++];
          return _jsonChatResponse(reply);
        });

        final service = DefaultAiQuizService(
          settingsStore: settingsStore,
          client: OpenAiCompatibleClient(httpClient: mockHttp),
        );
        final cards = <Flashcard>[_makeCard(1)];

        for (var i = 0; i < rawFormats.length; i++) {
          final result = await service.generateQuiz(
            cards: cards,
            questionCount: 1,
          );
          expect(result.questions, hasLength(1));
          expect(result.questions.single.cardId, 'card-1');
          expect(result.questions.single.answerIndex, 1);
          expect(result.isPartial, isFalse);
        }
      },
    );

    test(
      'filters invalid questions per rule, caps excess valid questions, and throws invalidFormat when all fail',
      () async {
        final harness = await TestAppHarness.create();
        addTearDown(harness.dispose);

        final settingsStore = InMemoryAiSettingsStore(
          initial: const AiSettings(
            baseUrl: 'https://api.example.com/v1',
            model: 'quiz-v1',
          ),
        );
        addTearDown(settingsStore.dispose);

        late String nextAssistantPayload;
        final mockHttp = MockClient((_) async {
          return _jsonChatResponse(nextAssistantPayload);
        });

        final service = DefaultAiQuizService(
          settingsStore: settingsStore,
          client: OpenAiCompatibleClient(httpClient: mockHttp),
        );
        final cards = <Flashcard>[_makeCard(1), _makeCard(2), _makeCard(3)];

        // Mix of invalid cases + 2 valid questions for requestedCount = 5 -> partial result.
        nextAssistantPayload = jsonEncode(<String, Object>{
          'questions': <Object>[
            // 1. Unknown cardId -> discard
            <String, Object>{
              'cardId': 'card-999',
              'question': '未知卡片？',
              'options': <String>['A', 'B', 'C', 'D'],
              'answerIndex': 0,
            },
            // 2. Fewer than 4 options -> discard
            <String, Object>{
              'cardId': 'card-1',
              'question': '选项不足？',
              'options': <String>['A', 'B', 'C'],
              'answerIndex': 0,
            },
            // 3. Empty/blank option -> discard
            <String, Object>{
              'cardId': 'card-1',
              'question': '存在空选项？',
              'options': <String>['A', '   ', 'C', 'D'],
              'answerIndex': 0,
            },
            // 4. Duplicate option after trim -> discard
            <String, Object>{
              'cardId': 'card-2',
              'question': '存在重复选项？',
              'options': <String>['答案A', ' 答案A ', '答案B', '答案C'],
              'answerIndex': 0,
            },
            // 5. answerIndex out of range -> discard
            <String, Object>{
              'cardId': 'card-2',
              'question': '下标越界？',
              'options': <String>['A', 'B', 'C', 'D'],
              'answerIndex': 4,
            },
            // 6. Negative answerIndex -> discard
            <String, Object>{
              'cardId': 'card-2',
              'question': '负下标？',
              'options': <String>['A', 'B', 'C', 'D'],
              'answerIndex': -1,
            },
            // 7. Blank question -> discard
            <String, Object>{
              'cardId': 'card-2',
              'question': '   ',
              'options': <String>['A', 'B', 'C', 'D'],
              'answerIndex': 1,
            },
            // 8. Valid #1
            <String, Object>{
              'cardId': 'card-1',
              'question': '  有效问题一  ',
              'options': <String>[' 选项一 ', '选项二', '选项三', '选项四'],
              'answerIndex': 0,
              'explanation': '  解析一  ',
            },
            // 9. Valid #2 (missing explanation defaults to empty string)
            <String, Object>{
              'cardId': 'card-3',
              'question': '有效问题二',
              'options': <String>['甲', '乙', '丙', '丁'],
              'answerIndex': 3,
            },
          ],
        });

        final partialResult = await service.generateQuiz(
          cards: cards,
          questionCount: 5,
        );
        expect(partialResult.questions, hasLength(2));
        expect(partialResult.discardedCount, 7);
        expect(partialResult.requestedCount, 5);
        expect(partialResult.isPartial, isTrue);
        expect(partialResult.questions[0].question, '有效问题一');
        expect(partialResult.questions[0].options[0], '选项一');
        expect(partialResult.questions[0].explanation, '解析一');
        expect(partialResult.questions[1].explanation, '');

        // Excess valid questions are truncated to questionCount.
        final cappedResult = await service.generateQuiz(
          cards: cards,
          questionCount: 1,
        );
        expect(cappedResult.questions, hasLength(1));
        expect(cappedResult.isPartial, isFalse);

        // Quiz generation never writes review states.
        expect(harness.deckRepo.reviewStates, isEmpty);

        // All questions invalid -> throws AiQuizErrorKind.invalidFormat.
        nextAssistantPayload = jsonEncode(<String, Object>{
          'questions': <Map<String, Object>>[
            <String, Object>{
              'cardId': 'unknown-id',
              'question': '无效题',
              'options': <String>['A', 'B', 'C', 'D'],
              'answerIndex': 0,
            },
          ],
        });
        await expectLater(
          () => service.generateQuiz(cards: cards, questionCount: 5),
          throwsA(
            isA<AiQuizException>().having(
              (e) => e.kind,
              'kind',
              AiQuizErrorKind.invalidFormat,
            ),
          ),
        );
      },
    );

    test(
      'enforces unconfigured guard and testConnection draft overrides',
      () async {
        final unconfiguredStore = InMemoryAiSettingsStore(
          initial: const AiSettings(
            baseUrl: kDefaultAiBaseUrl,
            model: '',
          ),
        );
        addTearDown(unconfiguredStore.dispose);

        var networkHits = 0;
        final mockHttp = MockClient((request) async {
          networkHits++;
          return _jsonChatResponse('OK');
        });
        final service = DefaultAiQuizService(
          settingsStore: unconfiguredStore,
          client: OpenAiCompatibleClient(httpClient: mockHttp),
        );

        await expectLater(
          () => service.generateQuiz(
            cards: <Flashcard>[_makeCard(1)],
            questionCount: 5,
          ),
          throwsA(
            isA<AiQuizException>().having(
              (e) => e.kind,
              'kind',
              AiQuizErrorKind.unconfigured,
            ),
          ),
        );
        await expectLater(
          () => service.testConnection(),
          throwsA(
            isA<AiQuizException>().having(
              (e) => e.kind,
              'kind',
              AiQuizErrorKind.unconfigured,
            ),
          ),
        );
        expect(networkHits, 0);

        // Draft override on testConnection succeeds even before saving settings.
        await service.testConnection(
          baseUrlOverride: 'http://localhost:11434/v1',
          modelOverride: 'qwen2.5',
        );
        expect(networkHits, 1);
      },
    );
  });

  group('Error categorization, timeout, cancellation, and key redaction', () {
    test(
      'maps HTTP 401/403/404/429/500, network failure, timeout, and cancellation accurately',
      () async {
        final settingsStore = InMemoryAiSettingsStore(
          initial: const AiSettings(
            baseUrl: 'https://api.example.com/v1',
            model: 'gpt-4o-mini',
            hasApiKey: true,
          ),
          initialApiKey: 'test_mapping_key',
        );
        addTearDown(settingsStore.dispose);

        final statusExpectations = <(int, AiQuizErrorKind)>[
          (401, AiQuizErrorKind.unauthorized401),
          (403, AiQuizErrorKind.unauthorized401),
          (404, AiQuizErrorKind.notFound404),
          (429, AiQuizErrorKind.rateLimited429),
          (500, AiQuizErrorKind.serverError5xx),
          (503, AiQuizErrorKind.serverError5xx),
        ];

        for (final (statusCode, expectedKind) in statusExpectations) {
          final client = OpenAiCompatibleClient(
            httpClient: MockClient(
              (_) async => http.Response('{"error":"failed"}', statusCode),
            ),
          );
          final service = DefaultAiQuizService(
            settingsStore: settingsStore,
            client: client,
          );
          await expectLater(
            () => service.testConnection(),
            throwsA(
              isA<AiQuizException>().having(
                (e) => e.kind,
                'kind for HTTP $statusCode',
                expectedKind,
              ),
            ),
          );
        }

        // SocketException & ClientException -> networkUnreachable.
        for (final error in <Object>[
          const SocketException('Connection refused'),
          http.ClientException('Broken pipe'),
        ]) {
          final service = DefaultAiQuizService(
            settingsStore: settingsStore,
            client: OpenAiCompatibleClient(
              httpClient: MockClient((_) => Future<http.Response>.error(error)),
            ),
          );
          await expectLater(
            () => service.testConnection(),
            throwsA(
              isA<AiQuizException>().having(
                (e) => e.kind,
                'kind',
                AiQuizErrorKind.networkUnreachable,
              ),
            ),
          );
        }

        // Timeout -> AiQuizErrorKind.timeout without hanging.
        final neverCompletingHttp = MockClient((_) {
          return Completer<http.Response>().future;
        });
        final shortTimeoutService = DefaultAiQuizService(
          settingsStore: settingsStore,
          client: OpenAiCompatibleClient(
            httpClient: neverCompletingHttp,
            timeout: const Duration(milliseconds: 40),
          ),
        );
        await expectLater(
          () => shortTimeoutService.testConnection(),
          throwsA(
            isA<AiQuizException>().having(
              (e) => e.kind,
              'kind',
              AiQuizErrorKind.timeout,
            ),
          ),
        );

        // Pre-cancelled token aborts before issuing HTTP call.
        var httpCallCount = 0;
        final preCancelledToken = AiCancellationToken()..cancel();
        final cancelTestService = DefaultAiQuizService(
          settingsStore: settingsStore,
          client: OpenAiCompatibleClient(
            httpClient: MockClient((_) async {
              httpCallCount++;
              return Completer<http.Response>().future;
            }),
          ),
        );
        await expectLater(
          () => cancelTestService.generateQuiz(
            cards: <Flashcard>[_makeCard(1)],
            questionCount: 5,
            cancelToken: preCancelledToken,
          ),
          throwsA(
            isA<AiQuizException>().having(
              (e) => e.kind,
              'kind',
              AiQuizErrorKind.cancelled,
            ),
          ),
        );
        expect(httpCallCount, 0);

        // In-flight cancellation interrupts pending request immediately.
        final inFlightToken = AiCancellationToken();
        final inFlightFuture = cancelTestService.generateQuiz(
          cards: <Flashcard>[_makeCard(1)],
          questionCount: 5,
          cancelToken: inFlightToken,
        );
        Future<void>.delayed(
          const Duration(milliseconds: 20),
          inFlightToken.cancel,
        );
        await expectLater(
          inFlightFuture,
          throwsA(
            isA<AiQuizException>().having(
              (e) => e.kind,
              'kind',
              AiQuizErrorKind.cancelled,
            ),
          ),
        );
        expect(httpCallCount, 1);
      },
    );

    test(
      'never leaks API key in AiQuizException.userMessage or toString() even when echoed by server or thrown exception',
      () async {
        const simulatedKey = 'mock_sensitive_credential_never_leak_7788';

        final settingsStore = InMemoryAiSettingsStore(
          initial: const AiSettings(
            baseUrl: 'https://api.example.com/v1',
            model: 'gpt-4o-mini',
            hasApiKey: true,
          ),
          initialApiKey: simulatedKey,
        );
        addTearDown(settingsStore.dispose);

        final failureModes = <Future<http.Response> Function(http.Request)>[
          (_) async => http.Response(
            '{"error":{"message":"Incorrect API key provided: $simulatedKey"}}',
            401,
          ),
          (_) async => http.Response(
            'Upstream gateway failure with Authorization Bearer $simulatedKey',
            502,
          ),
          (_) async => http.Response(
            'not-json-at-all-echoing-$simulatedKey',
            200,
          ),
          (_) async => _jsonChatResponse(
            'Invalid quiz reply echoing key $simulatedKey without valid schema',
          ),
          (_) => Future<http.Response>.error(
            http.ClientException('Failed sending header Bearer $simulatedKey'),
          ),
          (_) => Future<http.Response>.error(
            const SocketException(
              'Socket error for mock_sensitive_credential_never_leak_7788',
            ),
          ),
          (_) => Future<http.Response>.error(
            const AiQuizException(
              kind: AiQuizErrorKind.unauthorized401,
              userMessage:
                  '自定义异常误含密钥 mock_sensitive_credential_never_leak_7788',
            ),
          ),
        ];

        for (final handler in failureModes) {
          final service = DefaultAiQuizService(
            settingsStore: settingsStore,
            client: OpenAiCompatibleClient(httpClient: MockClient(handler)),
          );

          AiQuizException? caught;
          try {
            await service.generateQuiz(
              cards: <Flashcard>[_makeCard(1)],
              questionCount: 5,
            );
          } on AiQuizException catch (error) {
            caught = error;
          }

          expect(caught, isNotNull);
          expect(caught!.userMessage, isNot(contains(simulatedKey)));
          expect(caught.toString(), isNot(contains(simulatedKey)));
        }

        // Direct unit check on redactSecret with whitespace and URI encoding.
        final scrubbed = OpenAiCompatibleClient.redactSecret(
          'key=a+b%2Fc and raw a b/c leaked',
          '  a b/c  ',
        );
        expect(scrubbed, isNot(contains('a b/c')));
        expect(scrubbed, isNot(contains(Uri.encodeComponent('a b/c'))));
      },
    );
  });
}
