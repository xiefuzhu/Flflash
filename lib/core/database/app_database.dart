// 契约版本 v1

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

@DataClassName('DeckRow')
@TableIndex(name: 'idx_decks_sort_order', columns: {#sortOrder, #createdAtMs})
@TableIndex(name: 'idx_decks_name', columns: {#name})
class Decks extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get description => text().withDefault(const Constant(''))();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  IntColumn get createdAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('CardRow')
@TableIndex(name: 'idx_cards_deck_order', columns: {#deckId, #sortOrder})
@TableIndex(name: 'idx_cards_deck_front_norm', columns: {#deckId, #frontNorm})
class Cards extends Table {
  TextColumn get id => text()();

  TextColumn get deckId =>
      text().references(Decks, #id, onDelete: KeyAction.cascade)();

  TextColumn get front => text()();

  TextColumn get back => text()();

  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();

  TextColumn get frontNorm => text()();

  IntColumn get sortOrder => integer()();

  IntColumn get createdAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('CardReviewStateRow')
@TableIndex(name: 'idx_review_states_due_at', columns: {#dueAtMs})
@TableIndex(name: 'idx_review_states_learning', columns: {#learningRemaining})
class CardReviewStates extends Table {
  TextColumn get cardId =>
      text().references(Cards, #id, onDelete: KeyAction.cascade)();

  IntColumn get streak => integer().withDefault(const Constant(0))();

  IntColumn get intervalDays => integer().withDefault(const Constant(0))();

  IntColumn get dueAtMs => integer()();

  IntColumn get learningRemaining => integer().withDefault(const Constant(0))();

  IntColumn get learningDayKey => integer().nullable()();

  IntColumn get lastReviewedAtMs => integer()();

  IntColumn get totalReviews => integer().withDefault(const Constant(0))();

  IntColumn get lapseCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{cardId};
}

@DataClassName('ReviewSessionRow')
@TableIndex(
  name: 'idx_review_sessions_status',
  columns: {
    #status,
    IndexedColumn(#updatedAtMs, orderBy: OrderingMode.desc),
  },
)
@TableIndex.sql(
  "CREATE UNIQUE INDEX uq_review_sessions_single_active "
  "ON review_sessions (status) WHERE status = 'active';",
)
class ReviewSessions extends Table {
  TextColumn get id => text()();

  TextColumn get scopeType => text()();

  TextColumn get deckId =>
      text().nullable().references(Decks, #id, onDelete: KeyAction.cascade)();

  TextColumn get queueJson => text()();

  IntColumn get stepSequence => integer().withDefault(const Constant(0))();

  IntColumn get isRevealed => integer().withDefault(const Constant(0))();

  TextColumn get status => text()();

  IntColumn get logicalDayKey => integer()();

  IntColumn get startedAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('ReviewLogRow')
@TableIndex(name: 'idx_review_logs_reviewed_at', columns: {#reviewedAtMs})
class ReviewLogs extends Table {
  TextColumn get id => text()();

  TextColumn get sessionId =>
      text().references(ReviewSessions, #id, onDelete: KeyAction.cascade)();

  TextColumn get cardId =>
      text().references(Cards, #id, onDelete: KeyAction.cascade)();

  TextColumn get actionToken => text().unique()();

  TextColumn get rating => text()();

  TextColumn get phase => text()();

  IntColumn get prevStreak => integer()();

  IntColumn get newStreak => integer()();

  IntColumn get prevLearningRemaining => integer()();

  IntColumn get newLearningRemaining => integer()();

  IntColumn get scheduledDueAtMs => integer().nullable()();

  IntColumn get isPractice => integer().withDefault(const Constant(0))();

  IntColumn get reviewedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DriftDatabase(
  tables: <Type>[
    Decks,
    Cards,
    CardReviewStates,
    ReviewSessions,
    ReviewLogs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : _enableWal = executor == null,
      super(executor ?? _openNativeConnection());

  AppDatabase.forTesting(super.executor) : _enableWal = false;

  final bool _enableWal;

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
      if (_enableWal) {
        await customStatement('PRAGMA journal_mode = WAL;');
      }
    },
  );

  static QueryExecutor _openNativeConnection() {
    return driftDatabase(
      name: 'mc00_flash',
      native: DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    );
  }
}
