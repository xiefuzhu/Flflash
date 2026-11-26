import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/clock/clock.dart';
import '../../core/contracts/contracts.dart';
import '../../core/database/app_database.dart';
import '../../core/models/models.dart';

/// SharedPreferences key storing the per-deck daily newly-introduced card limit.
const String kPrefDailyNewCardsPerDeck = 'daily_new_cards_per_deck';

/// Maximum number of bind variables per `IN (...)` batch query in SQLite.
const int _kSqliteMaxVariableChunk = 500;

/// Drift-backed SQLite implementation of [DeckRepository].
class DriftDeckRepository implements DeckRepository {
  DriftDeckRepository({
    required this._db,
    this._clock = const SystemClock(),
    this._prefs,
    this._dailyNewCardsPrefKey = kPrefDailyNewCardsPerDeck,
    this._dailyNewCardsLimitResolver,
    this._reviewRepositoryResolver,
    this._onCardsChanged,
    this._uuid = const Uuid(),
  });

  final AppDatabase _db;
  final Clock _clock;
  final SharedPreferences? _prefs;
  final String _dailyNewCardsPrefKey;
  final int Function()? _dailyNewCardsLimitResolver;
  final ReviewRepository? Function()? _reviewRepositoryResolver;
  final Future<void> Function(Set<String> affectedCardIds)? _onCardsChanged;
  final Uuid _uuid;

  final StreamController<void> _externalRefreshController =
      StreamController<void>.broadcast();

  /// Triggers active [watchDeckSummaries] listeners to recompute summaries
  /// when external state such as [SharedPreferences] quota settings changes.
  void notifyExternalChange() {
    if (!_externalRefreshController.isClosed) {
      _externalRefreshController.add(null);
    }
  }

  @override
  Stream<List<DeckSummary>> watchDeckSummaries({DateTime? now}) {
    return Stream<List<DeckSummary>>.multi((
      MultiStreamController<List<DeckSummary>> controller,
    ) {
      var running = false;
      var pending = false;
      var cancelled = false;

      Future<void> emitLatest() async {
        if (running || cancelled) {
          pending = true;
          return;
        }
        running = true;
        try {
          do {
            pending = false;
            final summaries = await listDeckSummaries(now: now);
            if (!cancelled && !controller.isClosed) {
              controller.add(summaries);
            }
          } while (pending && !cancelled && !controller.isClosed);
        } catch (error, stackTrace) {
          if (!cancelled && !controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        } finally {
          running = false;
        }
      }

      final dbSubscription = _db
          .customSelect(
            'SELECT 1',
            readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
              _db.decks,
              _db.cards,
              _db.cardReviewStates,
              _db.reviewLogs,
            },
          )
          .watch()
          .listen(
            (_) {
              unawaited(emitLatest());
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!cancelled && !controller.isClosed) {
                controller.addError(error, stackTrace);
              }
            },
          );

      final externalSubscription = _externalRefreshController.stream.listen((
        _,
      ) {
        unawaited(emitLatest());
      });

      controller.onCancel = () async {
        cancelled = true;
        await dbSubscription.cancel();
        await externalSubscription.cancel();
      };
    });
  }

  @override
  Future<List<DeckSummary>> listDeckSummaries({DateTime? now}) {
    return _queryDeckSummaries(now: now);
  }

  @override
  Future<DeckSummary?> getDeckSummary(String deckId, {DateTime? now}) async {
    final trimmedId = deckId.trim();
    if (trimmedId.isEmpty) {
      return null;
    }
    final list = await _queryDeckSummaries(deckId: trimmedId, now: now);
    return list.isEmpty ? null : list.first;
  }

  @override
  Future<DeckSummary> createDeck({
    required String name,
    String description = '',
    String? fixedId,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Deck name cannot be empty');
    }
    final trimmedDescription = description.trim();
    final trimmedFixedId = fixedId?.trim();
    final id = (trimmedFixedId != null && trimmedFixedId.isNotEmpty)
        ? trimmedFixedId
        : _uuid.v4();
    final refNow = _clock.now();
    final nowMs = refNow.toUtc().millisecondsSinceEpoch;

    await _db.transaction(() async {
      final nextOrder = await _nextDeckSortOrder();
      await _db.into(_db.decks).insert(
        DecksCompanion.insert(
          id: id,
          name: trimmedName,
          description: Value<String>(trimmedDescription),
          sortOrder: Value<int>(nextOrder),
          createdAtMs: nowMs,
          updatedAtMs: nowMs,
        ),
      );
    });

    final created = await getDeckSummary(id, now: refNow);
    if (created == null) {
      throw StateError('Failed to load newly created deck: $id');
    }
    return created;
  }

  @override
  Future<void> renameDeck({
    required String deckId,
    required String name,
    String? description,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Deck name cannot be empty');
    }
    final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;

    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.decks,
      )..where((d) => d.id.equals(deckId))).getSingleOrNull();
      if (existing == null) {
        throw StateError('Deck not found: $deckId');
      }
      await (_db.update(_db.decks)..where((d) => d.id.equals(deckId))).write(
        DecksCompanion(
          name: Value<String>(trimmedName),
          description: description != null
              ? Value<String>(description.trim())
              : const Value<String>.absent(),
          updatedAtMs: Value<int>(nowMs),
        ),
      );
    });
  }

  @override
  Future<void> deleteDeck(String deckId) async {
    final removedCardIds = await _db.transaction<Set<String>>(() async {
      final cardIdRows = await _db
          .customSelect(
            'SELECT id FROM cards WHERE deck_id = ?',
            variables: <Variable<Object>>[Variable.withString(deckId)],
            readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
              _db.cards,
            },
          )
          .get();
      final ids = cardIdRows.map((row) => row.read<String>('id')).toSet();

      final deletedDecks = await (_db.delete(
        _db.decks,
      )..where((d) => d.id.equals(deckId))).go();

      if (deletedDecks > 0) {
        _db.markTablesUpdated(<TableInfo<Table, Object?>>[
          _db.cards,
          _db.cardReviewStates,
          _db.reviewSessions,
          _db.reviewLogs,
        ]);
      }
      return ids;
    });

    if (removedCardIds.isNotEmpty) {
      await _notifyCardsChanged(removedCardIds);
    }
  }

  @override
  Stream<List<Flashcard>> watchCardsInDeck(
    String deckId, {
    String searchQuery = '',
    String? tagFilter,
  }) {
    return _cardsWithStateQuery(deckId).watch().map(
      (rows) => _filterCards(
        rows.map(_mapJoinedCardRow),
        searchQuery: searchQuery,
        tagFilter: tagFilter,
      ),
    );
  }

  @override
  Future<List<Flashcard>> listCardsInDeck(String deckId) async {
    final rows = await _cardsWithStateQuery(deckId).get();
    return List<Flashcard>.unmodifiable(rows.map(_mapJoinedCardRow));
  }

  @override
  Future<Flashcard?> getCardById(String cardId) async {
    if (cardId.isEmpty) {
      return null;
    }
    final row =
        await (_db.select(_db.cards).join(<Join<HasResultSet, Object?>>[
              leftOuterJoin(
                _db.cardReviewStates,
                _db.cardReviewStates.cardId.equalsExp(_db.cards.id),
              ),
            ])..where(_db.cards.id.equals(cardId)))
            .getSingleOrNull();
    return row == null ? null : _mapJoinedCardRow(row);
  }

  @override
  Future<List<Flashcard>> getCardsByIds(Iterable<String> cardIds) async {
    final orderedUniqueIds = <String>[];
    final seen = <String>{};
    for (final id in cardIds) {
      if (id.isNotEmpty && seen.add(id)) {
        orderedUniqueIds.add(id);
      }
    }
    if (orderedUniqueIds.isEmpty) {
      return const <Flashcard>[];
    }

    final byId = <String, Flashcard>{};
    for (final chunk in _chunkList(orderedUniqueIds, _kSqliteMaxVariableChunk)) {
      final rows =
          await (_db.select(_db.cards).join(<Join<HasResultSet, Object?>>[
                leftOuterJoin(
                  _db.cardReviewStates,
                  _db.cardReviewStates.cardId.equalsExp(_db.cards.id),
                ),
              ])..where(_db.cards.id.isIn(chunk)))
              .get();
      for (final row in rows) {
        final card = _mapJoinedCardRow(row);
        byId[card.id] = card;
      }
    }

    return List<Flashcard>.unmodifiable(<Flashcard>[
      for (final id in orderedUniqueIds)
        if (byId[id] case final Flashcard card) card,
    ]);
  }

  @override
  Future<List<String>> listTagsInDeck(String deckId) async {
    final rows = await _db
        .customSelect(
          'SELECT tags_json FROM cards '
          'WHERE deck_id = ? '
          'ORDER BY sort_order ASC, created_at_ms ASC, id ASC',
          variables: <Variable<Object>>[Variable.withString(deckId)],
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.cards,
          },
        )
        .get();

    final seen = <String>{};
    final result = <String>[];
    for (final row in rows) {
      final tags = decodeTagsJson(row.read<String>('tags_json'));
      for (final tag in tags) {
        if (seen.add(tag)) {
          result.add(tag);
        }
      }
    }
    return List<String>.unmodifiable(result);
  }

  @override
  Future<Flashcard> saveCard(SaveCardInput input) async {
    if (input.front.trim().isEmpty) {
      throw ArgumentError.value(
        input.front,
        'front',
        'Card front cannot be blank',
      );
    }
    if (input.back.trim().isEmpty) {
      throw ArgumentError.value(
        input.back,
        'back',
        'Card back cannot be blank',
      );
    }
    if (input.deckId.trim().isEmpty) {
      throw ArgumentError.value(
        input.deckId,
        'deckId',
        'Target deckId cannot be blank',
      );
    }

    final normalizedTags = normalizeTags(input.tags);
    final encodedTags = encodeTagsJson(normalizedTags);
    final frontNorm = normalizeCardFront(input.front);
    final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
    final requestedId = input.id?.trim();
    final hasRequestedId = requestedId != null && requestedId.isNotEmpty;

    var editedExisting = false;
    final savedCard = await _db.transaction<Flashcard>(() async {
      final deck = await (_db.select(
        _db.decks,
      )..where((d) => d.id.equals(input.deckId))).getSingleOrNull();
      if (deck == null) {
        throw StateError('Deck not found: ${input.deckId}');
      }

      final existing = hasRequestedId
          ? await (_db.select(
              _db.cards,
            )..where((c) => c.id.equals(requestedId))).getSingleOrNull()
          : null;

      if (existing != null) {
        editedExisting = true;
        await (_db.update(
          _db.cards,
        )..where((c) => c.id.equals(existing.id))).write(
          CardsCompanion(
            deckId: Value<String>(input.deckId),
            front: Value<String>(input.front),
            back: Value<String>(input.back),
            tagsJson: Value<String>(encodedTags),
            frontNorm: Value<String>(frontNorm),
            updatedAtMs: Value<int>(nowMs),
          ),
        );

        final stateRow = await (_db.select(
          _db.cardReviewStates,
        )..where((s) => s.cardId.equals(existing.id))).getSingleOrNull();

        return Flashcard(
          id: existing.id,
          deckId: input.deckId,
          front: input.front,
          back: input.back,
          tags: normalizedTags,
          frontNorm: frontNorm,
          sortOrder: existing.sortOrder,
          createdAtMs: existing.createdAtMs,
          updatedAtMs: nowMs,
          reviewState: stateRow == null ? null : _mapReviewStateRow(stateRow),
        );
      }

      final cardId = hasRequestedId ? requestedId : _uuid.v4();
      final nextOrder = await _nextCardSortOrder(input.deckId);
      await _db.into(_db.cards).insert(
        CardsCompanion.insert(
          id: cardId,
          deckId: input.deckId,
          front: input.front,
          back: input.back,
          tagsJson: Value<String>(encodedTags),
          frontNorm: frontNorm,
          sortOrder: nextOrder,
          createdAtMs: nowMs,
          updatedAtMs: nowMs,
        ),
      );

      return Flashcard(
        id: cardId,
        deckId: input.deckId,
        front: input.front,
        back: input.back,
        tags: normalizedTags,
        frontNorm: frontNorm,
        sortOrder: nextOrder,
        createdAtMs: nowMs,
        updatedAtMs: nowMs,
      );
    });

    if (editedExisting) {
      await _notifyCardsChanged(<String>{savedCard.id});
    }
    return savedCard;
  }

  @override
  Future<void> deleteCards(Set<String> cardIds) async {
    final cleanedIds = cardIds.where((id) => id.isNotEmpty).toList();
    if (cleanedIds.isEmpty) {
      return;
    }

    final deletedIds = await _db.transaction<Set<String>>(() async {
      final existingIds = <String>{};
      for (final chunk in _chunkList(cleanedIds, _kSqliteMaxVariableChunk)) {
        final rows = await (_db.select(
          _db.cards,
        )..where((c) => c.id.isIn(chunk))).get();
        for (final row in rows) {
          existingIds.add(row.id);
        }
      }
      if (existingIds.isEmpty) {
        return const <String>{};
      }

      for (final chunk in _chunkList(
        existingIds.toList(growable: false),
        _kSqliteMaxVariableChunk,
      )) {
        await (_db.delete(_db.cards)..where((c) => c.id.isIn(chunk))).go();
      }

      _db.markTablesUpdated(<TableInfo<Table, Object?>>[
        _db.cardReviewStates,
        _db.reviewLogs,
      ]);
      return existingIds;
    });

    if (deletedIds.isNotEmpty) {
      await _notifyCardsChanged(deletedIds);
    }
  }

  @override
  Future<void> moveCardsToDeck(
    Set<String> cardIds,
    String targetDeckId,
  ) async {
    final cleanedIds = cardIds.where((id) => id.isNotEmpty).toList();
    if (cleanedIds.isEmpty) {
      return;
    }
    if (targetDeckId.trim().isEmpty) {
      throw ArgumentError.value(
        targetDeckId,
        'targetDeckId',
        'Target deckId cannot be blank',
      );
    }

    final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
    final movedIds = await _db.transaction<Set<String>>(() async {
      final targetDeck = await (_db.select(
        _db.decks,
      )..where((d) => d.id.equals(targetDeckId))).getSingleOrNull();
      if (targetDeck == null) {
        throw StateError('Target deck not found: $targetDeckId');
      }

      final candidates = <CardRow>[];
      for (final chunk in _chunkList(cleanedIds, _kSqliteMaxVariableChunk)) {
        final rows = await (_db.select(_db.cards)
              ..where(
                (c) =>
                    c.id.isIn(chunk) & c.deckId.isNotValue(targetDeckId),
              ))
            .get();
        candidates.addAll(rows);
      }
      if (candidates.isEmpty) {
        return const <String>{};
      }

      candidates.sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) {
          return byOrder;
        }
        final byCreated = a.createdAtMs.compareTo(b.createdAtMs);
        if (byCreated != 0) {
          return byCreated;
        }
        return a.id.compareTo(b.id);
      });

      var nextOrder = await _nextCardSortOrder(targetDeckId);
      final moved = <String>{};
      for (final card in candidates) {
        await (_db.update(
          _db.cards,
        )..where((c) => c.id.equals(card.id))).write(
          CardsCompanion(
            deckId: Value<String>(targetDeckId),
            sortOrder: Value<int>(nextOrder++),
            updatedAtMs: Value<int>(nowMs),
          ),
        );
        moved.add(card.id);
      }
      return moved;
    });

    if (movedIds.isNotEmpty) {
      await _notifyCardsChanged(movedIds);
    }
  }

  Future<List<DeckSummary>> _queryDeckSummaries({
    String? deckId,
    DateTime? now,
  }) async {
    final refNow = now ?? _clock.now();
    final nowMs = refNow.toUtc().millisecondsSinceEpoch;
    final logicalStartLocal = _logicalDayStartLocal(refNow);
    final logicalDayStartMs = logicalStartLocal.toUtc().millisecondsSinceEpoch;
    final nextLogicalDayStartMs = DateTime(
      logicalStartLocal.year,
      logicalStartLocal.month,
      logicalStartLocal.day + 1,
      kLogicalDayRolloverHour,
    ).toUtc().millisecondsSinceEpoch;
    final dailyLimit = await _resolveDailyNewLimit();

    final whereClause = deckId != null ? 'WHERE d.id = ? ' : '';
    final sql =
        'SELECT '
        '  d.id AS id, '
        '  d.name AS name, '
        '  d.description AS description, '
        '  d.sort_order AS sort_order, '
        '  d.created_at_ms AS created_at_ms, '
        '  d.updated_at_ms AS updated_at_ms, '
        '  COALESCE(cs.total_cards, 0) AS total_cards, '
        '  COALESCE(cs.learning_count, 0) AS learning_count, '
        '  COALESCE(cs.due_graduated_count, 0) AS due_graduated_count, '
        '  COALESCE(cs.new_card_count, 0) AS new_card_count, '
        '  cs.next_due_at_ms AS next_due_at_ms, '
        '  COALESCE(intro.introduced_today, 0) AS introduced_today '
        'FROM decks d '
        'LEFT JOIN ( '
        '  SELECT '
        '    c.deck_id AS deck_id, '
        '    COUNT(c.id) AS total_cards, '
        '    SUM(CASE WHEN s.card_id IS NOT NULL AND s.learning_remaining > 0 '
        '      THEN 1 ELSE 0 END) AS learning_count, '
        '    SUM(CASE WHEN s.card_id IS NOT NULL AND s.learning_remaining = 0 '
        '      AND s.due_at_ms <= ? THEN 1 ELSE 0 END) AS due_graduated_count, '
        '    SUM(CASE WHEN s.card_id IS NULL THEN 1 ELSE 0 END) AS new_card_count, '
        '    MIN(CASE WHEN s.card_id IS NOT NULL AND s.learning_remaining = 0 '
        '      AND s.due_at_ms > ? THEN s.due_at_ms ELSE NULL END) AS next_due_at_ms '
        '  FROM cards c '
        '  LEFT JOIN card_review_states s ON s.card_id = c.id '
        '  GROUP BY c.deck_id '
        ') cs ON cs.deck_id = d.id '
        'LEFT JOIN ( '
        '  SELECT '
        '    c.deck_id AS deck_id, '
        '    COUNT(DISTINCT l.card_id) AS introduced_today '
        '  FROM review_logs l '
        '  INNER JOIN cards c ON c.id = l.card_id '
        '  WHERE l.is_practice = 0 '
        "    AND l.phase = 'new' "
        '    AND l.reviewed_at_ms >= ? '
        '    AND l.reviewed_at_ms < ? '
        '  GROUP BY c.deck_id '
        ') intro ON intro.deck_id = d.id '
        '$whereClause'
        'ORDER BY d.sort_order ASC, d.created_at_ms ASC, d.id ASC';

    final variables = <Variable<Object>>[
      Variable.withInt(nowMs),
      Variable.withInt(nowMs),
      Variable.withInt(logicalDayStartMs),
      Variable.withInt(nextLogicalDayStartMs),
      if (deckId != null) Variable.withString(deckId),
    ];

    final rows = await _db
        .customSelect(
          sql,
          variables: variables,
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.decks,
            _db.cards,
            _db.cardReviewStates,
            _db.reviewLogs,
          },
        )
        .get();

    return List<DeckSummary>.unmodifiable(
      rows.map((row) {
        final learningCount = row.read<int>('learning_count');
        final dueGraduatedCount = row.read<int>('due_graduated_count');
        final introducedToday = row.read<int>('introduced_today');
        return DeckSummary(
          id: row.read<String>('id'),
          name: row.read<String>('name'),
          description: row.read<String>('description'),
          sortOrder: row.read<int>('sort_order'),
          totalCards: row.read<int>('total_cards'),
          learningCount: learningCount,
          dueGraduatedCount: dueGraduatedCount,
          dueReviewCount: learningCount + dueGraduatedCount,
          newCardCount: row.read<int>('new_card_count'),
          remainingDailyNewQuota: math.max(0, dailyLimit - introducedToday),
          nextDueAtMs: row.readNullable<int>('next_due_at_ms'),
          createdAtMs: row.read<int>('created_at_ms'),
          updatedAtMs: row.read<int>('updated_at_ms'),
        );
      }),
    );
  }

  Future<int> _resolveDailyNewLimit() async {
    if (_dailyNewCardsLimitResolver != null) {
      return _dailyNewCardsLimitResolver().clamp(
        kMinDailyNewCardsPerDeck,
        kMaxDailyNewCardsPerDeck,
      );
    }
    final fromPrefs = _prefs?.getInt(_dailyNewCardsPrefKey);
    if (fromPrefs != null) {
      return fromPrefs.clamp(
        kMinDailyNewCardsPerDeck,
        kMaxDailyNewCardsPerDeck,
      );
    }
    final reviewRepo = _reviewRepositoryResolver?.call();
    if (reviewRepo != null) {
      try {
        final fromRepo = await reviewRepo.getDailyNewCardsPerDeck();
        return fromRepo.clamp(
          kMinDailyNewCardsPerDeck,
          kMaxDailyNewCardsPerDeck,
        );
      } on UnimplementedError {
        // Ignore partial test stubs that only implement session sync.
      }
    }
    return kDefaultDailyNewCardsPerDeck;
  }

  DateTime _logicalDayStartLocal(DateTime now) {
    final shifted = now.toLocal().subtract(
      const Duration(hours: kLogicalDayRolloverHour),
    );
    return DateTime(
      shifted.year,
      shifted.month,
      shifted.day,
      kLogicalDayRolloverHour,
    );
  }

  Future<int> _nextDeckSortOrder() async {
    final row = await _db
        .customSelect(
          'SELECT COALESCE(MAX(sort_order) + 1, 0) AS next_order FROM decks',
          readsFrom: <ResultSetImplementation<HasResultSet, Object?>>{
            _db.decks,
          },
        )
        .getSingle();
    return row.read<int>('next_order');
  }

  Future<int> _nextCardSortOrder(String deckId) async {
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
    return row.read<int>('next_order');
  }

  JoinedSelectStatement<HasResultSet, Object?> _cardsWithStateQuery(
    String deckId,
  ) {
    return _db.select(_db.cards).join(<Join<HasResultSet, Object?>>[
        leftOuterJoin(
          _db.cardReviewStates,
          _db.cardReviewStates.cardId.equalsExp(_db.cards.id),
        ),
      ])
      ..where(_db.cards.deckId.equals(deckId))
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.cards.sortOrder),
        OrderingTerm.asc(_db.cards.createdAtMs),
        OrderingTerm.asc(_db.cards.id),
      ]);
  }

  Flashcard _mapJoinedCardRow(TypedResult row) {
    final cardRow = row.readTable(_db.cards);
    final stateRow = row.readTableOrNull(_db.cardReviewStates);
    return Flashcard(
      id: cardRow.id,
      deckId: cardRow.deckId,
      front: cardRow.front,
      back: cardRow.back,
      tags: decodeTagsJson(cardRow.tagsJson),
      frontNorm: cardRow.frontNorm,
      sortOrder: cardRow.sortOrder,
      createdAtMs: cardRow.createdAtMs,
      updatedAtMs: cardRow.updatedAtMs,
      reviewState: stateRow == null ? null : _mapReviewStateRow(stateRow),
    );
  }

  CardReviewState _mapReviewStateRow(CardReviewStateRow row) {
    return CardReviewState(
      cardId: row.cardId,
      streak: row.streak,
      intervalDays: row.intervalDays,
      dueAtMs: row.dueAtMs,
      learningRemaining: row.learningRemaining,
      learningDayKey: row.learningDayKey,
      lastReviewedAtMs: row.lastReviewedAtMs,
      totalReviews: row.totalReviews,
      lapseCount: row.lapseCount,
    );
  }

  List<Flashcard> _filterCards(
    Iterable<Flashcard> cards, {
    required String searchQuery,
    required String? tagFilter,
  }) {
    final query = searchQuery.trim().toLowerCase();
    final filterTag = (tagFilter != null && tagFilter.isNotEmpty)
        ? tagFilter
        : null;
    if (query.isEmpty && filterTag == null) {
      return List<Flashcard>.unmodifiable(cards);
    }

    final result = <Flashcard>[];
    for (final card in cards) {
      if (filterTag != null && !card.tags.contains(filterTag)) {
        continue;
      }
      if (query.isNotEmpty) {
        final matchesFront = card.front.toLowerCase().contains(query);
        final matchesBack = card.back.toLowerCase().contains(query);
        final matchesTag = card.tags.any(
          (tag) => tag.toLowerCase().contains(query),
        );
        if (!matchesFront && !matchesBack && !matchesTag) {
          continue;
        }
      }
      result.add(card);
    }
    return List<Flashcard>.unmodifiable(result);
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

  List<List<T>> _chunkList<T>(List<T> items, int chunkSize) {
    final chunks = <List<T>>[];
    for (var i = 0; i < items.length; i += chunkSize) {
      final end = math.min(i + chunkSize, items.length);
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }
}
