// 契约版本 v1

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'review_models.dart';

/// Canonicalizes `front` text for same-deck duplicate detection.
String normalizeCardFront(String front) => front.trim();

/// Canonicalizes a list of tags (trimmed, non-empty, order-preserving unique).
List<String> normalizeTags(Iterable<String> rawTags) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in rawTags) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) {
      result.add(trimmed);
    }
  }
  return List<String>.unmodifiable(result);
}

/// Encodes normalized tags into compact JSON array text (`["tag1","tag2"]`).
String encodeTagsJson(Iterable<String> tags) => jsonEncode(normalizeTags(tags));

/// Decodes `tagsJson` stored in SQLite into an immutable list of strings.
List<String> decodeTagsJson(String tagsJson) {
  if (tagsJson.trim().isEmpty) {
    return const <String>[];
  }
  final decoded = jsonDecode(tagsJson);
  if (decoded is! List<Object?>) {
    throw const FormatException('tagsJson must be a JSON array');
  }
  return normalizeTags(decoded.map((e) => e?.toString() ?? ''));
}

/// Aggregated statistics and metadata for a single deck.
@immutable
class DeckSummary {
  const DeckSummary({
    required this.id,
    required this.name,
    this.description = '',
    this.sortOrder = 0,
    this.totalCards = 0,
    this.dueReviewCount = 0,
    this.learningCount = 0,
    this.dueGraduatedCount = 0,
    this.newCardCount = 0,
    this.remainingDailyNewQuota = 0,
    this.nextDueAtMs,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  final String name;
  final String description;
  final int sortOrder;
  final int totalCards;

  /// Today's due cards = [learningCount] + [dueGraduatedCount] (excludes new cards).
  final int dueReviewCount;
  final int learningCount;
  final int dueGraduatedCount;
  final int newCardCount;
  final int remainingDailyNewQuota;

  /// Earliest future `dueAtMs` among graduated cards in this deck (when none due now).
  final int? nextDueAtMs;
  final int createdAtMs;
  final int updatedAtMs;

  /// Count of new cards actually drawable right now given [remainingDailyNewQuota].
  int get availableNewToday =>
      newCardCount < remainingDailyNewQuota ? newCardCount : remainingDailyNewQuota;

  /// Whether formal study has at least one drawable card right now.
  bool get hasStudyableCardsToday =>
      dueReviewCount > 0 || availableNewToday > 0;

  DeckSummary copyWith({
    String? id,
    String? name,
    String? description,
    int? sortOrder,
    int? totalCards,
    int? dueReviewCount,
    int? learningCount,
    int? dueGraduatedCount,
    int? newCardCount,
    int? remainingDailyNewQuota,
    int? nextDueAtMs,
    bool clearNextDueAtMs = false,
    int? createdAtMs,
    int? updatedAtMs,
  }) {
    return DeckSummary(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      sortOrder: sortOrder ?? this.sortOrder,
      totalCards: totalCards ?? this.totalCards,
      dueReviewCount: dueReviewCount ?? this.dueReviewCount,
      learningCount: learningCount ?? this.learningCount,
      dueGraduatedCount: dueGraduatedCount ?? this.dueGraduatedCount,
      newCardCount: newCardCount ?? this.newCardCount,
      remainingDailyNewQuota:
          remainingDailyNewQuota ?? this.remainingDailyNewQuota,
      nextDueAtMs: clearNextDueAtMs ? null : (nextDueAtMs ?? this.nextDueAtMs),
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DeckSummary &&
            other.id == id &&
            other.name == name &&
            other.description == description &&
            other.sortOrder == sortOrder &&
            other.totalCards == totalCards &&
            other.dueReviewCount == dueReviewCount &&
            other.learningCount == learningCount &&
            other.dueGraduatedCount == dueGraduatedCount &&
            other.newCardCount == newCardCount &&
            other.remainingDailyNewQuota == remainingDailyNewQuota &&
            other.nextDueAtMs == nextDueAtMs &&
            other.createdAtMs == createdAtMs &&
            other.updatedAtMs == updatedAtMs;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    sortOrder,
    totalCards,
    dueReviewCount,
    learningCount,
    dueGraduatedCount,
    newCardCount,
    remainingDailyNewQuota,
    nextDueAtMs,
    createdAtMs,
    updatedAtMs,
  );
}

/// Domain entity representing a flashcard's content and optional review state.
@immutable
class Flashcard {
  Flashcard({
    required this.id,
    required this.deckId,
    required this.front,
    required this.back,
    List<String> tags = const <String>[],
    String? frontNorm,
    required this.sortOrder,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.reviewState,
  }) : tags = normalizeTags(tags),
       frontNorm = frontNorm ?? normalizeCardFront(front);

  final String id;
  final String deckId;
  final String front;
  final String back;
  final List<String> tags;
  final String frontNorm;
  final int sortOrder;
  final int createdAtMs;
  final int updatedAtMs;
  final CardReviewState? reviewState;

  String get tagsJson => encodeTagsJson(tags);

  bool get isNewCard => reviewState == null;

  Flashcard copyWith({
    String? id,
    String? deckId,
    String? front,
    String? back,
    List<String>? tags,
    String? frontNorm,
    int? sortOrder,
    int? createdAtMs,
    int? updatedAtMs,
    CardReviewState? reviewState,
    bool clearReviewState = false,
  }) {
    final nextFront = front ?? this.front;
    return Flashcard(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      front: nextFront,
      back: back ?? this.back,
      tags: tags ?? this.tags,
      frontNorm: front != null
          ? normalizeCardFront(nextFront)
          : (frontNorm ?? this.frontNorm),
      sortOrder: sortOrder ?? this.sortOrder,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      reviewState: clearReviewState ? null : (reviewState ?? this.reviewState),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Flashcard &&
            other.id == id &&
            other.deckId == deckId &&
            other.front == front &&
            other.back == back &&
            listEquals(other.tags, tags) &&
            other.frontNorm == frontNorm &&
            other.sortOrder == sortOrder &&
            other.createdAtMs == createdAtMs &&
            other.updatedAtMs == updatedAtMs &&
            other.reviewState == reviewState;
  }

  @override
  int get hashCode => Object.hash(
    id,
    deckId,
    front,
    back,
    Object.hashAll(tags),
    frontNorm,
    sortOrder,
    createdAtMs,
    updatedAtMs,
    reviewState,
  );
}

/// Input payload for creating or editing a single flashcard.
@immutable
class SaveCardInput {
  SaveCardInput({
    this.id,
    required this.deckId,
    required this.front,
    required this.back,
    Iterable<String> tags = const <String>[],
  }) : tags = normalizeTags(tags);

  /// `null` creates a new card with a fresh UUID v4; non-null edits in place.
  final String? id;
  final String deckId;
  final String front;
  final String back;
  final List<String> tags;
}
