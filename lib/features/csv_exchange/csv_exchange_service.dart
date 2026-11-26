import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/clock/clock.dart';
import '../../core/contracts/contracts.dart';
import '../../core/database/app_database.dart';
import '../../core/models/models.dart';
import 'rfc4180_csv_codec.dart';

/// Maximum number of bind variables per `IN (...)` batch query in SQLite.
const int _kSqliteMaxVariableChunk = 500;

/// Drift-backed implementation of [CsvExchangeService] providing standard
/// 6-column UTF-8 BOM export and single-transaction atomic CSV import.
class DriftCsvExchangeService implements CsvExchangeService {
  DriftCsvExchangeService({
    required this._db,
    this._codec = const Rfc4180CsvCodec(),
    this._clock = const SystemClock(),
    this._reviewRepositoryResolver,
    this._onCardsChanged,
    this._uuid = const Uuid(),
    @visibleForTesting this._debugBeforeItemWrite,
  });

  final AppDatabase _db;
  final CsvCodec _codec;
  final Clock _clock;
  final ReviewRepository? Function()? _reviewRepositoryResolver;
  final Future<void> Function(Set<String> affectedCardIds)? _onCardsChanged;
  final Uuid _uuid;
  final FutureOr<void> Function(int itemIndex, CsvImportItem item)?
  _debugBeforeItemWrite;

  @override
  Future<Uint8List> exportDeckCsv(String deckId) async {
    final trimmedDeckId = deckId.trim();
    if (trimmedDeckId.isEmpty) {
      throw ArgumentError.value(deckId, 'deckId', 'Deck ID cannot be empty');
    }

    final deck = await (_db.select(
      _db.decks,
    )..where((d) => d.id.equals(trimmedDeckId))).getSingleOrNull();
    if (deck == null) {
      throw StateError('Deck not found: $trimmedDeckId');
    }

    final cards =
        await (_db.select(_db.cards)
              ..where((c) => c.deckId.equals(trimmedDeckId))
              ..orderBy(<OrderClauseGenerator<$CardsTable>>[
                (c) => OrderingTerm.asc(c.sortOrder),
                (c) => OrderingTerm.asc(c.createdAtMs),
                (c) => OrderingTerm.asc(c.id),
              ]))
            .get();

    final rows = <List<String>>[
      kStandardCsvHeaders,
      for (final card in cards)
        <String>[
          card.id,
          card.deckId,
          deck.name,
          card.front,
          card.back,
          encodeTagsJson(decodeTagsJson(card.tagsJson)),
        ],
    ];

    return _codec.encodeCsvRows(rows, includeUtf8Bom: true);
  }

  @override
  Future<Uint8List> exportCardsCsv(Iterable<String> cardIds) async {
    final orderedUniqueIds = <String>[];
    final seenIds = <String>{};
    for (final rawId in cardIds) {
      final id = rawId.trim();
      if (id.isNotEmpty && seenIds.add(id)) {
        orderedUniqueIds.add(id);
      }
    }

    if (orderedUniqueIds.isEmpty) {
      return _codec.encodeCsvRows(
        const <List<String>>[kStandardCsvHeaders],
        includeUtf8Bom: true,
      );
    }

    final cardsById = <String, CardRow>{};
    final deckIds = <String>{};
    for (final chunk in _chunkList(orderedUniqueIds, _kSqliteMaxVariableChunk)) {
      final fetchedCards = await (_db.select(
        _db.cards,
      )..where((c) => c.id.isIn(chunk))).get();
      for (final card in fetchedCards) {
        cardsById[card.id] = card;
        deckIds.add(card.deckId);
      }
    }

    final deckNamesById = <String, String>{};
    if (deckIds.isNotEmpty) {
      for (final chunk in _chunkList(
        deckIds.toList(growable: false),
        _kSqliteMaxVariableChunk,
      )) {
        final fetchedDecks = await (_db.select(
          _db.decks,
        )..where((d) => d.id.isIn(chunk))).get();
        for (final deck in fetchedDecks) {
          deckNamesById[deck.id] = deck.name;
        }
      }
    }

    final rows = <List<String>>[
      kStandardCsvHeaders,
      for (final id in orderedUniqueIds)
        if (cardsById[id] case final CardRow card)
          <String>[
            card.id,
            card.deckId,
            deckNamesById[card.deckId] ?? '',
            card.front,
            card.back,
            encodeTagsJson(decodeTagsJson(card.tagsJson)),
          ],
    ];

    return _codec.encodeCsvRows(rows, includeUtf8Bom: true);
  }

  @override
  Future<CsvImportCommitResult> commitImportPlan(CsvImportPlan plan) async {
    if (!plan.canCommit) {
      throw StateError(_describeUncommittablePlan(plan));
    }

    final outcome =
        await _db.transaction<
          ({CsvImportCommitResult result, Set<String> updatedCardIds})
        >(() async {
          final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
          final initialDecks = await (_db.select(
            _db.decks,
          )..orderBy(<OrderClauseGenerator<$DecksTable>>[
            (d) => OrderingTerm.asc(d.sortOrder),
            (d) => OrderingTerm.asc(d.createdAtMs),
          ])).get();

          final decksById = <String, DeckRow>{
            for (final deck in initialDecks) deck.id: deck,
          };
          var nextDeckSortOrder = initialDecks.isEmpty
              ? 0
              : (initialDecks.map((d) => d.sortOrder).reduce(math.max) + 1);

          final createdDeckIds = <String>[];
          final createdDeckIdByNameKey = <String, String>{};
          final nextCardSortOrderByDeckId = <String, int>{};
          final touchedCountByDeckId = <String, int>{};
          final updatedCardIds = <String>{};

          var insertedCount = 0;
          var updatedCount = 0;
          var skippedCount = 0;
          String? fallbackExistingDeckId;

          DeckRow? findInitialDeckByName(String rawName) {
            final trimmed = rawName.trim();
            if (trimmed.isEmpty) {
              return null;
            }
            for (final deck in initialDecks) {
              if (deck.name.trim() == trimmed) {
                return deck;
              }
            }
            final lower = trimmed.toLowerCase();
            for (final deck in initialDecks) {
              if (deck.name.trim().toLowerCase() == lower) {
                return deck;
              }
            }
            return null;
          }

          Future<int> takeNextCardSortOrder(String deckId) async {
            final cached = nextCardSortOrderByDeckId[deckId];
            if (cached != null) {
              nextCardSortOrderByDeckId[deckId] = cached + 1;
              return cached;
            }
            final row = await _db
                .customSelect(
                  'SELECT COALESCE(MAX(sort_order) + 1, 0) AS next_order '
                  'FROM cards WHERE deck_id = ?',
                  variables: <Variable<Object>>[Variable.withString(deckId)],
                  readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
                    _db.cards,
                  },
                )
                .getSingle();
            final nextOrder = row.read<int>('next_order');
            nextCardSortOrderByDeckId[deckId] = nextOrder + 1;
            return nextOrder;
          }

          Future<String> createDeckInTransaction({
            required String name,
            String? fixedId,
          }) async {
            final trimmedName = name.trim();
            if (trimmedName.isEmpty) {
              throw StateError('Target deck name cannot be empty');
            }
            final trimmedFixedId = fixedId?.trim();
            final id = (trimmedFixedId != null && trimmedFixedId.isNotEmpty)
                ? trimmedFixedId
                : _uuid.v4();
            final sortOrder = nextDeckSortOrder++;

            await _db.into(_db.decks).insert(
              DecksCompanion.insert(
                id: id,
                name: trimmedName,
                description: const Value<String>(''),
                sortOrder: Value<int>(sortOrder),
                createdAtMs: nowMs,
                updatedAtMs: nowMs,
              ),
            );

            decksById[id] = DeckRow(
              id: id,
              name: trimmedName,
              description: '',
              sortOrder: sortOrder,
              createdAtMs: nowMs,
              updatedAtMs: nowMs,
            );
            createdDeckIds.add(id);
            nextCardSortOrderByDeckId[id] = 0;
            return id;
          }

          Future<String> ensureTargetDeckForItem(CsvImportItem item) async {
            final fDeckId = _nonEmptyOrNull(item.fileDeckId);
            final fDeckName = _nonEmptyOrNull(item.fileDeckName);
            final rDeckId = _nonEmptyOrNull(item.resolvedDeckId);
            final rDeckName = _nonEmptyOrNull(item.resolvedDeckName);

            if (fDeckId != null) {
              if (decksById.containsKey(fDeckId)) {
                return fDeckId;
              }
              final sameNameConflict = plan.sameNameDeckConflicts[fDeckId];
              if (sameNameConflict != null) {
                switch (sameNameConflict.resolution) {
                  case SameNameDeckResolution.unresolved:
                    throw StateError(
                      'Unresolved same-name deck conflict for $fDeckId',
                    );
                  case SameNameDeckResolution.mergeIntoLocalDeck:
                    final localId = sameNameConflict.localDeckId.trim();
                    if (!decksById.containsKey(localId)) {
                      throw StateError('Local target deck not found: $localId');
                    }
                    return localId;
                  case SameNameDeckResolution.createSeparateWithFileId:
                    final targetName =
                        _nonEmptyOrNull(sameNameConflict.deckName) ??
                        fDeckName ??
                        rDeckName ??
                        _fallbackDeckNameFromFileName(plan.sourceFileName);
                    return createDeckInTransaction(
                      name: targetName,
                      fixedId: fDeckId,
                    );
                }
              }

              final targetName =
                  fDeckName ??
                  rDeckName ??
                  _fallbackDeckNameFromFileName(plan.sourceFileName);
              return createDeckInTransaction(
                name: targetName,
                fixedId: fDeckId,
              );
            }

            if (rDeckId != null) {
              if (decksById.containsKey(rDeckId)) {
                return rDeckId;
              }
              if (rDeckName != null) {
                return createDeckInTransaction(
                  name: rDeckName,
                  fixedId: rDeckId,
                );
              }
              throw StateError('Target deck not found: $rDeckId');
            }

            if (fDeckName != null) {
              final key = fDeckName.toLowerCase();
              final created = createdDeckIdByNameKey[key];
              if (created != null) {
                return created;
              }
              final existing = findInitialDeckByName(fDeckName);
              if (existing != null) {
                return existing.id;
              }
              final newId = await createDeckInTransaction(name: fDeckName);
              createdDeckIdByNameKey[key] = newId;
              return newId;
            }

            if (rDeckName != null) {
              final key = rDeckName.toLowerCase();
              final created = createdDeckIdByNameKey[key];
              if (created != null) {
                return created;
              }
              final forceCreate =
                  plan.defaultTargetDeck != null &&
                  plan.defaultTargetDeck!.createIfMissing &&
                  plan.defaultTargetDeck!.deckName.trim().toLowerCase() == key;
              if (!forceCreate) {
                final existing = findInitialDeckByName(rDeckName);
                if (existing != null) {
                  return existing.id;
                }
              }
              final newId = await createDeckInTransaction(name: rDeckName);
              createdDeckIdByNameKey[key] = newId;
              return newId;
            }

            final defaultDeck = plan.defaultTargetDeck;
            if (defaultDeck != null) {
              final defId = _nonEmptyOrNull(defaultDeck.deckId);
              final defName = _nonEmptyOrNull(defaultDeck.deckName);
              if (defId != null) {
                if (decksById.containsKey(defId)) {
                  return defId;
                }
                if (defName != null) {
                  return createDeckInTransaction(
                    name: defName,
                    fixedId: defId,
                  );
                }
                throw StateError('Default target deck not found: $defId');
              }
              if (defName != null) {
                final key = defName.toLowerCase();
                final created = createdDeckIdByNameKey[key];
                if (created != null) {
                  return created;
                }
                if (!defaultDeck.createIfMissing) {
                  final existing = findInitialDeckByName(defName);
                  if (existing != null) {
                    return existing.id;
                  }
                }
                final newId = await createDeckInTransaction(name: defName);
                createdDeckIdByNameKey[key] = newId;
                return newId;
              }
            }

            throw StateError(
              'Missing target deck for CSV record #${item.recordIndex}',
            );
          }

          void recordDeckTouch(String deckId) {
            touchedCountByDeckId[deckId] =
                (touchedCountByDeckId[deckId] ?? 0) + 1;
          }

          void recordFallbackExistingDeck(CsvImportItem item) {
            if (fallbackExistingDeckId != null) {
              return;
            }
            final candidate =
                _nonEmptyOrNull(item.localCard?.deckId) ??
                _nonEmptyOrNull(item.resolvedDeckId);
            if (candidate != null && decksById.containsKey(candidate)) {
              fallbackExistingDeckId = candidate;
            }
          }

          Future<void> insertCardFromItem(
            CsvImportItem item, {
            String? explicitCardId,
          }) async {
            if (item.front.trim().isEmpty || item.back.trim().isEmpty) {
              throw ArgumentError(
                'Card front and back must not be blank (record #${item.recordIndex})',
              );
            }
            final targetDeckId = await ensureTargetDeckForItem(item);
            final candidateId = _nonEmptyOrNull(explicitCardId ?? item.cardId);
            final cardId = candidateId ?? _uuid.v4();
            final normalizedTags = normalizeTags(item.tags);
            final encodedTags = encodeTagsJson(normalizedTags);
            final frontNorm = normalizeCardFront(item.front);
            final sortOrder = await takeNextCardSortOrder(targetDeckId);

            await _db.into(_db.cards).insert(
              CardsCompanion.insert(
                id: cardId,
                deckId: targetDeckId,
                front: item.front,
                back: item.back,
                tagsJson: Value<String>(encodedTags),
                frontNorm: frontNorm,
                sortOrder: sortOrder,
                createdAtMs: nowMs,
                updatedAtMs: nowMs,
              ),
            );

            insertedCount++;
            recordDeckTouch(targetDeckId);
          }

          for (var i = 0; i < plan.items.length; i++) {
            final item = plan.items[i];

            if (item.isError) {
              if (!plan.skipErrorItems) {
                throw StateError(
                  'Cannot commit error item at line ${item.lineNumber} '
                  'when skipErrorItems is false',
                );
              }
              skippedCount++;
              continue;
            }

            switch (item.category) {
              case CsvImportCategory.identicalSkip:
                recordFallbackExistingDeck(item);
                skippedCount++;

              case CsvImportCategory.duplicateFrontSuspect:
                final resolution = item.effectiveSuspectResolution(
                  plan.batchSuspectResolution,
                );
                if (resolution == DuplicateSuspectResolution.skip) {
                  recordFallbackExistingDeck(item);
                  skippedCount++;
                } else {
                  if (_debugBeforeItemWrite != null) {
                    await _debugBeforeItemWrite(i, item);
                  }
                  await insertCardFromItem(item, explicitCardId: null);
                }

              case CsvImportCategory.newCard:
                if (_debugBeforeItemWrite != null) {
                  await _debugBeforeItemWrite(i, item);
                }
                await insertCardFromItem(item);

              case CsvImportCategory.updateConflict:
                final resolution = item.effectiveConflictResolution(
                  plan.batchConflictResolution,
                );
                if (resolution == ConflictResolution.keepLocal) {
                  recordFallbackExistingDeck(item);
                  skippedCount++;
                  break;
                }

                if (_debugBeforeItemWrite != null) {
                  await _debugBeforeItemWrite(i, item);
                }

                if (item.front.trim().isEmpty || item.back.trim().isEmpty) {
                  throw ArgumentError(
                    'Card front and back must not be blank (record #${item.recordIndex})',
                  );
                }

                final cid = _nonEmptyOrNull(item.cardId);
                final existingCard = cid == null
                    ? null
                    : await (_db.select(
                        _db.cards,
                      )..where((c) => c.id.equals(cid))).getSingleOrNull();

                if (existingCard == null) {
                  await insertCardFromItem(item, explicitCardId: cid);
                  break;
                }

                var targetDeckId = existingCard.deckId;
                if (plan.syncDeckOnOverwrite) {
                  final hasExplicitCsvDeck =
                      _nonEmptyOrNull(item.fileDeckId) != null ||
                      _nonEmptyOrNull(item.fileDeckName) != null ||
                      (item.crossDeckConflict &&
                          _nonEmptyOrNull(item.resolvedDeckId) != null);
                  if (hasExplicitCsvDeck) {
                    targetDeckId = await ensureTargetDeckForItem(item);
                  }
                }

                final normalizedTags = normalizeTags(item.tags);
                final encodedTags = encodeTagsJson(normalizedTags);
                final frontNorm = normalizeCardFront(item.front);
                final movingDeck = targetDeckId != existingCard.deckId;
                final nextSortOrder = movingDeck
                    ? Value<int>(await takeNextCardSortOrder(targetDeckId))
                    : const Value<int>.absent();

                await (_db.update(
                  _db.cards,
                )..where((c) => c.id.equals(existingCard.id))).write(
                  CardsCompanion(
                    deckId: movingDeck
                        ? Value<String>(targetDeckId)
                        : const Value<String>.absent(),
                    front: Value<String>(item.front),
                    back: Value<String>(item.back),
                    tagsJson: Value<String>(encodedTags),
                    frontNorm: Value<String>(frontNorm),
                    sortOrder: nextSortOrder,
                    updatedAtMs: Value<int>(nowMs),
                  ),
                );

                updatedCount++;
                updatedCardIds.add(existingCard.id);
                recordDeckTouch(targetDeckId);

              case CsvImportCategory.inFileDuplicateIdError:
              case CsvImportCategory.validationError:
                skippedCount++;
            }
          }

          String? primaryDeckId;
          if (touchedCountByDeckId.isNotEmpty) {
            var bestCount = -1;
            for (final entry in touchedCountByDeckId.entries) {
              if (entry.value > bestCount) {
                bestCount = entry.value;
                primaryDeckId = entry.key;
              }
            }
          } else {
            final defaultDeckId = _nonEmptyOrNull(plan.defaultTargetDeck?.deckId);
            if (defaultDeckId != null && decksById.containsKey(defaultDeckId)) {
              primaryDeckId = defaultDeckId;
            } else {
              primaryDeckId = fallbackExistingDeckId;
            }
          }

          return (
            result: CsvImportCommitResult(
              createdDeckIds: createdDeckIds,
              insertedCount: insertedCount,
              updatedCount: updatedCount,
              skippedCount: skippedCount,
              primaryDeckId: primaryDeckId,
            ),
            updatedCardIds: updatedCardIds,
          );
        });

    if (outcome.updatedCardIds.isNotEmpty) {
      await _notifyCardsChanged(outcome.updatedCardIds);
    }

    return outcome.result;
  }

  Future<void> _notifyCardsChanged(Set<String> affectedCardIds) async {
    if (affectedCardIds.isEmpty) {
      return;
    }
    final snapshot = Set<String>.unmodifiable(affectedCardIds);
    if (_onCardsChanged != null) {
      await _onCardsChanged(snapshot);
    }
    final reviewRepo = _reviewRepositoryResolver?.call();
    if (reviewRepo != null) {
      await reviewRepo.syncSessionAfterCardEditOrDelete(
        affectedCardIds: snapshot,
      );
    }
  }

  String _describeUncommittablePlan(CsvImportPlan plan) {
    if (plan.items.isEmpty) {
      return 'CSV 导入计划不包含任何可导入的数据记录';
    }
    if (plan.hasUnresolvedSameNameDeckConflict) {
      return 'CSV 导入计划存在尚未确认归属的同名不同 ID 卡组冲突';
    }
    if (plan.hasMissingTargetDeck) {
      return 'CSV 导入计划存在未指定目标卡组的记录';
    }
    if (plan.totalErrorCount > 0 && !plan.skipErrorItems) {
      return 'CSV 导入计划包含错误记录且未启用跳过错误项';
    }
    return 'CSV 导入计划当前不满足提交条件（无有效数据项）';
  }

  static String? _nonEmptyOrNull(String? value) {
    if (value == null) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _fallbackDeckNameFromFileName(String sourceFileName) {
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

  static List<List<T>> _chunkList<T>(List<T> items, int chunkSize) {
    final chunks = <List<T>>[];
    for (var i = 0; i < items.length; i += chunkSize) {
      final end = math.min(i + chunkSize, items.length);
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }
}
