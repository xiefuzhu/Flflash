// 契约版本 v1

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../models/models.dart';

/// Persistence contract for decks and flashcards (WP3).
abstract interface class DeckRepository {
  Stream<List<DeckSummary>> watchDeckSummaries({DateTime? now});

  Future<List<DeckSummary>> listDeckSummaries({DateTime? now});

  Future<DeckSummary?> getDeckSummary(String deckId, {DateTime? now});

  Future<DeckSummary> createDeck({
    required String name,
    String description = '',
    String? fixedId,
  });

  Future<void> renameDeck({
    required String deckId,
    required String name,
    String? description,
  });

  Future<void> deleteDeck(String deckId);

  Stream<List<Flashcard>> watchCardsInDeck(
    String deckId, {
    String searchQuery = '',
    String? tagFilter,
  });

  Future<List<Flashcard>> listCardsInDeck(String deckId);

  Future<Flashcard?> getCardById(String cardId);

  Future<List<Flashcard>> getCardsByIds(Iterable<String> cardIds);

  Future<List<String>> listTagsInDeck(String deckId);

  Future<Flashcard> saveCard(SaveCardInput input);

  Future<void> deleteCards(Set<String> cardIds);

  Future<void> moveCardsToDeck(Set<String> cardIds, String targetDeckId);
}

/// Pure, I/O-free scheduling contract with 04:00 logical day boundary (WP4).
abstract interface class ReviewScheduler {
  int logicalDayKey(DateTime now);

  DateTime logicalDayStart(DateTime now);

  int computeNextDueAtMs(DateTime now, int intervalDays);

  CardReviewState normalizeForToday(CardReviewState state, DateTime now);

  SchedulerDecision applyRating({
    required String cardId,
    required CardReviewState? currentState,
    required Rating rating,
    required DateTime now,
  });

  PracticeDecision applyPracticeRating({
    required ReviewQueueItem item,
    required Rating rating,
  });
}

/// Session lifecycle, idempotent rating transaction, and daily quota contract (WP9).
abstract interface class ReviewRepository {
  Stream<TodayProgress> watchTodayProgress({DateTime? now});

  Future<TodayProgress> getTodayProgress({DateTime? now});

  Stream<ReviewSessionSnapshot?> watchActiveSession({DateTime? now});

  Future<ReviewSessionSnapshot?> getActiveSession({DateTime? now});

  Future<ReviewSessionSnapshot?> resumeActiveSession({DateTime? now});

  Future<ReviewSessionSnapshot> startOrResumeDeckSession(
    String deckId, {
    bool forceAbandonOther = false,
  });

  Future<ReviewSessionSnapshot> startAllDueSession({
    bool forceAbandonOther = false,
  });

  Future<ReviewSessionSnapshot> startPracticeSession({
    String? deckId,
    List<String>? cardIds,
    bool forceAbandonOther = false,
  });

  Future<void> abandonActiveSession();

  Future<ReviewSessionSnapshot> markCurrentCardRevealed(String sessionId);

  Future<ReviewSessionSnapshot> submitRating({
    required String sessionId,
    required String actionToken,
    required Rating rating,
  });

  Future<void> syncSessionAfterCardEditOrDelete({
    Set<String> affectedCardIds = const <String>{},
  });

  Future<int> getDailyNewCardsPerDeck();

  Future<void> setDailyNewCardsPerDeck(int limit);
}

/// Strict zero-coercion RFC 4180 CSV encoder/decoder contract (WP5).
abstract interface class CsvCodec {
  Uint8List encodeCsvRows(
    List<List<String>> rows, {
    bool includeUtf8Bom = true,
  });

  CsvDecodeResult decodeCsvBytes(
    Uint8List bytes, {
    CsvEncoding? forcedEncoding,
  });
}

/// Read-only CSV header inference and 6-category conflict analyzer contract (WP5).
abstract interface class CsvImportAnalyzer {
  CsvColumnMapping inferColumnMapping(
    List<List<String>> rows, {
    bool hasHeader = true,
  });

  List<String> parseTagsCell(String rawCell);

  Future<CsvImportPlan> buildImportPlan({
    required String sourceFileName,
    required CsvDecodeResult decoded,
    CsvColumnMapping? mappingOverride,
    CsvTargetDeckChoice? defaultTargetDeck,
    Map<String, SameNameDeckResolution> sameNameResolutions =
        const <String, SameNameDeckResolution>{},
    ConflictResolution batchConflictResolution =
        ConflictResolution.overwriteLocal,
    DuplicateSuspectResolution batchSuspectResolution =
        DuplicateSuspectResolution.skip,
    bool syncDeckOnOverwrite = false,
    bool skipErrorItems = false,
    Map<int, ConflictResolution> itemConflictOverrides =
        const <int, ConflictResolution>{},
    Map<int, DuplicateSuspectResolution> itemSuspectOverrides =
        const <int, DuplicateSuspectResolution>{},
  });
}

/// Atomic CSV import transaction and standard 6-column export contract (WP10).
abstract interface class CsvExchangeService {
  Future<Uint8List> exportDeckCsv(String deckId);

  Future<Uint8List> exportCardsCsv(Iterable<String> cardIds);

  Future<CsvImportCommitResult> commitImportPlan(CsvImportPlan plan);
}

/// Cross-platform file picker, save-as, and share-sheet service contract (WP7).
abstract interface class FileTransferService {
  Future<PickedCsvFile?> pickCsvFile();

  Future<String?> saveCsvFile({
    required String suggestedFileName,
    required Uint8List bytes,
  });

  Future<ShareTransferOutcome> shareCsvFile({
    required String fileName,
    required Uint8List bytes,
  });
}

/// Android cold-start and warm-resume incoming CSV intent source contract (WP7).
abstract interface class IncomingCsvSource {
  Future<IncomingCsvPayload?> consumeInitialCsv();

  Stream<IncomingCsvPayload> watchIncomingCsv();
}

/// Secure key-value abstraction so `AiSettingsStore` is unit-testable without
/// touching host OS keychains (WP6).
abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);

  Future<void> write({required String key, required String value});

  Future<void> delete(String key);
}

/// Persistence contract for AI endpoint URL, model name, API key, and privacy
/// consent (WP6).
abstract interface class AiSettingsStore {
  Future<AiSettings> loadSettings();

  Stream<AiSettings> watchSettings();

  Future<String?> readApiKey();

  Future<void> saveSettings({
    required String baseUrl,
    required String model,
    String? apiKey,
    bool updateApiKey = false,
  });

  Future<void> clearApiKey();

  Future<void> setPrivacyConfirmed(bool confirmed);
}

/// OpenAI-compatible multiple-choice quiz generator contract (WP6).
abstract interface class AiQuizService {
  Future<void> testConnection({
    String? baseUrlOverride,
    String? modelOverride,
    String? apiKeyOverride,
    AiCancellationToken? cancelToken,
  });

  Future<QuizGenerationResult> generateQuiz({
    required List<Flashcard> cards,
    required int questionCount,
    AiCancellationToken? cancelToken,
  });
}

/// Cross-feature UI navigation launcher so parallel feature work packages can
/// invoke sibling flows without direct cross-feature imports (wired in WP12).
abstract interface class AppFeatureLauncher {
  Future<void> openDeckReview(BuildContext context, String deckId);

  Future<void> openAllDueReview(BuildContext context);

  Future<void> resumeActiveReview(BuildContext context);

  Future<void> openPracticeReview(
    BuildContext context, {
    String? deckId,
    List<String>? cardIds,
  });

  Future<void> openCsvImportFlow(
    BuildContext context, {
    String? defaultDeckId,
    PickedCsvFile? preloadedFile,
    IncomingCsvPayload? incomingPayload,
  });

  Future<void> openAiQuiz(
    BuildContext context, {
    String? deckId,
    List<String>? selectedCardIds,
  });

  Future<bool> openCardEditor(
    BuildContext context, {
    required String deckId,
    Flashcard? card,
  });

  void switchToTab(BuildContext context, int tabIndex);
}
