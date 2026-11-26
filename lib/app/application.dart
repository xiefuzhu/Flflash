import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
