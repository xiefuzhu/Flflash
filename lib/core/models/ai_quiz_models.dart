// 契约版本 v1

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'constants.dart';

/// Non-secret AI quiz settings snapshot. API key is stored separately in
/// secure storage and never exposed in logs or plain-text models.
@immutable
class AiSettings {
  const AiSettings({
    this.baseUrl = kDefaultAiBaseUrl,
    this.model = '',
    this.hasApiKey = false,
    this.privacyConfirmed = false,
  });

  final String baseUrl;
  final String model;
  final bool hasApiKey;
  final bool privacyConfirmed;

  /// Ready to generate quizzes once baseUrl and model are non-empty (local
  /// endpoints such as Ollama may omit an API key).
  bool get isConfigured =>
      baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  /// `true` when `baseUrl` uses cleartext `http://` to a non-loopback host.
  bool get isInsecureRemoteHttp {
    final trimmed = baseUrl.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'http') {
      return false;
    }
    final host = uri.host.toLowerCase();
    return host != 'localhost' &&
        host != '127.0.0.1' &&
        host != '::1' &&
        host != '[::1]';
  }

  AiSettings copyWith({
    String? baseUrl,
    String? model,
    bool? hasApiKey,
    bool? privacyConfirmed,
  }) {
    return AiSettings(
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      hasApiKey: hasApiKey ?? this.hasApiKey,
      privacyConfirmed: privacyConfirmed ?? this.privacyConfirmed,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiSettings &&
            other.baseUrl == baseUrl &&
            other.model == model &&
            other.hasApiKey == hasApiKey &&
            other.privacyConfirmed == privacyConfirmed;
  }

  @override
  int get hashCode =>
      Object.hash(baseUrl, model, hasApiKey, privacyConfirmed);
}

/// Categorized failure reasons for OpenAI-compatible AI quiz calls.
enum AiQuizErrorKind {
  unconfigured,
  networkUnreachable,
  unauthorized401,
  notFound404,
  rateLimited429,
  serverError5xx,
  timeout,
  cancelled,
  invalidFormat,
}

/// Redacted exception whose [userMessage] is localized Chinese and guaranteed
/// not to contain any API key.
class AiQuizException implements Exception {
  const AiQuizException({
    required this.kind,
    required this.userMessage,
  });

  final AiQuizErrorKind kind;
  final String userMessage;

  @override
  String toString() => 'AiQuizException($kind: $userMessage)';
}

/// Validated four-choice question generated from a flashcard.
@immutable
class QuizQuestion {
  QuizQuestion({
    required this.cardId,
    required this.question,
    required List<String> options,
    required this.answerIndex,
    this.explanation = '',
  }) : options = List<String>.unmodifiable(options);

  final String cardId;
  final String question;
  final List<String> options;
  final int answerIndex;
  final String explanation;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is QuizQuestion &&
            other.cardId == cardId &&
            other.question == question &&
            listEquals(other.options, options) &&
            other.answerIndex == answerIndex &&
            other.explanation == explanation;
  }

  @override
  int get hashCode => Object.hash(
    cardId,
    question,
    Object.hashAll(options),
    answerIndex,
    explanation,
  );
}

/// Output of `AiQuizService.generateQuiz`.
@immutable
class QuizGenerationResult {
  QuizGenerationResult({
    required List<QuizQuestion> questions,
    required this.requestedCount,
    this.discardedCount = 0,
  }) : questions = List<QuizQuestion>.unmodifiable(questions);

  final List<QuizQuestion> questions;
  final int requestedCount;
  final int discardedCount;

  bool get isPartial =>
      questions.isNotEmpty && questions.length < requestedCount;
}

/// Cooperative cancellation handle for in-flight AI requests.
class AiCancellationToken {
  final Completer<void> _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  Future<void> get onCancel => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }
}
