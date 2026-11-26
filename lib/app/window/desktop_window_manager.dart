import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

/// Minimum desktop window dimensions per specification (`380x480`).
const Size kMinDesktopWindowSize = Size(380, 480);

/// Default initial desktop window dimensions on first launch.
const Size kDefaultDesktopWindowSize = Size(1080, 720);

/// Windows caption control button strip reservation (`3 * 46 x 36`).
const Size kWindowsCaptionControlsSize = Size(138, 36);

/// macOS traffic-light window controls reservation (`76 x 28`).
const Size kMacosTrafficLightsSize = Size(76, 28);

/// SharedPreferences keys for desktop window geometry persistence.
abstract final class WindowStorageKeys {
  static const String width = 'mc00.window.width';
  static const String height = 'mc00.window.height';
  static const String posX = 'mc00.window.pos_x';
  static const String posY = 'mc00.window.pos_y';
  static const String maximized = 'mc00.window.maximized';
}

/// Encapsulates `window_manager` initialization, hidden title bar setup,
/// geometry persistence, and safe fallback in tests or mobile platforms.
class DesktopWindowManager with WindowListener {
  DesktopWindowManager._();

  static final DesktopWindowManager instance = DesktopWindowManager._();

  final ValueNotifier<bool> _isMaximized = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _isFullScreen = ValueNotifier<bool>(false);

  SharedPreferences? _prefs;
  Timer? _persistDebounce;
  bool _initialized = false;

  ValueListenable<bool> get isMaximizedListenable => _isMaximized;
  ValueListenable<bool> get isFullScreenListenable => _isFullScreen;
  bool get isInitialized => _initialized;

  /// Whether [platform] uses desktop window framing.
  static bool isDesktopPlatform([TargetPlatform? platform]) {
    if (kIsWeb) {
      return false;
    }
    final target = platform ?? defaultTargetPlatform;
    return target == TargetPlatform.windows || target == TargetPlatform.macOS;
  }

  /// Caption clearance for top-trailing window controls on [platform].
  static Size trailingWindowControlsFor([TargetPlatform? platform]) {
    if (kIsWeb) {
      return Size.zero;
    }
    final target = platform ?? defaultTargetPlatform;
    return target == TargetPlatform.windows
        ? kWindowsCaptionControlsSize
        : Size.zero;
  }

  /// Leading sidebar clearance for native macOS traffic lights on [platform].
  static Size sidebarWindowControlsFor([TargetPlatform? platform]) {
    if (kIsWeb) {
      return Size.zero;
    }
    final target = platform ?? defaultTargetPlatform;
    return target == TargetPlatform.macOS
        ? kMacosTrafficLightsSize
        : Size.zero;
  }

  /// Initializes the native desktop window if running on a real desktop
  /// runtime. Safely degrades to a no-op in widget tests or non-desktop OSes.
  Future<void> initialize(SharedPreferences prefs) async {
    _prefs = prefs;
    if (!isDesktopPlatform() || _isFlutterTestBinding()) {
      return;
    }

    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);

      final savedGeometry = readSavedGeometry(prefs);
      final isMacOS = defaultTargetPlatform == TargetPlatform.macOS;

      final options = WindowOptions(
        size: savedGeometry.size,
        minimumSize: kMinDesktopWindowSize,
        center: savedGeometry.position == null,
        title: 'mc00Flash',
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: isMacOS,
      );

      await windowManager.waitUntilReadyToShow(options, () async {
        try {
          if (savedGeometry.position != null) {
            await windowManager.setPosition(savedGeometry.position!);
          }
          if (savedGeometry.maximized) {
            await windowManager.maximize();
          }
          _isMaximized.value = await windowManager.isMaximized();
          _isFullScreen.value = await windowManager.isFullScreen();
          await windowManager.show();
          if (!Platform.environment.containsKey('MC00_CAPTURE_SCENE')) {
            await windowManager.focus();
          }
        } on Object {
          // Ignore transient platform channel failures during early startup.
        }
      });

      _initialized = true;
    } on MissingPluginException {
      _initialized = false;
    } on PlatformException {
      _initialized = false;
    }
  }

  /// Reads and validates persisted window geometry from [prefs].
  static ({Size size, Offset? position, bool maximized}) readSavedGeometry(
    SharedPreferences prefs,
  ) {
    final rawW = prefs.getDouble(WindowStorageKeys.width);
    final rawH = prefs.getDouble(WindowStorageKeys.height);
    final rawX = prefs.getDouble(WindowStorageKeys.posX);
    final rawY = prefs.getDouble(WindowStorageKeys.posY);
    final maximized = prefs.getBool(WindowStorageKeys.maximized) ?? false;

    final width = (rawW != null && rawW.isFinite)
        ? rawW.clamp(kMinDesktopWindowSize.width, 8192.0)
        : kDefaultDesktopWindowSize.width;
    final height = (rawH != null && rawH.isFinite)
        ? rawH.clamp(kMinDesktopWindowSize.height, 8192.0)
        : kDefaultDesktopWindowSize.height;

    Offset? position;
    if (rawX != null &&
        rawY != null &&
        rawX.isFinite &&
        rawY.isFinite &&
        rawX >= -8000 &&
        rawX <= 16000 &&
        rawY >= -8000 &&
        rawY <= 16000) {
      position = Offset(rawX, rawY);
    }

    return (
      size: Size(width, height),
      position: position,
      maximized: maximized,
    );
  }

  Future<void> startDragging() async {
    if (!_initialized) {
      return;
    }
    try {
      await windowManager.startDragging();
    } on Object {
      // Safe no-op in headless or test environments.
    }
  }

  Future<void> minimize() async {
    if (!_initialized) {
      return;
    }
    try {
      await windowManager.minimize();
    } on Object {
      // Safe no-op in headless or test environments.
    }
  }

  Future<void> toggleMaximize() async {
    if (!_initialized) {
      _isMaximized.value = !_isMaximized.value;
      return;
    }
    try {
      final maximized = await windowManager.isMaximized();
      if (maximized) {
        await windowManager.unmaximize();
        _isMaximized.value = false;
      } else {
        await windowManager.maximize();
        _isMaximized.value = true;
      }
      _schedulePersist();
    } on Object {
      // Safe no-op in headless or test environments.
    }
  }

  Future<void> close() async {
    if (!_initialized) {
      return;
    }
    try {
      await _persistGeometryNow();
      await windowManager.close();
    } on Object {
      // Safe no-op in headless or test environments.
    }
  }

  void _schedulePersist() {
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(_persistGeometryNow());
    });
  }

  Future<void> _persistGeometryNow() async {
    final prefs = _prefs;
    if (!_initialized || prefs == null) {
      return;
    }
    try {
      final maximized = await windowManager.isMaximized();
      final fullScreen = await windowManager.isFullScreen();
      _isMaximized.value = maximized;
      _isFullScreen.value = fullScreen;
      await prefs.setBool(WindowStorageKeys.maximized, maximized);
      if (!maximized && !fullScreen) {
        final bounds = await windowManager.getBounds();
        if (bounds.width >= kMinDesktopWindowSize.width &&
            bounds.height >= kMinDesktopWindowSize.height) {
          await prefs.setDouble(WindowStorageKeys.width, bounds.width);
          await prefs.setDouble(WindowStorageKeys.height, bounds.height);
          await prefs.setDouble(WindowStorageKeys.posX, bounds.left);
          await prefs.setDouble(WindowStorageKeys.posY, bounds.top);
        }
      }
    } on Object {
      // Ignore shutdown races when reading window bounds.
    }
  }

  @override
  void onWindowResized() => _schedulePersist();

  @override
  void onWindowMoved() => _schedulePersist();

  @override
  void onWindowMaximize() {
    _isMaximized.value = true;
    _schedulePersist();
  }

  @override
  void onWindowUnmaximize() {
    _isMaximized.value = false;
    _schedulePersist();
  }

  @override
  void onWindowEnterFullScreen() {
    _isFullScreen.value = true;
  }

  @override
  void onWindowLeaveFullScreen() {
    _isFullScreen.value = false;
    _schedulePersist();
  }

  static bool _isFlutterTestBinding() {
    final bindingType = WidgetsBinding.instance.runtimeType.toString();
    return bindingType.contains('TestWidgetsFlutterBinding') ||
        bindingType.contains('AutomatedTestWidgetsFlutterBinding') ||
        bindingType.contains('LiveTestWidgetsFlutterBinding');
  }
}
