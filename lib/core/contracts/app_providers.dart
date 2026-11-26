// 契约版本 v1

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../clock/clock.dart';
import '../database/app_database.dart';
import 'repositories_and_services.dart';

/// Wall-clock provider (overridable in tests with `FakeClock`).
final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// SharedPreferences instance injected at bootstrap (`main.dart`) or in tests.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(
    'sharedPreferencesProvider must be overridden at app startup or in tests',
  ),
);

/// Drift SQLite database instance (overridden in WP12 or test scopes).
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError(
    'appDatabaseProvider must be overridden in WP12 or test scopes',
  ),
);

/// Deck and flashcard repository contract (WP3).
final deckRepositoryProvider = Provider<DeckRepository>(
  (ref) => throw UnimplementedError(
    'deckRepositoryProvider must be overridden in WP12 or test scopes',
  ),
);

/// Pure 04:00 & daily-4x review scheduler contract (WP4).
final reviewSchedulerProvider = Provider<ReviewScheduler>(
  (ref) => throw UnimplementedError(
    'reviewSchedulerProvider must be overridden in WP12 or test scopes',
  ),
);

/// Review session & idempotent evaluation repository contract (WP9).
final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => throw UnimplementedError(
    'reviewRepositoryProvider must be overridden in WP12 or test scopes',
  ),
);

/// Strict RFC 4180 CSV encoder/decoder contract (WP5).
final csvCodecProvider = Provider<CsvCodec>(
  (ref) => throw UnimplementedError(
    'csvCodecProvider must be overridden in WP12 or test scopes',
  ),
);

/// Read-only CSV import conflict analyzer contract (WP5).
final csvImportAnalyzerProvider = Provider<CsvImportAnalyzer>(
  (ref) => throw UnimplementedError(
    'csvImportAnalyzerProvider must be overridden in WP12 or test scopes',
  ),
);

/// CSV export and single-transaction import commit contract (WP10).
final csvExchangeServiceProvider = Provider<CsvExchangeService>(
  (ref) => throw UnimplementedError(
    'csvExchangeServiceProvider must be overridden in WP12 or test scopes',
  ),
);

/// Cross-platform CSV file pick/save/share service contract (WP7).
final fileTransferServiceProvider = Provider<FileTransferService>(
  (ref) => throw UnimplementedError(
    'fileTransferServiceProvider must be overridden in WP12 or test scopes',
  ),
);

/// Incoming Android CSV intent source contract (WP7).
final incomingCsvSourceProvider = Provider<IncomingCsvSource>(
  (ref) => throw UnimplementedError(
    'incomingCsvSourceProvider must be overridden in WP12 or test scopes',
  ),
);

/// OS secure storage wrapper contract (WP6).
final secureKeyValueStoreProvider = Provider<SecureKeyValueStore>(
  (ref) => throw UnimplementedError(
    'secureKeyValueStoreProvider must be overridden in WP12 or test scopes',
  ),
);

/// AI endpoint/model/key settings persistence contract (WP6).
final aiSettingsStoreProvider = Provider<AiSettingsStore>(
  (ref) => throw UnimplementedError(
    'aiSettingsStoreProvider must be overridden in WP12 or test scopes',
  ),
);

/// OpenAI-compatible quiz generation service contract (WP6).
final aiQuizServiceProvider = Provider<AiQuizService>(
  (ref) => throw UnimplementedError(
    'aiQuizServiceProvider must be overridden in WP12 or test scopes',
  ),
);

/// Cross-feature navigation & sheet launcher contract (assembled in WP12).
final appFeatureLauncherProvider = Provider<AppFeatureLauncher>(
  (ref) => throw UnimplementedError(
    'appFeatureLauncherProvider must be overridden in WP12 or test scopes',
  ),
);

/// Slot builder for Home Page review banner & today summary section
/// (delivered by WP9 `review_home_section.dart`, wired in WP12).
final reviewHomeSectionBuilderProvider = Provider<WidgetBuilder?>((ref) => null);

/// Slot builder for Settings Page review quota section
/// (delivered by WP9 `review_settings_section.dart`, wired in WP12).
final reviewSettingsSectionBuilderProvider = Provider<WidgetBuilder?>(
  (ref) => null,
);

/// Slot builder for Settings Page AI quiz configuration section
/// (delivered by WP11 `ai_settings_section.dart`, wired in WP12).
final aiSettingsSectionBuilderProvider = Provider<WidgetBuilder?>((ref) => null);
