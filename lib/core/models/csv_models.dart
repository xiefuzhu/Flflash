// 契约版本 v1

import 'package:flutter/foundation.dart';

import 'deck_models.dart';

/// Text encoding used to decode an imported CSV byte stream.
enum CsvEncoding {
  utf8('UTF-8'),
  gbk('GBK');

  const CsvEncoding(this.label);
  final String label;
}

/// Semantic role assigned to a CSV column during import mapping.
enum CsvFieldRole {
  ignore,
  cardId,
  deckId,
  deckName,
  front,
  back,
  tags,
}

/// Output of `CsvCodec.decodeCsvBytes`.
@immutable
class CsvDecodeResult {
  CsvDecodeResult({
    required List<List<String>> rows,
    required List<int> rowLineNumbers,
    required this.usedEncoding,
    required this.hadUtf8Bom,
    required this.fellBackToGbk,
  }) : rows = List<List<String>>.unmodifiable(
         rows.map((r) => List<String>.unmodifiable(r)),
       ),
       rowLineNumbers = List<int>.unmodifiable(rowLineNumbers);

  /// Parsed string cells with leading zeros, newlines, and quotes preserved.
  final List<List<String>> rows;

  /// 1-based starting line number in the raw CSV file for each entry in [rows].
  final List<int> rowLineNumbers;
  final CsvEncoding usedEncoding;
  final bool hadUtf8Bom;
  final bool fellBackToGbk;
}

/// Syntax or encoding error raised while decoding CSV bytes.
class CsvFormatException implements Exception {
  const CsvFormatException({
    required this.message,
    required this.lineNumber,
    required this.recordIndex,
    this.isEncodingError = false,
  });

  final String message;

  /// 1-based physical CSV line number where the malformed record/quote started.
  final int lineNumber;

  /// 1-based logical CSV record index.
  final int recordIndex;
  final bool isEncodingError;

  @override
  String toString() =>
      'CsvFormatException(line: $lineNumber, record: $recordIndex, $message)';
}

/// Header and column-index mapping configuration for CSV import.
@immutable
class CsvColumnMapping {
  CsvColumnMapping({
    required this.hasHeader,
    required Map<int, CsvFieldRole> columnRoles,
  }) : columnRoles = Map<int, CsvFieldRole>.unmodifiable(columnRoles);

  final bool hasHeader;
  final Map<int, CsvFieldRole> columnRoles;

  int? indexOfRole(CsvFieldRole role) {
    for (final entry in columnRoles.entries) {
      if (entry.value == role) {
        return entry.key;
      }
    }
    return null;
  }

  CsvColumnMapping copyWith({
    bool? hasHeader,
    Map<int, CsvFieldRole>? columnRoles,
  }) {
    return CsvColumnMapping(
      hasHeader: hasHeader ?? this.hasHeader,
      columnRoles: columnRoles ?? this.columnRoles,
    );
  }
}

/// Six-state record classification defined in plan section 4.2.
enum CsvImportCategory {
  newCard,
  identicalSkip,
  updateConflict,
  duplicateFrontSuspect,
  inFileDuplicateIdError,
  validationError,
}

/// Resolution policy for `updateConflict` records (same `card_id`, modified content).
enum ConflictResolution {
  overwriteLocal,
  keepLocal,
}

/// Resolution policy for `duplicateFrontSuspect` records (no `card_id`, same `frontNorm`).
enum DuplicateSuspectResolution {
  skip,
  keepBoth,
}

/// Resolution policy when CSV `deck` name matches an existing local deck that
/// has a different `deck_id`.
enum SameNameDeckResolution {
  unresolved,
  mergeIntoLocalDeck,
  createSeparateWithFileId,
}

/// Same-name / different-ID deck ambiguity requiring explicit user confirmation.
@immutable
class CsvSameNameDeckConflict {
  const CsvSameNameDeckConflict({
    required this.fileDeckId,
    required this.deckName,
    required this.localDeckId,
    required this.localDeckName,
    this.resolution = SameNameDeckResolution.unresolved,
  });

  final String fileDeckId;
  final String deckName;
  final String localDeckId;
  final String localDeckName;
  final SameNameDeckResolution resolution;

  CsvSameNameDeckConflict copyWith({SameNameDeckResolution? resolution}) {
    return CsvSameNameDeckConflict(
      fileDeckId: fileDeckId,
      deckName: deckName,
      localDeckId: localDeckId,
      localDeckName: localDeckName,
      resolution: resolution ?? this.resolution,
    );
  }
}

/// Target deck selected or newly named for rows without a `deck_id` in CSV.
@immutable
class CsvTargetDeckChoice {
  const CsvTargetDeckChoice({
    this.deckId,
    required this.deckName,
    this.createIfMissing = false,
  });

  final String? deckId;
  final String deckName;
  final bool createIfMissing;
}

/// Analyzed single CSV data record in `CsvImportPlan`.
@immutable
class CsvImportItem {
  CsvImportItem({
    required this.recordIndex,
    required this.lineNumber,
    required this.category,
    this.cardId,
    this.fileDeckId,
    this.fileDeckName,
    this.resolvedDeckId,
    this.resolvedDeckName,
    required this.front,
    required this.back,
    Iterable<String> tags = const <String>[],
    this.localCard,
    this.crossDeckConflict = false,
    Iterable<int> conflictPartnerRecordIndices = const <int>[],
    Iterable<int> conflictPartnerLineNumbers = const <int>[],
    this.errorMessage,
    this.individualConflictOverride,
    this.individualSuspectOverride,
  }) : tags = normalizeTags(tags),
       conflictPartnerRecordIndices = List<int>.unmodifiable(
         conflictPartnerRecordIndices,
       ),
       conflictPartnerLineNumbers = List<int>.unmodifiable(
         conflictPartnerLineNumbers,
       );

  /// 1-based data record index (1 = first data row).
  final int recordIndex;

  /// 1-based starting CSV line number.
  final int lineNumber;
  final CsvImportCategory category;
  final String? cardId;
  final String? fileDeckId;
  final String? fileDeckName;
  final String? resolvedDeckId;
  final String? resolvedDeckName;
  final String front;
  final String back;
  final List<String> tags;
  final Flashcard? localCard;
  final bool crossDeckConflict;
  final List<int> conflictPartnerRecordIndices;
  final List<int> conflictPartnerLineNumbers;
  final String? errorMessage;
  final ConflictResolution? individualConflictOverride;
  final DuplicateSuspectResolution? individualSuspectOverride;

  bool get isError =>
      category == CsvImportCategory.inFileDuplicateIdError ||
      category == CsvImportCategory.validationError;

  ConflictResolution effectiveConflictResolution(ConflictResolution batch) =>
      individualConflictOverride ?? batch;

  DuplicateSuspectResolution effectiveSuspectResolution(
    DuplicateSuspectResolution batch,
  ) => individualSuspectOverride ?? batch;

  CsvImportItem copyWith({
    CsvImportCategory? category,
    String? resolvedDeckId,
    String? resolvedDeckName,
    ConflictResolution? individualConflictOverride,
    bool clearConflictOverride = false,
    DuplicateSuspectResolution? individualSuspectOverride,
    bool clearSuspectOverride = false,
  }) {
    return CsvImportItem(
      recordIndex: recordIndex,
      lineNumber: lineNumber,
      category: category ?? this.category,
      cardId: cardId,
      fileDeckId: fileDeckId,
      fileDeckName: fileDeckName,
      resolvedDeckId: resolvedDeckId ?? this.resolvedDeckId,
      resolvedDeckName: resolvedDeckName ?? this.resolvedDeckName,
      front: front,
      back: back,
      tags: tags,
      localCard: localCard,
      crossDeckConflict: crossDeckConflict,
      conflictPartnerRecordIndices: conflictPartnerRecordIndices,
      conflictPartnerLineNumbers: conflictPartnerLineNumbers,
      errorMessage: errorMessage,
      individualConflictOverride: clearConflictOverride
          ? null
          : (individualConflictOverride ?? this.individualConflictOverride),
      individualSuspectOverride: clearSuspectOverride
          ? null
          : (individualSuspectOverride ?? this.individualSuspectOverride),
    );
  }
}

/// Complete read-only analysis plan ready for preview and atomic commit.
@immutable
class CsvImportPlan {
  CsvImportPlan({
    required this.sourceFileName,
    required this.encoding,
    required this.fellBackToGbk,
    required this.mapping,
    this.defaultTargetDeck,
    Map<String, CsvSameNameDeckConflict> sameNameDeckConflicts =
        const <String, CsvSameNameDeckConflict>{},
    this.batchConflictResolution = ConflictResolution.overwriteLocal,
    this.batchSuspectResolution = DuplicateSuspectResolution.skip,
    this.syncDeckOnOverwrite = false,
    this.skipErrorItems = false,
    required List<CsvImportItem> items,
  }) : sameNameDeckConflicts = Map<String, CsvSameNameDeckConflict>.unmodifiable(
         sameNameDeckConflicts,
       ),
       items = List<CsvImportItem>.unmodifiable(items);

  final String sourceFileName;
  final CsvEncoding encoding;
  final bool fellBackToGbk;
  final CsvColumnMapping mapping;
  final CsvTargetDeckChoice? defaultTargetDeck;
  final Map<String, CsvSameNameDeckConflict> sameNameDeckConflicts;
  final ConflictResolution batchConflictResolution;
  final DuplicateSuspectResolution batchSuspectResolution;
  final bool syncDeckOnOverwrite;
  final bool skipErrorItems;
  final List<CsvImportItem> items;

  int countByCategory(CsvImportCategory cat) =>
      items.where((e) => e.category == cat).length;

  int get newCount => countByCategory(CsvImportCategory.newCard);
  int get identicalSkipCount =>
      countByCategory(CsvImportCategory.identicalSkip);
  int get updateConflictCount =>
      countByCategory(CsvImportCategory.updateConflict);
  int get duplicateSuspectCount =>
      countByCategory(CsvImportCategory.duplicateFrontSuspect);
  int get inFileDuplicateErrorCount =>
      countByCategory(CsvImportCategory.inFileDuplicateIdError);
  int get validationErrorCount =>
      countByCategory(CsvImportCategory.validationError);

  int get totalErrorCount => inFileDuplicateErrorCount + validationErrorCount;

  bool get hasUnresolvedSameNameDeckConflict => sameNameDeckConflicts.values
      .any((c) => c.resolution == SameNameDeckResolution.unresolved);

  bool get hasMissingTargetDeck => items.any(
    (item) =>
        !item.isError &&
        item.category != CsvImportCategory.identicalSkip &&
        (item.resolvedDeckId == null || item.resolvedDeckId!.isEmpty) &&
        (item.resolvedDeckName == null || item.resolvedDeckName!.trim().isEmpty),
  );

  bool get canCommit {
    if (items.isEmpty) {
      return false;
    }
    if (hasUnresolvedSameNameDeckConflict || hasMissingTargetDeck) {
      return false;
    }
    if (totalErrorCount > 0 && !skipErrorItems) {
      return false;
    }
    return items.any((e) => !e.isError);
  }

  CsvImportPlan copyWith({
    ConflictResolution? batchConflictResolution,
    DuplicateSuspectResolution? batchSuspectResolution,
    bool? syncDeckOnOverwrite,
    bool? skipErrorItems,
    CsvTargetDeckChoice? defaultTargetDeck,
    Map<String, CsvSameNameDeckConflict>? sameNameDeckConflicts,
    List<CsvImportItem>? items,
  }) {
    return CsvImportPlan(
      sourceFileName: sourceFileName,
      encoding: encoding,
      fellBackToGbk: fellBackToGbk,
      mapping: mapping,
      defaultTargetDeck: defaultTargetDeck ?? this.defaultTargetDeck,
      sameNameDeckConflicts:
          sameNameDeckConflicts ?? this.sameNameDeckConflicts,
      batchConflictResolution:
          batchConflictResolution ?? this.batchConflictResolution,
      batchSuspectResolution:
          batchSuspectResolution ?? this.batchSuspectResolution,
      syncDeckOnOverwrite: syncDeckOnOverwrite ?? this.syncDeckOnOverwrite,
      skipErrorItems: skipErrorItems ?? this.skipErrorItems,
      items: items ?? this.items,
    );
  }
}

/// Summary returned after committing a `CsvImportPlan` in a single transaction.
@immutable
class CsvImportCommitResult {
  CsvImportCommitResult({
    List<String> createdDeckIds = const <String>[],
    required this.insertedCount,
    required this.updatedCount,
    required this.skippedCount,
    this.primaryDeckId,
  }) : createdDeckIds = List<String>.unmodifiable(createdDeckIds);

  final List<String> createdDeckIds;
  final int insertedCount;
  final int updatedCount;
  final int skippedCount;
  final String? primaryDeckId;
}

/// Raw CSV file selected via `FileTransferService.pickCsvFile`.
@immutable
class PickedCsvFile {
  const PickedCsvFile({
    required this.fileName,
    required this.bytes,
    this.path,
  });

  final String fileName;
  final Uint8List bytes;
  final String? path;
}

/// Outcome of `FileTransferService.shareCsvFile` (including desktop save fallback).
enum ShareOutcomeKind {
  shared,
  savedFallback,
  cancelled,
}

@immutable
class ShareTransferOutcome {
  const ShareTransferOutcome({
    required this.kind,
    this.savedPath,
  });

  final ShareOutcomeKind kind;
  final String? savedPath;
}

/// Incoming CSV payload received from Android `SEND` / `VIEW` intents.
@immutable
class IncomingCsvPayload {
  const IncomingCsvPayload({
    required this.path,
    required this.displayName,
    this.bytes,
  });

  final String path;
  final String displayName;
  final Uint8List? bytes;
}
