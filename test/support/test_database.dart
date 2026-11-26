// 契约版本 v1

import 'package:drift/native.dart';
import 'package:mc00_flash/core/database/app_database.dart';

/// Creates an isolated in-memory Drift SQLite database with foreign keys enabled.
AppDatabase createTestDatabase() {
  return AppDatabase.forTesting(NativeDatabase.memory());
}
