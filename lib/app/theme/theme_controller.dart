import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/contracts/app_providers.dart';
import '../../ui/prism.dart';

/// Curated seed color presets for light and dark theme generation.
const List<Color> kPresetSeedColors = <Color>[
  Color(0xFF3B6EF6), // Cobalt Blue (default)
  Color(0xFF0E8A72), // Emerald Teal
  Color(0xFF6750A4), // Iris Violet
  Color(0xFFC86428), // Warm Amber
  Color(0xFFC43C5C), // Crimson Rose
  Color(0xFF2E6F95), // Slate Ocean
];

/// Default seed color for mc00Flash.
const Color kDefaultSeedColor = Color(0xFF3B6EF6);

/// SharedPreferences keys for appearance persistence.
abstract final class ThemeStorageKeys {
  static const String themeMode = 'mc00.theme.mode';
  static const String seedColorArgb = 'mc00.theme.seed_argb';
  static const String liquidGlass = 'mc00.theme.liquid_glass';
  static const String colorStyle = 'mc00.theme.color_style';
}

/// Immutable cache key ensuring identical [ThemeData] instances for unchanged
/// parameters so [ThemeCrossFade] does not replay transitions on rebuilds.
@immutable
class _ThemeCacheKey {
  const _ThemeCacheKey({
    required this.seedArgb,
    required this.brightness,
    required this.style,
    required this.platform,
  });

  final int seedArgb;
  final Brightness brightness;
  final ColorStyle style;
  final TargetPlatform platform;

  @override
  bool operator ==(Object other) =>
      other is _ThemeCacheKey &&
      other.seedArgb == seedArgb &&
      other.brightness == brightness &&
      other.style == style &&
      other.platform == platform;

  @override
  int get hashCode => Object.hash(seedArgb, brightness, style, platform);
}

/// Cached [ThemeData] factory backed by `prism_ui` [seededColorScheme].
class AppThemeCache {
  AppThemeCache();

  final Map<_ThemeCacheKey, ThemeData> _cache = <_ThemeCacheKey, ThemeData>{};

  ThemeData resolve({
    required Color seedColor,
    required Brightness brightness,
    ColorStyle style = ColorStyle.vivid,
    TargetPlatform? platform,
  }) {
    final effectivePlatform = platform ?? defaultTargetPlatform;
    final key = _ThemeCacheKey(
      seedArgb: seedColor.toARGB32(),
      brightness: brightness,
      style: style,
      platform: effectivePlatform,
    );
    return _cache.putIfAbsent(key, () {
      final scheme = seededColorScheme(
        seedColor: seedColor,
        brightness: brightness,
        style: style,
      );
      return ThemeData(
        colorScheme: scheme,
        platform: effectivePlatform,
        elevatedColorScheme:
            brightness == Brightness.dark ? scheme.elevated : null,
      );
    });
  }
}

/// Immutable state managed by [ThemeController].
@immutable
class ThemeSettingsState {
  const ThemeSettingsState({
    this.themeMode = ThemeMode.system,
    this.seedColor = kDefaultSeedColor,
    this.liquidGlass = LiquidGlassQuality.standard,
    this.colorStyle = ColorStyle.vivid,
  });

  final ThemeMode themeMode;
  final Color seedColor;

  /// Null disables liquid glass shader rendering; defaults to
  /// [LiquidGlassQuality.standard].
  final LiquidGlassQuality? liquidGlass;
  final ColorStyle colorStyle;

  static const Object _unset = Object();

  ThemeSettingsState copyWith({
    ThemeMode? themeMode,
    Color? seedColor,
    Object? liquidGlass = _unset,
    ColorStyle? colorStyle,
  }) {
    return ThemeSettingsState(
      themeMode: themeMode ?? this.themeMode,
      seedColor: seedColor ?? this.seedColor,
      liquidGlass: identical(liquidGlass, _unset)
          ? this.liquidGlass
          : liquidGlass as LiquidGlassQuality?,
      colorStyle: colorStyle ?? this.colorStyle,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeSettingsState &&
      other.themeMode == themeMode &&
      other.seedColor.toARGB32() == seedColor.toARGB32() &&
      other.liquidGlass == liquidGlass &&
      other.colorStyle == colorStyle;

  @override
  int get hashCode => Object.hash(
    themeMode,
    seedColor.toARGB32(),
    liquidGlass,
    colorStyle,
  );
}

final appThemeCacheProvider = Provider<AppThemeCache>(
  (ref) => AppThemeCache(),
);

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemeSettingsState>(
      ThemeController.new,
    );

/// Controls theme mode, seed color, and liquid glass quality with
/// [SharedPreferences] persistence and cached [ThemeData] resolution.
class ThemeController extends Notifier<ThemeSettingsState> {
  SharedPreferences? _prefs;

  @override
  ThemeSettingsState build() {
    _prefs = _tryWatchPrefs(ref);
    final prefs = _prefs;
    if (prefs == null) {
      return const ThemeSettingsState();
    }
    final modeName = prefs.getString(ThemeStorageKeys.themeMode);
    final seedArgb = prefs.getInt(ThemeStorageKeys.seedColorArgb);
    final glassRaw = prefs.getString(ThemeStorageKeys.liquidGlass);
    final styleName = prefs.getString(ThemeStorageKeys.colorStyle);

    return ThemeSettingsState(
      themeMode: _parseThemeMode(modeName),
      seedColor: seedArgb != null ? Color(seedArgb) : kDefaultSeedColor,
      liquidGlass: _parseLiquidGlass(glassRaw),
      colorStyle: _parseColorStyle(styleName),
    );
  }

  ThemeData lightTheme({TargetPlatform? platform}) {
    return ref.read(appThemeCacheProvider).resolve(
      seedColor: state.seedColor,
      brightness: Brightness.light,
      style: state.colorStyle,
      platform: platform,
    );
  }

  ThemeData darkTheme({TargetPlatform? platform}) {
    return ref.read(appThemeCacheProvider).resolve(
      seedColor: state.seedColor,
      brightness: Brightness.dark,
      style: state.colorStyle,
      platform: platform,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.themeMode == mode) {
      return;
    }
    state = state.copyWith(themeMode: mode);
    await _prefs?.setString(ThemeStorageKeys.themeMode, mode.name);
  }

  Future<void> setSeedColor(Color color) async {
    if (state.seedColor.toARGB32() == color.toARGB32()) {
      return;
    }
    state = state.copyWith(seedColor: color);
    await _prefs?.setInt(ThemeStorageKeys.seedColorArgb, color.toARGB32());
  }

  Future<void> setLiquidGlass(LiquidGlassQuality? quality) async {
    if (state.liquidGlass == quality) {
      return;
    }
    state = state.copyWith(liquidGlass: quality);
    await _prefs?.setString(
      ThemeStorageKeys.liquidGlass,
      quality?.name ?? 'off',
    );
  }

  Future<void> setColorStyle(ColorStyle style) async {
    if (state.colorStyle == style) {
      return;
    }
    state = state.copyWith(colorStyle: style);
    await _prefs?.setString(ThemeStorageKeys.colorStyle, style.name);
  }

  static SharedPreferences? _tryWatchPrefs(Ref ref) {
    try {
      return ref.watch(sharedPreferencesProvider);
    } on UnimplementedError {
      return null;
    }
  }

  static ThemeMode _parseThemeMode(String? raw) {
    for (final value in ThemeMode.values) {
      if (value.name == raw) {
        return value;
      }
    }
    return ThemeMode.system;
  }

  static LiquidGlassQuality? _parseLiquidGlass(String? raw) {
    if (raw == null) {
      return LiquidGlassQuality.standard;
    }
    if (raw == 'off') {
      return null;
    }
    for (final value in LiquidGlassQuality.values) {
      if (value.name == raw) {
        return value;
      }
    }
    return LiquidGlassQuality.standard;
  }

  static ColorStyle _parseColorStyle(String? raw) {
    for (final value in ColorStyle.values) {
      if (value.name == raw) {
        return value;
      }
    }
    return ColorStyle.vivid;
  }
}
