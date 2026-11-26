import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';

/// SharedPreferences key for OpenAI-compatible endpoint base URL.
const String kPrefAiBaseUrl = 'ai_quiz.base_url';

/// SharedPreferences key for configured model identifier.
const String kPrefAiModel = 'ai_quiz.model';

/// SharedPreferences key for one-time outbound card content privacy consent.
const String kPrefAiPrivacyConfirmed = 'ai_quiz.privacy_confirmed';

/// OS secure storage key for the AI API key.
const String kSecureAiApiKey = 'ai_quiz.api_key';

/// Production [SecureKeyValueStore] backed by [FlutterSecureStorage].
///
/// Configures `MacOsOptions(usesDataProtectionKeychain: false)` so unsigned
/// macOS builds can access the legacy keychain without paid provisioning
/// entitlements.
class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  const FlutterSecureKeyValueStore({
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? _defaultStorage;

  static const FlutterSecureStorage _defaultStorage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Default persistence implementation of [AiSettingsStore].
///
/// Non-secret fields (`baseUrl`, `model`, `privacyConfirmed`) are persisted in
/// [SharedPreferences]; the API key is read and written exclusively through
/// [SecureKeyValueStore].
class DefaultAiSettingsStore implements AiSettingsStore {
  DefaultAiSettingsStore({
    required this._prefs,
    required this._secureStore,
  });

  final SharedPreferences _prefs;
  final SecureKeyValueStore _secureStore;
  final StreamController<AiSettings> _changes =
      StreamController<AiSettings>.broadcast();

  void dispose() {
    if (!_changes.isClosed) {
      unawaited(_changes.close());
    }
  }

  @override
  Future<AiSettings> loadSettings() async {
    final storedBaseUrl = _prefs.getString(kPrefAiBaseUrl);
    final baseUrl = storedBaseUrl ?? kDefaultAiBaseUrl;
    final model = _prefs.getString(kPrefAiModel) ?? '';
    final privacyConfirmed = _prefs.getBool(kPrefAiPrivacyConfirmed) ?? false;
    final apiKey = await readApiKey();
    return AiSettings(
      baseUrl: baseUrl,
      model: model,
      hasApiKey: apiKey != null && apiKey.isNotEmpty,
      privacyConfirmed: privacyConfirmed,
    );
  }

  @override
  Stream<AiSettings> watchSettings() {
    return Stream<AiSettings>.multi((multi) {
      var hasReceivedBroadcast = false;
      final subscription = _changes.stream.listen(
        (settings) {
          hasReceivedBroadcast = true;
          if (!multi.isClosed) {
            multi.add(settings);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!multi.isClosed) {
            multi.addError(error, stackTrace);
          }
        },
        onDone: () {
          if (!multi.isClosed) {
            unawaited(multi.close());
          }
        },
      );
      multi.onCancel = subscription.cancel;

      unawaited(
        loadSettings().then(
          (initial) {
            if (!hasReceivedBroadcast && !multi.isClosed) {
              multi.add(initial);
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!multi.isClosed) {
              multi.addError(error, stackTrace);
            }
          },
        ),
      );
    }, isBroadcast: true);
  }

  @override
  Future<String?> readApiKey() async {
    final raw = await _secureStore.read(kSecureAiApiKey);
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> saveSettings({
    required String baseUrl,
    required String model,
    String? apiKey,
    bool updateApiKey = false,
  }) async {
    await _prefs.setString(kPrefAiBaseUrl, baseUrl.trim());
    await _prefs.setString(kPrefAiModel, model.trim());
    if (updateApiKey) {
      final trimmedKey = apiKey?.trim() ?? '';
      if (trimmedKey.isEmpty) {
        await _secureStore.delete(kSecureAiApiKey);
      } else {
        await _secureStore.write(key: kSecureAiApiKey, value: trimmedKey);
      }
    }
    final snapshot = await loadSettings();
    _emit(snapshot);
  }

  @override
  Future<void> clearApiKey() async {
    await _secureStore.delete(kSecureAiApiKey);
    final snapshot = await loadSettings();
    _emit(snapshot);
  }

  @override
  Future<void> setPrivacyConfirmed(bool confirmed) async {
    await _prefs.setBool(kPrefAiPrivacyConfirmed, confirmed);
    final snapshot = await loadSettings();
    _emit(snapshot);
  }

  void _emit(AiSettings snapshot) {
    if (!_changes.isClosed) {
      _changes.add(snapshot);
    }
  }
}

/// Reactive stream of [AiSettings] snapshots bound to [aiSettingsStoreProvider].
final aiSettingsStreamProvider = StreamProvider<AiSettings>((ref) {
  final store = ref.watch(aiSettingsStoreProvider);
  return store.watchSettings();
});

/// Riverpod controller for reading and updating AI quiz configuration in UI.
final aiSettingsControllerProvider =
    AsyncNotifierProvider<AiSettingsController, AiSettings>(
      AiSettingsController.new,
    );

class AiSettingsController extends AsyncNotifier<AiSettings> {
  @override
  Future<AiSettings> build() async {
    final store = ref.watch(aiSettingsStoreProvider);
    final subscription = store.watchSettings().listen((next) {
      state = AsyncData<AiSettings>(next);
    });
    ref.onDispose(() {
      unawaited(subscription.cancel());
    });
    return store.loadSettings();
  }

  Future<AiSettings> saveSettings({
    required String baseUrl,
    required String model,
    String? apiKey,
    bool updateApiKey = false,
  }) async {
    final store = ref.read(aiSettingsStoreProvider);
    await store.saveSettings(
      baseUrl: baseUrl,
      model: model,
      apiKey: apiKey,
      updateApiKey: updateApiKey,
    );
    final updated = await store.loadSettings();
    state = AsyncData<AiSettings>(updated);
    return updated;
  }

  Future<AiSettings> clearApiKey() async {
    final store = ref.read(aiSettingsStoreProvider);
    await store.clearApiKey();
    final updated = await store.loadSettings();
    state = AsyncData<AiSettings>(updated);
    return updated;
  }

  Future<AiSettings> setPrivacyConfirmed(bool confirmed) async {
    final store = ref.read(aiSettingsStoreProvider);
    await store.setPrivacyConfirmed(confirmed);
    final updated = await store.loadSettings();
    state = AsyncData<AiSettings>(updated);
    return updated;
  }

  Future<String?> readApiKey() {
    return ref.read(aiSettingsStoreProvider).readApiKey();
  }

  Future<void> testConnection({
    String? baseUrlOverride,
    String? modelOverride,
    String? apiKeyOverride,
    AiCancellationToken? cancelToken,
  }) {
    return ref
        .read(aiQuizServiceProvider)
        .testConnection(
          baseUrlOverride: baseUrlOverride,
          modelOverride: modelOverride,
          apiKeyOverride: apiKeyOverride,
          cancelToken: cancelToken,
        );
  }
}
