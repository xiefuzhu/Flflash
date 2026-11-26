import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/models/models.dart';

/// Default network request timeout for a single AI request.
const Duration kAiRequestTimeout = Duration(seconds: 60);

/// Default sampling temperature for quiz generation calls.
const double kAiQuizTemperature = 0.3;

/// Single chat message in an OpenAI-compatible `/chat/completions` payload.
@immutable
class ChatCompletionMessage {
  const ChatCompletionMessage({
    required this.role,
    required this.content,
  });

  const ChatCompletionMessage.system(this.content) : role = 'system';

  const ChatCompletionMessage.user(this.content) : role = 'user';

  final String role;
  final String content;

  Map<String, String> toJson() => <String, String>{
    'role': role,
    'content': content,
  };
}

/// HTTP client wrapper for OpenAI-compatible `/chat/completions` endpoints.
///
/// Guarantees cooperative cancellation, bounded timeout, localized Chinese
/// error categorization, and strict redaction so no API key ever appears in
/// [AiQuizException.userMessage] or [AiQuizException.toString].
class OpenAiCompatibleClient {
  OpenAiCompatibleClient({
    http.Client? httpClient,
    this._timeout = kAiRequestTimeout,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;
  final Duration _timeout;

  void close() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  /// Normalizes [baseUrl] and appends `/chat/completions` unless already
  /// present at the end of the URL. Only `http` and `https` schemes are allowed.
  static Uri resolveChatCompletionsUri(String baseUrl) {
    var normalized = baseUrl.trim();
    if (normalized.isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: '请先配置 AI 接口地址',
      );
    }

    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: '请先配置有效的 AI 接口地址',
      );
    }

    final parsedBase = Uri.tryParse(normalized);
    if (parsedBase == null ||
        !parsedBase.hasScheme ||
        parsedBase.host.trim().isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: 'AI 接口地址格式无效，请填写完整的 http 或 https 地址',
      );
    }

    final scheme = parsedBase.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: 'AI 接口地址仅支持 http 或 https 协议',
      );
    }

    const endpointSuffix = '/chat/completions';
    final fullUrl = normalized.endsWith(endpointSuffix)
        ? normalized
        : '$normalized$endpointSuffix';

    final resolved = Uri.tryParse(fullUrl);
    if (resolved == null || resolved.host.trim().isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.unconfigured,
        userMessage: 'AI 接口地址格式无效，请检查后重试',
      );
    }
    return resolved;
  }

  /// Sends a `POST /chat/completions` request and returns the assistant's text
  /// message content.
  Future<String> createChatCompletion({
    required String baseUrl,
    required String model,
    String? apiKey,
    required String systemPrompt,
    required String userPrompt,
    double temperature = kAiQuizTemperature,
    AiCancellationToken? cancelToken,
  }) async {
    try {
      if (cancelToken != null && cancelToken.isCancelled) {
        throw const AiQuizException(
          kind: AiQuizErrorKind.cancelled,
          userMessage: '已取消请求',
        );
      }

      final trimmedModel = model.trim();
      if (trimmedModel.isEmpty) {
        throw const AiQuizException(
          kind: AiQuizErrorKind.unconfigured,
          userMessage: '请先填写模型名称',
        );
      }

      final uri = resolveChatCompletionsUri(baseUrl);
      final request = http.Request('POST', uri);
      request.headers['Content-Type'] = 'application/json';

      final trimmedKey = apiKey?.trim() ?? '';
      if (trimmedKey.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $trimmedKey';
      }

      final payload = <String, Object>{
        'model': trimmedModel,
        'messages': <Map<String, String>>[
          ChatCompletionMessage.system(systemPrompt).toJson(),
          ChatCompletionMessage.user(userPrompt).toJson(),
        ],
        'temperature': temperature,
      };
      request.bodyBytes = utf8.encode(jsonEncode(payload));

      final response = await _sendWithTimeoutAndCancellation(
        request,
        cancelToken: cancelToken,
      );

      _throwForErrorStatusCode(response.statusCode);
      return _extractAssistantContent(response.bodyBytes);
    } on AiQuizException catch (error) {
      throw _redactException(error, apiKey);
    } on TimeoutException {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.timeout,
          userMessage: '请求 AI 服务超时，请检查网络连接或稍后重试',
        ),
        apiKey,
      );
    } on SocketException {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.networkUnreachable,
          userMessage: '无法连接到 AI 服务，请检查网络连接与接口地址',
        ),
        apiKey,
      );
    } on TlsException {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.networkUnreachable,
          userMessage: '安全连接握手失败，请检查接口地址与证书配置',
        ),
        apiKey,
      );
    } on http.ClientException {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.networkUnreachable,
          userMessage: '网络请求失败，无法访问所配置的 AI 接口地址',
        ),
        apiKey,
      );
    } on OSError {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.networkUnreachable,
          userMessage: '底层网络通信异常，请检查网络设置',
        ),
        apiKey,
      );
    } on FormatException {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.invalidFormat,
          userMessage: 'AI 服务响应格式无法解析，请检查接口地址是否正确',
        ),
        apiKey,
      );
    } catch (_) {
      throw _redactException(
        const AiQuizException(
          kind: AiQuizErrorKind.networkUnreachable,
          userMessage: '调用 AI 服务时发生异常，请检查网络与接口配置',
        ),
        apiKey,
      );
    }
  }

  Future<http.Response> _sendWithTimeoutAndCancellation(
    http.Request request, {
    AiCancellationToken? cancelToken,
  }) async {
    if (cancelToken != null && cancelToken.isCancelled) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.cancelled,
        userMessage: '已取消请求',
      );
    }

    final completer = Completer<http.Response>();
    final timeoutTimer = Timer(_timeout, () {
      if (!completer.isCompleted) {
        completer.completeError(
          const AiQuizException(
            kind: AiQuizErrorKind.timeout,
            userMessage: '请求 AI 服务超时，请检查网络连接或稍后重试',
          ),
        );
      }
    });

    if (cancelToken != null) {
      unawaited(
        cancelToken.onCancel.then((_) {
          if (!completer.isCompleted) {
            completer.completeError(
              const AiQuizException(
                kind: AiQuizErrorKind.cancelled,
                userMessage: '已取消请求',
              ),
            );
          }
        }),
      );
    }

    unawaited(
      () async {
        try {
          final streamedResponse = await _httpClient.send(request);
          if (completer.isCompleted) {
            unawaited(
              streamedResponse.stream.drain<void>().catchError((Object _) {}),
            );
            return;
          }
          final response = await http.Response.fromStream(streamedResponse);
          if (!completer.isCompleted) {
            completer.complete(response);
          }
        } catch (error, stackTrace) {
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        }
      }(),
    );

    try {
      return await completer.future;
    } finally {
      timeoutTimer.cancel();
    }
  }

  void _throwForErrorStatusCode(int statusCode) {
    if (statusCode >= 200 && statusCode < 300) {
      return;
    }
    if (statusCode == 401 || statusCode == 403) {
      throw AiQuizException(
        kind: AiQuizErrorKind.unauthorized401,
        userMessage: '密钥无效或无访问权限（HTTP $statusCode），请检查密钥配置',
      );
    }
    if (statusCode == 404) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.notFound404,
        userMessage: '接口路径或模型名称不存在（HTTP 404），请检查地址与模型配置',
      );
    }
    if (statusCode == 429) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.rateLimited429,
        userMessage: '请求过于频繁或额度已达上限（HTTP 429），请稍后重试',
      );
    }
    if (statusCode >= 500 && statusCode < 600) {
      throw AiQuizException(
        kind: AiQuizErrorKind.serverError5xx,
        userMessage: 'AI 服务端异常（HTTP $statusCode），请稍后重试',
      );
    }
    throw AiQuizException(
      kind: AiQuizErrorKind.invalidFormat,
      userMessage: 'AI 服务拒绝了本次请求（HTTP $statusCode），请检查模型与接口配置',
    );
  }

  String _extractAssistantContent(List<int> bodyBytes) {
    final decodedText = utf8.decode(bodyBytes, allowMalformed: true).trim();
    if (decodedText.isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 服务返回了空响应',
      );
    }

    final Object? root;
    try {
      root = jsonDecode(decodedText);
    } on FormatException {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 服务返回的响应不是有效 JSON',
      );
    }

    if (root is! Map<String, Object?>) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 服务响应结构异常，缺少顶层对象',
      );
    }

    final choices = root['choices'];
    if (choices is! List<Object?> || choices.isEmpty) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 服务响应中未包含任何候选结果',
      );
    }

    final firstChoice = choices.first;
    if (firstChoice is! Map<String, Object?>) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 服务候选结果格式无效',
      );
    }

    final message = firstChoice['message'];
    if (message is! Map<String, Object?>) {
      throw const AiQuizException(
        kind: AiQuizErrorKind.invalidFormat,
        userMessage: 'AI 服务响应缺少 message 字段',
      );
    }

    final content = message['content'];
    if (content is String) {
      final trimmed = content.trim();
      if (trimmed.isEmpty) {
        throw const AiQuizException(
          kind: AiQuizErrorKind.invalidFormat,
          userMessage: 'AI 服务返回的回答内容为空',
        );
      }
      return trimmed;
    }

    if (content is List<Object?>) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map<String, Object?>) {
          final text = part['text'];
          if (text is String) {
            buffer.write(text);
          }
        }
      }
      final joined = buffer.toString().trim();
      if (joined.isNotEmpty) {
        return joined;
      }
    }

    throw const AiQuizException(
      kind: AiQuizErrorKind.invalidFormat,
      userMessage: 'AI 服务返回的回答内容格式无效',
    );
  }

  /// Scrubs any occurrence of [apiKey] (raw, trimmed, or URI-encoded) from
  /// [text] as defense-in-depth against secret leakage.
  static String redactSecret(String text, String? apiKey) {
    if (apiKey == null || apiKey.isEmpty) {
      return text;
    }
    var sanitized = text.replaceAll(apiKey, '[REDACTED]');
    final trimmed = apiKey.trim();
    if (trimmed.isNotEmpty) {
      sanitized = sanitized.replaceAll(trimmed, '[REDACTED]');
      final encoded = Uri.encodeComponent(trimmed);
      if (encoded.isNotEmpty) {
        sanitized = sanitized.replaceAll(encoded, '[REDACTED]');
      }
    }
    return sanitized;
  }

  AiQuizException _redactException(AiQuizException exception, String? apiKey) {
    final safeMessage = redactSecret(exception.userMessage, apiKey);
    if (identical(safeMessage, exception.userMessage) ||
        safeMessage == exception.userMessage) {
      return exception;
    }
    return AiQuizException(
      kind: exception.kind,
      userMessage: safeMessage,
    );
  }
}
