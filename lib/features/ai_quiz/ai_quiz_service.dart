import 'dart:convert';
import 'dart:math';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import 'openai_compatible_client.dart';

/// Default implementation of [AiQuizService] backed by [AiSettingsStore] and
/// [OpenAiCompatibleClient].
class DefaultAiQuizService implements AiQuizService {
  DefaultAiQuizService({
    required this._settingsStore,
    required this._client,
    Random? random,
  }) : _random = random ?? Random();

  final AiSettingsStore _settingsStore;
  final OpenAiCompatibleClient _client;
  final Random _random;

  static const String _probeSystemPrompt =
      'You are an API connectivity check assistant. Reply briefly with OK.';

  static const String _quizSystemPrompt =
      '你是闪卡自测出题助手。请仅根据用户提供的闪卡列表生成四选一单选题，'
      '严禁编造不在列表中的 cardId。'
      '你必须只输出严格合法的 JSON 对象，不要添加 Markdown 代码围栏或任何额外解释文字。'
      '输出 JSON 格式必须严格满足：'
      '{"questions":[{"cardId":"原卡ID","question":"题干","options":["选项A","选项B","选项C","选项D"],"answerIndex":0,"explanation":"简短解析"}]}。'
      '要求：每道题的 options 必须恰好包含 4 个互不相同的非空字符串，answerIndex 为 0 到 3 的整数。';

  @override
  Future<void> testConnection({
    String? baseUrlOverride,
    String? modelOverride,
    String? apiKeyOverride,
    AiCancellationToken? cancelToken,
  }) async {
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消连接测试',
      );
    }

    final stored = await _settingsStore.loadSettings();
    final effectiveBaseUrl = (baseUrlOverride ?? stored.baseUrl).trim();
    final effectiveModel = (modelOverride ?? stored.model).trim();
    final effectiveApiKey =
        apiKeyOverride ?? await _settingsStore.readApiKey();

    if (effectiveBaseUrl.isEmpty || effectiveModel.isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: '请先填写接口地址与模型名称',
      );
    }

    await _client.createChatCompletion(
      baseUrl: effectiveBaseUrl,
      model: effectiveModel,
      apiKey: effectiveApiKey,
      systemPrompt: _probeSystemPrompt,
      userPrompt: 'ping',
      temperature: 0,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<QuizGenerationResult> generateQuiz({
    required List<Flashcard> cards,
    required int questionCount,
    AiCancellationToken? cancelToken,
  }) async {
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消出题请求',
      );
    }

    final settings = await _settingsStore.loadSettings();
    if (!settings.isConfigured) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: '尚未配置 AI 接口地址或模型名称，请先前往设置完成配置',
      );
    }

    if (cards.isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: '当前没有可用于生成测验的闪卡',
      );
    }

    if (questionCount <= 0) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: '出题数量必须大于 0',
      );
    }

    final apiKey = await _settingsStore.readApiKey();
    final sampledCards = _sampleCardsWithoutReplacement(cards);
    final allowedCardIds = sampledCards.map((c) => c.id).toSet();

    final serializedCards = sampledCards
        .map(
          (card) => <String, String>{
            'cardId': card.id,
            'front': truncateFieldByRunes(card.front, kMaxAiCardFieldChars),
            'back': truncateFieldByRunes(card.back, kMaxAiCardFieldChars),
          },
        )
        .toList(growable: false);

    final userPrompt = _buildQuizUserPrompt(
      questionCount: questionCount,
      serializedCards: serializedCards,
    );

    final rawReply = await _client.createChatCompletion(
      baseUrl: settings.baseUrl,
      model: settings.model,
      apiKey: apiKey,
      systemPrompt: _quizSystemPrompt,
      userPrompt: userPrompt,
      temperature: kAiQuizTemperature,
      cancelToken: cancelToken,
    );

    return _parseAndValidateQuizReply(
      rawReply: rawReply,
      allowedCardIds: allowedCardIds,
      requestedCount: questionCount,
      apiKey: apiKey,
    );
  }

  List<Flashcard> _sampleCardsWithoutReplacement(List<Flashcard> cards) {
    if (cards.length <= kMaxAiQuizSampleCards) {
      return List<Flashcard>.unmodifiable(cards);
    }
    final pool = List<Flashcard>.of(cards);
    for (var i = 0; i < kMaxAiQuizSampleCards; i++) {
      final swapIndex = i + _random.nextInt(pool.length - i);
      final current = pool[i];
      pool[i] = pool[swapIndex];
      pool[swapIndex] = current;
    }
    return List<Flashcard>.unmodifiable(
      pool.sublist(0, kMaxAiQuizSampleCards),
    );
  }

  /// Truncates [input] to at most [maxRunes] Unicode scalar values so UTF-16
  /// surrogate pairs are never split in half.
  static String truncateFieldByRunes(String input, int maxRunes) {
    if (maxRunes <= 0 || input.isEmpty) {
      return '';
    }
    final runes = input.runes;
    if (runes.length <= maxRunes) {
      return input;
    }
    return String.fromCharCodes(runes.take(maxRunes));
  }

  String _buildQuizUserPrompt({
    required int questionCount,
    required List<Map<String, String>> serializedCards,
  }) {
    final requestPayload = <String, Object>{
      'questionCount': questionCount,
      'outputSchema': <String, Object>{
        'questions': <Map<String, Object>>[
          <String, Object>{
            'cardId': 'string (must match one of cards[].cardId)',
            'question': 'string',
            'options': <String>['option0', 'option1', 'option2', 'option3'],
            'answerIndex': 0,
            'explanation': 'string',
          },
        ],
      },
      'cards': serializedCards,
    };
    return '请基于以下 JSON 数据生成 $questionCount 道四选一单选题，'
        '仅返回符合约定结构的 JSON 对象：\n${jsonEncode(requestPayload)}';
  }

  /// Strips optional Markdown code fences and slices from the first `{` to the
  /// last `}` to tolerate explanatory prose around JSON output.
  static String extractJsonObjectPayload(String rawText) {
    final fencePattern = RegExp(
      r'```(?:json)?\s*([\s\S]*?)```',
      caseSensitive: false,
    );
    for (final match in fencePattern.allMatches(rawText)) {
      final candidate = match.group(1);
      if (candidate != null) {
        final firstBrace = candidate.indexOf('{');
        final lastBrace = candidate.lastIndexOf('}');
        if (firstBrace != -1 && lastBrace != -1 && lastBrace >= firstBrace) {
          return candidate.substring(firstBrace, lastBrace + 1);
        }
      }
    }

    final stripped = rawText
        .replaceAll(RegExp(r'```(?:json)?', caseSensitive: false), '')
        .replaceAll('```', '');
    final firstBrace = stripped.indexOf('{');
    final lastBrace = stripped.lastIndexOf('}');
    if (firstBrace == -1 || lastBrace == -1 || lastBrace < firstBrace) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 返回的内容中未找到有效的 JSON 题目数据，请重试',
      );
    }
    return stripped.substring(firstBrace, lastBrace + 1);
  }

  QuizGenerationResult _parseAndValidateQuizReply({
    required String rawReply,
    required Set<String> allowedCardIds,
    required int requestedCount,
    required String? apiKey,
  }) {
    try {
      final jsonSlice = extractJsonObjectPayload(rawReply);
      final Object? decoded;
      try {
        decoded = jsonDecode(jsonSlice);
      } on FormatException {
        throw const AiQuizException(
          kind: AiQuizErrorKind.invalidFormat,
          userMessage: 'AI 返回的题目 JSON 解析失败，请重试',
        );
      }

      if (decoded is! Map<String, Object?>) {
        throw const AiQuizException(
          kind: AiQuizErrorKind.invalidFormat,
          userMessage: 'AI 返回的题目数据结构无效，请重试',
        );
      }

      final rawQuestions = decoded['questions'];
      if (rawQuestions is! List<Object?>) {
        throw const AiQuizException(
          kind: AiQuizErrorKind.invalidFormat,
          userMessage: 'AI 返回的数据缺少 questions 列表，请重试',
        );
      }

      final validQuestions = <QuizQuestion>[];
      var discardedCount = 0;

      for (final rawItem in rawQuestions) {
        final validated = _validateSingleQuestion(rawItem, allowedCardIds);
        if (validated == null) {
          discardedCount++;
        } else {
          validQuestions.add(validated);
        }
      }

      if (validQuestions.isEmpty) {
        throw const AiQuizException(
          kind: AiQuizErrorKind.invalidFormat,
          userMessage: 'AI 未能生成符合校验规则的有效题目，请重试',
        );
      }

      final cappedQuestions = validQuestions.length > requestedCount
          ? validQuestions.sublist(0, requestedCount)
          : validQuestions;

      return QuizGenerationResult(
        questions: cappedQuestions,
        requestedCount: requestedCount,
        discardedCount: discardedCount,
      );
    } on AiQuizException catch (error) {
      throw AiQuizException(
        kind: error.kind,
        userMessage: OpenAiCompatibleClient.redactSecret(
          error.userMessage,
          apiKey,
        ),
      );
    }
  }

  QuizQuestion? _validateSingleQuestion(
    Object? rawItem,
    Set<String> allowedCardIds,
  ) {
    if (rawItem is! Map<String, Object?>) {
      return null;
    }

    final rawCardId = rawItem['cardId'];
    if (rawCardId is! String || !allowedCardIds.contains(rawCardId)) {
      return null;
    }

    final rawQuestion = rawItem['question'];
    if (rawQuestion is! String) {
      return null;
    }
    final trimmedQuestion = rawQuestion.trim();
    if (trimmedQuestion.isEmpty) {
      return null;
    }

    final rawOptions = rawItem['options'];
    if (rawOptions is! List<Object?> || rawOptions.length != 4) {
      return null;
    }

    final normalizedOptions = <String>[];
    final seenTrimmedOptions = <String>{};
    for (final rawOption in rawOptions) {
      if (rawOption is! String) {
        return null;
      }
      final trimmedOption = rawOption.trim();
      if (trimmedOption.isEmpty || !seenTrimmedOptions.add(trimmedOption)) {
        return null;
      }
      normalizedOptions.add(trimmedOption);
    }

    final rawAnswerIndex = rawItem['answerIndex'];
    if (rawAnswerIndex is! int || rawAnswerIndex < 0 || rawAnswerIndex > 3) {
      return null;
    }

    final rawExplanation = rawItem['explanation'];
    final explanation = rawExplanation is String ? rawExplanation.trim() : '';

    return QuizQuestion(
      cardId: rawCardId,
      question: trimmedQuestion,
      options: normalizedOptions,
      answerIndex: rawAnswerIndex,
      explanation: explanation,
    );
  }
}
