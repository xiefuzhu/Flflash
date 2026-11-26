import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/clock/clock.dart';
import '../core/contracts/contracts.dart';
import '../core/database/app_database.dart';
import '../core/models/models.dart';
import '../core/platform/file_transfer_service.dart';
import '../core/platform/incoming_csv_channel.dart';
import '../features/ai_quiz/ai_quiz_page.dart';
import '../features/ai_quiz/ai_quiz_service.dart';
import '../features/ai_quiz/ai_settings_controller.dart';
import '../features/ai_quiz/ai_settings_section.dart';
import '../features/ai_quiz/openai_compatible_client.dart';
import '../features/csv_exchange/csv_exchange_service.dart';
import '../features/csv_exchange/csv_import_analyzer.dart';
import '../features/csv_exchange/csv_import_preview_sheet.dart';
import '../features/csv_exchange/rfc4180_csv_codec.dart';
import '../features/decks/card_editor_sheet.dart';
import '../features/decks/deck_repository.dart';
import '../features/decks/decks_page.dart';
import '../features/home/home_page.dart';
import '../features/review/review_home_section.dart';
import '../features/review/review_page.dart';
import '../features/review/review_repository.dart'
    hide kPrefDailyNewCardsPerDeck;
import '../features/review/review_scheduler.dart';
import '../features/review/review_settings_section.dart';
import '../ui/home_shell.dart';
import '../ui/prism.dart';
import 'l10n/app_ui_localizations.dart';
import 'theme/theme_controller.dart';
import 'window/window_header_shell.dart';

/// Root `prism_ui` application shell assembling [PrismApp], [AppUiLocalizations],
/// cached light/dark [ThemeData], [LiquidGlassQuality], [BannerHost],
/// [KeyboardInsetHold], and [WindowHeaderShell].
class Application extends ConsumerWidget {
  const Application({
    super.key,
    this.navigatorKey,
    this.platformOverride,
  });

  final GlobalKey<NavigatorState>? navigatorKey;
  final TargetPlatform? platformOverride;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final themeController = ref.read(themeControllerProvider.notifier);

    final lightTheme = themeController.lightTheme(platform: platformOverride);
    final darkTheme = themeController.darkTheme(platform: platformOverride);

    return PrismApp(
      navigatorKey: navigatorKey,
      title: 'mc00Flash',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeState.themeMode,
      liquidGlass: themeState.liquidGlass,
      bannerTopInset: bannerBarClearance,
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppUiLocalizationsDelegate.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppUiLocalizationsDelegate.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return WindowHeaderShell(
          platformOverride: platformOverride,
          child: KeyboardInsetHold(
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: const HomeShell(),
    );
  }
}

/// Production cross-feature UI navigation & sheet launcher wired in WP12.
class ProductionAppFeatureLauncher implements AppFeatureLauncher {
  const ProductionAppFeatureLauncher(this._ref);

  final Ref _ref;

  BuildContext _resolveRootNavigationContext(BuildContext context) {
    if (isSheetPage(context)) {
      final outerContext = sheetNavigatorOf(context).context;
      context.safeNestedPop();
      if (outerContext.mounted) {
        return outerContext;
      }
    }
    return context;
  }

  void _notifyRepositoriesChanged() {
    final deckRepo = _ref.read(deckRepositoryProvider);
    if (deckRepo is DriftDeckRepository) {
      deckRepo.notifyExternalChange();
    }
    final reviewRepo = _ref.read(reviewRepositoryProvider);
    if (reviewRepo is DriftReviewRepository) {
      reviewRepo.notifyExternalChange();
    }
  }

  @override
  Future<void> openDeckReview(BuildContext context, String deckId) async {
    final navContext = _resolveRootNavigationContext(context);
    if (!navContext.mounted) {
      return;
    }
    await BaseNavigator.push<void>(
      navContext,
      ReviewPage.deck(deckId: deckId),
    );
    _notifyRepositoriesChanged();
  }

  @override
  Future<void> openAllDueReview(BuildContext context) async {
    final navContext = _resolveRootNavigationContext(context);
    if (!navContext.mounted) {
      return;
    }
    await BaseNavigator.push<void>(
      navContext,
      ReviewPage.allDue(),
    );
    _notifyRepositoriesChanged();
  }

  @override
  Future<void> resumeActiveReview(BuildContext context) async {
    final navContext = _resolveRootNavigationContext(context);
    if (!navContext.mounted) {
      return;
    }
    await BaseNavigator.push<void>(
      navContext,
      const ReviewPage.resume(),
    );
    _notifyRepositoriesChanged();
  }

  @override
  Future<void> openPracticeReview(
    BuildContext context, {
    String? deckId,
    List<String>? cardIds,
  }) async {
    final navContext = _resolveRootNavigationContext(context);
    if (!navContext.mounted) {
      return;
    }
    await BaseNavigator.push<void>(
      navContext,
      ReviewPage.practice(
        deckId: deckId,
        cardIds: cardIds,
      ),
    );
    _notifyRepositoriesChanged();
  }

  @override
  Future<void> openCsvImportFlow(
    BuildContext context, {
    String? defaultDeckId,
    PickedCsvFile? preloadedFile,
    IncomingCsvPayload? incomingPayload,
  }) async {
    String? fileName;
    Uint8List? bytes;

    if (incomingPayload != null) {
      fileName = incomingPayload.displayName;
      bytes = incomingPayload.bytes;
      if (bytes == null && incomingPayload.path.trim().isNotEmpty) {
        try {
          final file = File(incomingPayload.path.trim());
          if (await file.exists()) {
            bytes = await file.readAsBytes();
          }
        } on Object {
          bytes = null;
        }
      }
      if (bytes == null) {
        if (context.mounted) {
          BannerHost.maybeOf(context)?.show(
            '无法读取外部 CSV 文件：${incomingPayload.displayName}',
            level: BannerLevel.error,
          );
        }
        return;
      }
    } else if (preloadedFile != null) {
      fileName = preloadedFile.fileName;
      bytes = preloadedFile.bytes;
    } else {
      final picked = await _ref.read(fileTransferServiceProvider).pickCsvFile();
      if (picked == null) {
        return;
      }
      fileName = picked.fileName;
      bytes = picked.bytes;
    }

    if (!context.mounted) {
      return;
    }

    final commitResult = await showCsvImportPreviewSheet(
      context,
      fileName: fileName,
      bytes: bytes,
      initialDeckId: defaultDeckId,
      onPickAnotherFile: () =>
          _ref.read(fileTransferServiceProvider).pickCsvFile(),
    );

    if (commitResult != null) {
      final deckRepo = _ref.read(deckRepositoryProvider);
      if (deckRepo is DriftDeckRepository) {
        deckRepo.notifyExternalChange();
      }
      final reviewRepo = _ref.read(reviewRepositoryProvider);
      if (reviewRepo is DriftReviewRepository) {
        reviewRepo.notifyExternalChange();
      }
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '导入完成：新增 ${commitResult.insertedCount} 张，更新 ${commitResult.updatedCount} 张，跳过 ${commitResult.skippedCount} 张',
          level: BannerLevel.success,
        );
      }
    }
  }

  @override
  Future<void> openAiQuiz(
    BuildContext context, {
    String? deckId,
    List<String>? selectedCardIds,
  }) {
    return showAiQuizPage(
      context,
      deckId: deckId,
      selectedCardIds: selectedCardIds,
    );
  }

  @override
  Future<bool> openCardEditor(
    BuildContext context, {
    required String deckId,
    Flashcard? card,
  }) {
    return CardEditorSheet.show(
      context,
      deckId: deckId,
      card: card,
    );
  }

  @override
  void switchToTab(BuildContext context, int tabIndex) {
    final navigator = context.mounted
        ? Navigator.maybeOf(context, rootNavigator: true)
        : null;
    _ref.read(homeTabIndexProvider.notifier).select(tabIndex);
    if (navigator != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) {
          navigator.popUntil((route) => route.isFirst);
        }
      });
    }
  }
}

/// Builds the full set of production Riverpod provider overrides wiring
/// Drift SQLite, repositories, CSV codec/analyzer/exchange, platform file &
/// intent channels, AI quiz client/settings, feature launcher, and UI slots.
List<Override> buildAppProviderOverrides({
  required SharedPreferences sharedPreferences,
  AppDatabase? database,
  Clock? clock,
  FileTransferService? fileTransferService,
  IncomingCsvSource? incomingCsvSource,
  SecureKeyValueStore? secureKeyValueStore,
  AiQuizService? aiQuizService,
}) {
  return <Override>[
    if (clock != null) clockProvider.overrideWithValue(clock),
    sharedPreferencesProvider.overrideWithValue(sharedPreferences),
    appDatabaseProvider.overrideWith((ref) {
      if (database != null) {
        return database;
      }
      final db = AppDatabase();
      ref.onDispose(() {
        unawaited(db.close());
      });
      return db;
    }),
    reviewSchedulerProvider.overrideWith(
      (ref) => DefaultReviewScheduler(clock: ref.watch(clockProvider)),
    ),
    deckRepositoryProvider.overrideWith(
      (ref) => DriftDeckRepository(
        db: ref.watch(appDatabaseProvider),
        clock: ref.watch(clockProvider),
        prefs: ref.watch(sharedPreferencesProvider),
        reviewRepositoryResolver: () => ref.read(reviewRepositoryProvider),
      ),
    ),
    reviewRepositoryProvider.overrideWith((ref) {
      final repo = DriftReviewRepository(
        db: ref.watch(appDatabaseProvider),
        scheduler: ref.watch(reviewSchedulerProvider),
        prefs: ref.watch(sharedPreferencesProvider),
        clock: ref.watch(clockProvider),
        onDailyNewLimitChanged: () {
          final deckRepo = ref.read(deckRepositoryProvider);
          if (deckRepo is DriftDeckRepository) {
            deckRepo.notifyExternalChange();
          }
        },
      );
      ref.onDispose(repo.dispose);
      return repo;
    }),
    csvCodecProvider.overrideWithValue(const Rfc4180CsvCodec()),
    csvImportAnalyzerProvider.overrideWith(
      (ref) => DefaultCsvImportAnalyzer(ref.watch(deckRepositoryProvider)),
    ),
    csvExchangeServiceProvider.overrideWith(
      (ref) => DriftCsvExchangeService(
        db: ref.watch(appDatabaseProvider),
        codec: ref.watch(csvCodecProvider),
        clock: ref.watch(clockProvider),
        reviewRepositoryResolver: () => ref.read(reviewRepositoryProvider),
        onCardsChanged: (_) async {
          final deckRepo = ref.read(deckRepositoryProvider);
          if (deckRepo is DriftDeckRepository) {
            deckRepo.notifyExternalChange();
          }
          final reviewRepo = ref.read(reviewRepositoryProvider);
          if (reviewRepo is DriftReviewRepository) {
            reviewRepo.notifyExternalChange();
          }
        },
      ),
    ),
    fileTransferServiceProvider.overrideWith(
      (ref) => fileTransferService ?? DefaultFileTransferService(),
    ),
    incomingCsvSourceProvider.overrideWith(
      (ref) => incomingCsvSource ?? MethodChannelIncomingCsvSource(),
    ),
    secureKeyValueStoreProvider.overrideWithValue(
      secureKeyValueStore ?? const FlutterSecureKeyValueStore(),
    ),
    aiSettingsStoreProvider.overrideWith((ref) {
      final store = DefaultAiSettingsStore(
        prefs: ref.watch(sharedPreferencesProvider),
        secureStore: ref.watch(secureKeyValueStoreProvider),
      );
      ref.onDispose(store.dispose);
      return store;
    }),
    aiQuizServiceProvider.overrideWith((ref) {
      if (aiQuizService != null) {
        return aiQuizService;
      }
      final client = OpenAiCompatibleClient();
      ref.onDispose(client.close);
      return DefaultAiQuizService(
        settingsStore: ref.watch(aiSettingsStoreProvider),
        client: client,
      );
    }),
    appFeatureLauncherProvider.overrideWith(
      (ref) => ProductionAppFeatureLauncher(ref),
    ),
    homePageBuilderProvider.overrideWithValue((_) => const HomePage()),
    decksPageBuilderProvider.overrideWithValue((_) => const DecksPage()),
    reviewHomeSectionBuilderProvider.overrideWithValue(buildReviewHomeSection),
    reviewSettingsSectionBuilderProvider.overrideWithValue(
      buildReviewSettingsSection,
    ),
    aiSettingsSectionBuilderProvider.overrideWithValue(
      (_) => const AiSettingsSection(),
    ),
  ];
}
