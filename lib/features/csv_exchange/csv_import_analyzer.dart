import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/contracts/repositories_and_services.dart';
import '../../core/models/csv_models.dart';
import '../../core/models/deck_models.dart';

class _RawParsedRow {
  const _RawParsedRow({
    required this.recordIndex,
    required this.lineNumber,
    required this.cardId,
    required this.fileDeckId,
    required this.fileDeckName,
    required this.front,
    required this.back,
    required this.tags,
  });

  final int recordIndex;
  final int lineNumber;
  final String? cardId;
  final String? fileDeckId;
  final String? fileDeckName;
  final String front;
  final String back;
  final List<String> tags;

  bool get hasMissingRequiredFields =>
      front.trim().isEmpty || back.trim().isEmpty;

  String get validationErrorMessage {
    final emptyFront = front.trim().isEmpty;
    final emptyBack = back.trim().isEmpty;
    if (emptyFront && emptyBack) {
      return '正面与背面均不能为空';
    }
    if (emptyFront) {
      return '正面不能为空';
    }
    return '背面不能为空';
  }

  bool isIdenticalInFileTo(_RawParsedRow other) {
    return cardId == other.cardId &&
        fileDeckId == other.fileDeckId &&
        fileDeckName == other.fileDeckName &&
        front == other.front &&
        back == other.back &&
        listEquals(tags, other.tags);
  }
}

/// Read-only CSV column mapper and 6-category import conflict analyzer.
class DefaultCsvImportAnalyzer implements CsvImportAnalyzer {
  const DefaultCsvImportAnalyzer(this._deckRepository);

  final DeckRepository _deckRepository;

  static final RegExp _headerStripPattern = RegExp(r'[_\-\s]+');
  static final RegExp _tagSplitPattern = RegExp(r'[;；,，、|]');

  static const Set<String> _cardIdAliases = <String>{
    'cardid',
    'id',
    '卡片id',
  };

  static const Set<String> _deckIdAliases = <String>{
    'deckid',
    '卡组id',
  };

  static const Set<String> _deckNameAliases = <String>{
    'deck',
    'deckname',
    'category',
    '卡组',
    '卡组名',
    '牌组',
    '牌组名',
  };

  static const Set<String> _frontAliases = <String>{
    'front',
    'question',
    'term',
    'q',
    '正面',
    '题面',
    '问题',
  };

  static const Set<String> _backAliases = <String>{
    'back',
    'answer',
    'definition',
    'a',
    '背面',
    '答案',
    '释义',
  };

  static const Set<String> _tagsAliases = <String>{
    'tags',
    'tag',
    '标签',
  };

  @override
  CsvColumnMapping inferColumnMapping(
    List<List<String>> rows, {
    bool hasHeader = true,
  }) {
    if (rows.isEmpty) {
      return CsvColumnMapping(
        hasHeader: hasHeader,
        columnRoles: const <int, CsvFieldRole>{},
      );
    }

    if (!hasHeader) {
      final maxColumns = rows.fold<int>(
        0,
        (prev, row) => row.length > prev ? row.length : prev,
      );
      final roles = <int, CsvFieldRole>{};
      for (var i = 0; i < maxColumns; i++) {
        if (i == 0) {
          roles[i] = CsvFieldRole.front;
        } else if (i == 1) {
          roles[i] = CsvFieldRole.back;
        } else if (i == 2) {
          roles[i] = CsvFieldRole.tags;
        } else {
          roles[i] = CsvFieldRole.ignore;
        }
      }
      return CsvColumnMapping(hasHeader: false, columnRoles: roles);
    }

    final header = rows.first;
    final assignedRoles = <CsvFieldRole>{};
    final roles = <int, CsvFieldRole>{};

    for (var i = 0; i < header.length; i++) {
      final candidate = _matchHeaderRole(header[i]);
      if (candidate != CsvFieldRole.ignore && assignedRoles.add(candidate)) {
        roles[i] = candidate;
      } else {
        roles[i] = CsvFieldRole.ignore;
      }
    }

    return CsvColumnMapping(hasHeader: true, columnRoles: roles);
  }

  CsvFieldRole _matchHeaderRole(String rawHeader) {
    final normalized = rawHeader
        .trim()
        .toLowerCase()
        .replaceAll(_headerStripPattern, '');
    if (normalized.isEmpty) {
      return CsvFieldRole.ignore;
    }
    if (_cardIdAliases.contains(normalized)) {
      return CsvFieldRole.cardId;
    }
    if (_deckIdAliases.contains(normalized)) {
      return CsvFieldRole.deckId;
    }
    if (_deckNameAliases.contains(normalized)) {
      return CsvFieldRole.deckName;
    }
    if (_frontAliases.contains(normalized)) {
      return CsvFieldRole.front;
    }
    if (_backAliases.contains(normalized)) {
      return CsvFieldRole.back;
    }
    if (_tagsAliases.contains(normalized)) {
      return CsvFieldRole.tags;
    }
    return CsvFieldRole.ignore;
  }

  @override
  List<String> parseTagsCell(String rawCell) {
    final trimmed = rawCell.trim();
    if (trimmed.isEmpty) {
      return const <String>[];
    }
    if (trimmed.startsWith('[')) {
      try {
        final Object? decoded = jsonDecode(trimmed);
        if (decoded is List<Object?> && decoded.every((e) => e is String)) {
          return normalizeTags(decoded.cast<String>());
        }
      } on FormatException {
        // Fall through to plain delimiter splitting when not valid JSON.
      }
    }
    return normalizeTags(trimmed.split(_tagSplitPattern));
  }

  @override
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
  }) async {
    final mapping =
        mappingOverride ?? inferColumnMapping(decoded.rows, hasHeader: true);
    final startRowIndex = mapping.hasHeader ? 1 : 0;

    if (decoded.rows.length <= startRowIndex) {
      return CsvImportPlan(
        sourceFileName: sourceFileName,
        encoding: decoded.usedEncoding,
        fellBackToGbk: decoded.fellBackToGbk,
        mapping: mapping,
        defaultTargetDeck: defaultTargetDeck,
        batchConflictResolution: batchConflictResolution,
        batchSuspectResolution: batchSuspectResolution,
        syncDeckOnOverwrite: syncDeckOnOverwrite,
        skipErrorItems: skipErrorItems,
        items: const <CsvImportItem>[],
      );
    }

    final cardIdIdx = mapping.indexOfRole(CsvFieldRole.cardId);
    final deckIdIdx = mapping.indexOfRole(CsvFieldRole.deckId);
    final deckNameIdx = mapping.indexOfRole(CsvFieldRole.deckName);
    final frontIdx = mapping.indexOfRole(CsvFieldRole.front);
    final backIdx = mapping.indexOfRole(CsvFieldRole.back);
    final tagsIdx = mapping.indexOfRole(CsvFieldRole.tags);

    final parsedRows = <_RawParsedRow>[];
    final csvCardIds = <String>{};

    for (var i = startRowIndex; i < decoded.rows.length; i++) {
      final row = decoded.rows[i];
      final recIdx = i - startRowIndex + 1;
      final lineNum = i < decoded.rowLineNumbers.length
          ? decoded.rowLineNumbers[i]
          : (i + 1);

      final rawCardId = _cellAt(row, cardIdIdx).trim();
      final cardId = rawCardId.isEmpty ? null : rawCardId;
      if (cardId != null) {
        csvCardIds.add(cardId);
      }

      final rawDeckId = _cellAt(row, deckIdIdx).trim();
      final fileDeckId = rawDeckId.isEmpty ? null : rawDeckId;

      final rawDeckName = _cellAt(row, deckNameIdx).trim();
      final fileDeckName = rawDeckName.isEmpty ? null : rawDeckName;

      final front = _cellAt(row, frontIdx);
      final back = _cellAt(row, backIdx);
      final tags = tagsIdx != null
          ? parseTagsCell(_cellAt(row, tagsIdx))
          : const <String>[];

      parsedRows.add(
        _RawParsedRow(
          recordIndex: recIdx,
          lineNumber: lineNum,
          cardId: cardId,
          fileDeckId: fileDeckId,
          fileDeckName: fileDeckName,
          front: front,
          back: back,
          tags: tags,
        ),
      );
    }

    final localDecks = await _deckRepository.listDeckSummaries();
    final decksById = <String, DeckSummary>{
      for (final deck in localDecks) deck.id: deck,
    };

    DeckSummary? findLocalDeckByName(String name) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) {
        return null;
      }
      for (final deck in localDecks) {
        if (deck.name.trim() == trimmed) {
          return deck;
        }
      }
      final lower = trimmed.toLowerCase();
      for (final deck in localDecks) {
        if (deck.name.trim().toLowerCase() == lower) {
          return deck;
        }
      }
      return null;
    }

    final localCardsById = <String, Flashcard>{};
    if (csvCardIds.isNotEmpty) {
      final fetched = await _deckRepository.getCardsByIds(csvCardIds);
      for (final card in fetched) {
        localCardsById[card.id] = card;
      }
    }

    // Group non-empty card_id occurrences to detect in-file contradictions or
    // merge completely identical duplicate rows.
    final rowsByCardId = <String, List<_RawParsedRow>>{};
    for (final row in parsedRows) {
      final cid = row.cardId;
      if (cid != null) {
        rowsByCardId.putIfAbsent(cid, () => <_RawParsedRow>[]).add(row);
      }
    }

    final duplicateIdErrorGroups = <String, List<_RawParsedRow>>{};
    final deduplicatedDroppedRecords = <int>{};
    for (final entry in rowsByCardId.entries) {
      final group = entry.value;
      if (group.length <= 1) {
        continue;
      }
      final first = group.first;
      final allValidAndIdentical =
          !first.hasMissingRequiredFields &&
          group.skip(1).every(
                (r) =>
                    !r.hasMissingRequiredFields &&
                    first.isIdenticalInFileTo(r),
              );
      if (allValidAndIdentical) {
        for (var i = 1; i < group.length; i++) {
          deduplicatedDroppedRecords.add(group[i].recordIndex);
        }
      } else {
        duplicateIdErrorGroups[entry.key] = group;
      }
    }

    // Detect same-name / different-deck_id conflicts across active rows.
    final sameNameDeckConflicts = <String, CsvSameNameDeckConflict>{};
    for (final row in parsedRows) {
      if (deduplicatedDroppedRecords.contains(row.recordIndex) ||
          row.hasMissingRequiredFields ||
          (row.cardId != null &&
              duplicateIdErrorGroups.containsKey(row.cardId))) {
        continue;
      }
      final fDeckId = row.fileDeckId;
      final fDeckName = row.fileDeckName;
      if (fDeckId != null &&
          fDeckName != null &&
          !decksById.containsKey(fDeckId) &&
          !sameNameDeckConflicts.containsKey(fDeckId)) {
        final localSameName = findLocalDeckByName(fDeckName);
        if (localSameName != null && localSameName.id != fDeckId) {
          final resolution =
              sameNameResolutions[fDeckId] ??
              sameNameResolutions[fDeckName] ??
              SameNameDeckResolution.unresolved;
          sameNameDeckConflicts[fDeckId] = CsvSameNameDeckConflict(
            fileDeckId: fDeckId,
            deckName: fDeckName,
            localDeckId: localSameName.id,
            localDeckName: localSameName.name,
            resolution: resolution,
          );
        }
      }
    }

    final fallbackFileDeckName = _fallbackDeckNameFromFileName(sourceFileName);

    ({String? deckId, String? deckName, bool specifiedByCsvRow})
    resolveCsvRowDeck(_RawParsedRow row) {
      final fDeckId = row.fileDeckId;
      final fDeckName = row.fileDeckName;

      if (fDeckId != null) {
        final existingById = decksById[fDeckId];
        if (existingById != null) {
          return (
            deckId: existingById.id,
            deckName: existingById.name,
            specifiedByCsvRow: true,
          );
        }
        final conflict = sameNameDeckConflicts[fDeckId];
        if (conflict != null) {
          if (conflict.resolution == SameNameDeckResolution.mergeIntoLocalDeck) {
            return (
              deckId: conflict.localDeckId,
              deckName: conflict.localDeckName,
              specifiedByCsvRow: true,
            );
          }
          return (
            deckId: fDeckId,
            deckName: fDeckName,
            specifiedByCsvRow: true,
          );
        }
        return (
          deckId: fDeckId,
          deckName: fDeckName ?? fallbackFileDeckName,
          specifiedByCsvRow: true,
        );
      }

      if (fDeckName != null) {
        final existingByName = findLocalDeckByName(fDeckName);
        if (existingByName != null) {
          return (
            deckId: existingByName.id,
            deckName: existingByName.name,
            specifiedByCsvRow: true,
          );
        }
        return (deckId: null, deckName: fDeckName, specifiedByCsvRow: true);
      }

      if (defaultTargetDeck != null) {
        final defId = defaultTargetDeck.deckId?.trim();
        if (defId != null && defId.isNotEmpty) {
          final existing = decksById[defId];
          return (
            deckId: defId,
            deckName: existing?.name ?? defaultTargetDeck.deckName.trim(),
            specifiedByCsvRow: false,
          );
        }
        final defName = defaultTargetDeck.deckName.trim();
        if (defName.isNotEmpty) {
          if (!defaultTargetDeck.createIfMissing) {
            final existing = findLocalDeckByName(defName);
            if (existing != null) {
              return (
                deckId: existing.id,
                deckName: existing.name,
                specifiedByCsvRow: false,
              );
            }
          }
          return (deckId: null, deckName: defName, specifiedByCsvRow: false);
        }
      }

      return (deckId: null, deckName: null, specifiedByCsvRow: false);
    }

    // Preload local cards for any existing local deck targeted by rows without
    // card_id so same-deck frontNorm duplicate detection stays read-only & exact.
    final localDeckIdsNeedingCards = <String>{};
    for (final row in parsedRows) {
      if (deduplicatedDroppedRecords.contains(row.recordIndex)) {
        continue;
      }
      if (row.cardId == null && !row.hasMissingRequiredFields) {
        final target = resolveCsvRowDeck(row);
        final targetId = target.deckId;
        if (targetId != null && decksById.containsKey(targetId)) {
          localDeckIdsNeedingCards.add(targetId);
        }
      }
    }

    final localCardsByDeckAndFrontNorm = <String, Map<String, Flashcard>>{};
    for (final deckId in localDeckIdsNeedingCards) {
      final cards = await _deckRepository.listCardsInDeck(deckId);
      final frontMap = <String, Flashcard>{};
      for (final card in cards) {
        frontMap.putIfAbsent(card.frontNorm, () => card);
      }
      localCardsByDeckAndFrontNorm[deckId] = frontMap;
    }

    final inFileSeenFrontNormsByDeckKey = <String, Set<String>>{};

    String deckScopeKey(String? deckId, String? deckName) {
      if (deckId != null && deckId.isNotEmpty) {
        return 'id:$deckId';
      }
      final trimmedName = deckName?.trim() ?? '';
      if (trimmedName.isNotEmpty) {
        return 'name:${trimmedName.toLowerCase()}';
      }
      return '__unassigned__';
    }

    final items = <CsvImportItem>[];

    for (final row in parsedRows) {
      if (deduplicatedDroppedRecords.contains(row.recordIndex)) {
        continue;
      }

      final recIdx = row.recordIndex;
      final conflictOverride = itemConflictOverrides[recIdx];
      final suspectOverride = itemSuspectOverrides[recIdx];
      final target = resolveCsvRowDeck(row);

      final cid = row.cardId;
      if (cid != null && duplicateIdErrorGroups.containsKey(cid)) {
        final group = duplicateIdErrorGroups[cid]!;
        final partnerRecords = <int>[
          for (final other in group)
            if (other.recordIndex != recIdx) other.recordIndex,
        ];
        final partnerLines = <int>[
          for (final other in group)
            if (other.recordIndex != recIdx) other.lineNumber,
        ];
        items.add(
          CsvImportItem(
            recordIndex: recIdx,
            lineNumber: row.lineNumber,
            category: CsvImportCategory.inFileDuplicateIdError,
            cardId: cid,
            fileDeckId: row.fileDeckId,
            fileDeckName: row.fileDeckName,
            resolvedDeckId: target.deckId,
            resolvedDeckName: target.deckName,
            front: row.front,
            back: row.back,
            tags: row.tags,
            conflictPartnerRecordIndices: partnerRecords,
            conflictPartnerLineNumbers: partnerLines,
            errorMessage:
                '文件内存在相同 card_id "$cid" 但内容不一致（冲突行：${partnerLines.join(", ")}）',
            individualConflictOverride: conflictOverride,
            individualSuspectOverride: suspectOverride,
          ),
        );
        continue;
      }

      if (row.hasMissingRequiredFields) {
        items.add(
          CsvImportItem(
            recordIndex: recIdx,
            lineNumber: row.lineNumber,
            category: CsvImportCategory.validationError,
            cardId: cid,
            fileDeckId: row.fileDeckId,
            fileDeckName: row.fileDeckName,
            resolvedDeckId: target.deckId,
            resolvedDeckName: target.deckName,
            front: row.front,
            back: row.back,
            tags: row.tags,
            errorMessage: row.validationErrorMessage,
            individualConflictOverride: conflictOverride,
            individualSuspectOverride: suspectOverride,
          ),
        );
        continue;
      }

      if (cid != null) {
        final localCard = localCardsById[cid];
        if (localCard == null) {
          final scopeKey = deckScopeKey(target.deckId, target.deckName);
          inFileSeenFrontNormsByDeckKey
              .putIfAbsent(scopeKey, () => <String>{})
              .add(normalizeCardFront(row.front));

          items.add(
            CsvImportItem(
              recordIndex: recIdx,
              lineNumber: row.lineNumber,
              category: CsvImportCategory.newCard,
              cardId: cid,
              fileDeckId: row.fileDeckId,
              fileDeckName: row.fileDeckName,
              resolvedDeckId: target.deckId,
              resolvedDeckName: target.deckName,
              front: row.front,
              back: row.back,
              tags: row.tags,
              individualConflictOverride: conflictOverride,
              individualSuspectOverride: suspectOverride,
            ),
          );
          continue;
        }

        final localDeckName = decksById[localCard.deckId]?.name;
        final crossDeckConflict =
            target.specifiedByCsvRow && target.deckId != localCard.deckId;
        final contentIdentical =
            row.front == localCard.front &&
            row.back == localCard.back &&
            encodeTagsJson(row.tags) == localCard.tagsJson;

        final isIdenticalSkip =
            contentIdentical && !(syncDeckOnOverwrite && crossDeckConflict);

        if (isIdenticalSkip) {
          items.add(
            CsvImportItem(
              recordIndex: recIdx,
              lineNumber: row.lineNumber,
              category: CsvImportCategory.identicalSkip,
              cardId: cid,
              fileDeckId: row.fileDeckId,
              fileDeckName: row.fileDeckName,
              resolvedDeckId: localCard.deckId,
              resolvedDeckName: localDeckName,
              front: row.front,
              back: row.back,
              tags: row.tags,
              localCard: localCard,
              crossDeckConflict: crossDeckConflict,
              individualConflictOverride: conflictOverride,
              individualSuspectOverride: suspectOverride,
            ),
          );
          continue;
        }

        final effectiveConflict = conflictOverride ?? batchConflictResolution;
        final followCsvDeck =
            crossDeckConflict &&
            syncDeckOnOverwrite &&
            effectiveConflict == ConflictResolution.overwriteLocal;

        final resolvedDeckId = followCsvDeck ? target.deckId : localCard.deckId;
        final resolvedDeckName = followCsvDeck
            ? target.deckName
            : localDeckName;

        final scopeKey = deckScopeKey(resolvedDeckId, resolvedDeckName);
        final effectiveFront =
            effectiveConflict == ConflictResolution.overwriteLocal
            ? row.front
            : localCard.front;
        inFileSeenFrontNormsByDeckKey
            .putIfAbsent(scopeKey, () => <String>{})
            .add(normalizeCardFront(effectiveFront));

        items.add(
          CsvImportItem(
            recordIndex: recIdx,
            lineNumber: row.lineNumber,
            category: CsvImportCategory.updateConflict,
            cardId: cid,
            fileDeckId: row.fileDeckId,
            fileDeckName: row.fileDeckName,
            resolvedDeckId: resolvedDeckId,
            resolvedDeckName: resolvedDeckName,
            front: row.front,
            back: row.back,
            tags: row.tags,
            localCard: localCard,
            crossDeckConflict: crossDeckConflict,
            individualConflictOverride: conflictOverride,
            individualSuspectOverride: suspectOverride,
          ),
        );
        continue;
      }

      // Row has no card_id: check target deck for existing or prior in-file
      // cards with identical normalized front text.
      final frontNorm = normalizeCardFront(row.front);
      final targetDeckId = target.deckId;
      final deckFrontMap = targetDeckId != null
          ? localCardsByDeckAndFrontNorm[targetDeckId]
          : null;
      final matchedLocalDup = deckFrontMap != null
          ? deckFrontMap[frontNorm]
          : null;
      final scopeKey = deckScopeKey(target.deckId, target.deckName);
      final seenInFile = inFileSeenFrontNormsByDeckKey.putIfAbsent(
        scopeKey,
        () => <String>{},
      );
      final isSuspect =
          matchedLocalDup != null || seenInFile.contains(frontNorm);
      seenInFile.add(frontNorm);

      items.add(
        CsvImportItem(
          recordIndex: recIdx,
          lineNumber: row.lineNumber,
          category: isSuspect
              ? CsvImportCategory.duplicateFrontSuspect
              : CsvImportCategory.newCard,
          fileDeckId: row.fileDeckId,
          fileDeckName: row.fileDeckName,
          resolvedDeckId: target.deckId,
          resolvedDeckName: target.deckName,
          front: row.front,
          back: row.back,
          tags: row.tags,
          localCard: matchedLocalDup,
          individualConflictOverride: conflictOverride,
          individualSuspectOverride: suspectOverride,
        ),
      );
    }

    return CsvImportPlan(
      sourceFileName: sourceFileName,
      encoding: decoded.usedEncoding,
      fellBackToGbk: decoded.fellBackToGbk,
      mapping: mapping,
      defaultTargetDeck: defaultTargetDeck,
      sameNameDeckConflicts: sameNameDeckConflicts,
      batchConflictResolution: batchConflictResolution,
      batchSuspectResolution: batchSuspectResolution,
      syncDeckOnOverwrite: syncDeckOnOverwrite,
      skipErrorItems: skipErrorItems,
      items: items,
    );
  }

  String _cellAt(List<String> row, int? colIdx) {
    if (colIdx == null || colIdx < 0 || colIdx >= row.length) {
      return '';
    }
    return row[colIdx];
  }

  String _fallbackDeckNameFromFileName(String sourceFileName) {
    var base = sourceFileName.trim();
    final lastSlash = base.lastIndexOf('/');
    final lastBackslash = base.lastIndexOf(r'\');
    final sep = lastSlash > lastBackslash ? lastSlash : lastBackslash;
    if (sep >= 0 && sep + 1 < base.length) {
      base = base.substring(sep + 1);
    }
    final lower = base.toLowerCase();
    if (lower.endsWith('.csv') && base.length > 4) {
      base = base.substring(0, base.length - 4);
    } else if (lower.endsWith('.txt') && base.length > 4) {
      base = base.substring(0, base.length - 4);
    }
    final trimmed = base.trim();
    return trimmed.isEmpty ? '导入卡组' : trimmed;
  }
}
