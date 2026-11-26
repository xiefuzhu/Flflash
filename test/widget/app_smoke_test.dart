import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/app/application.dart';
import 'package:mc00_flash/app/l10n/app_ui_localizations.dart';
import 'package:mc00_flash/app/theme/theme_controller.dart';
import 'package:mc00_flash/app/window/desktop_window_manager.dart';
import 'package:mc00_flash/app/window/window_header_shell.dart';
import 'package:mc00_flash/core/contracts/app_providers.dart';
import 'package:mc00_flash/ui/home_shell.dart';
import 'package:mc00_flash/ui/prism.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _createPrefs([
  Map<String, Object> initial = const <String, Object>{},
]) async {
  SharedPreferences.setMockInitialValues(initial);
  return SharedPreferences.getInstance();
}

void _setViewportSize(WidgetTester tester, Size logicalSize) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(() {
    LiquidGlassHost.debugLastCapture = null;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  setUp(() {
    LiquidGlassHost.debugLastCapture = null;
  });
  testWidgets(
    'mounts PrismApp, Chinese UiLocalizations, and platform window controls',
    (tester) async {
      _setViewportSize(tester, const Size(1200, 800));
      final prefs = await _createPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PrismApp), findsOneWidget);
      expect(find.byType(BannerHost), findsOneWidget);
      expect(find.byType(WindowsCaptionBar), findsOneWidget);
      expect(find.byType(CaptionIcon), findsNWidgets(3));

      final homeContext = tester.element(find.byType(HomeShell));
      expect(
        ViewScope.windowControlsOf(homeContext),
        equals(kWindowsCaptionControlsSize),
      );
      expect(ViewScope.isMobileOf(homeContext), isFalse);

      final l10n = UiLocalizations.of(homeContext);
      expect(l10n, isA<AppUiLocalizations>());
      expect(l10n.back, '返回');
      expect(l10n.cancel, '取消');
      expect(l10n.clearSearch, '清空搜索');
      expect(l10n.close, '关闭');
      expect(l10n.copy, '复制');
      expect(l10n.cut, '剪切');
      expect(l10n.dialog, '对话框');
      expect(l10n.hidePassword, '隐藏密码');
      expect(l10n.more, '更多');
      expect(l10n.noSearchResults, '无搜索结果');
      expect(l10n.paste, '粘贴');
      expect(l10n.reset, '重置');
      expect(l10n.select, '选择');
      expect(l10n.search, '搜索');
      expect(l10n.selectAll, '全选');
      expect(l10n.showLess, '收起');
      expect(l10n.showMore, '展开');
      expect(l10n.showPassword, '显示密码');
      expect(l10n.sort, '排序');
      expect(l10n.submit, '提交');

      // Verify macOS traffic-light clearance injection.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const Application(platformOverride: TargetPlatform.macOS),
        ),
      );
      await tester.pumpAndSettle();

      final macContext = tester.element(find.byType(HomeShell));
      expect(
        ViewScope.windowControlsOf(macContext),
        equals(kMacosTrafficLightsSize),
      );
      final macSidebar = tester.widget<NavigationSidebar>(
        find.byKey(const ValueKey<String>('home_navigation_sidebar')),
      );
      expect(macSidebar.windowControls, equals(kMacosTrafficLightsSize));
    },
  );

  testWidgets(
    'switches light/dark theme, seed color, and liquid glass quality with cached ThemeData',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 820));
      final prefs = await _createPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      final controller = container.read(themeControllerProvider.notifier);

      // Verify ThemeData instance caching prevents unnecessary recreated objects.
      final firstLight = controller.lightTheme(
        platform: TargetPlatform.windows,
      );
      final secondLight = controller.lightTheme(
        platform: TargetPlatform.windows,
      );
      expect(identical(firstLight, secondLight), isTrue);

      final firstDark = controller.darkTheme(platform: TargetPlatform.windows);
      expect(firstDark.elevatedColorScheme, isNotNull);

      // Navigate to Settings tab and toggle controls through the UI.
      container.read(homeTabIndexProvider.notifier).select(2);
      await tester.pumpAndSettle();

      expect(find.text('外观与动效'), findsOneWidget);
      expect(find.textContaining('%APPDATA%'), findsOneWidget);

      // Switch to Dark theme.
      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();

      expect(
        container.read(themeControllerProvider).themeMode,
        equals(ThemeMode.dark),
      );
      expect(prefs.getString(ThemeStorageKeys.themeMode), equals('dark'));
      final innerContext = tester.element(find.byType(HomeShell));
      expect(Theme.of(innerContext).brightness, equals(Brightness.dark));

      // Switch LiquidGlassQuality: standard -> ultra -> null (off).
      expect(LiquidGlassScope.of(innerContext), isTrue);
      expect(
        LiquidGlassScope.qualityOf(innerContext),
        equals(LiquidGlassQuality.standard),
      );

      await tester.tap(find.text('高质量'));
      await tester.pumpAndSettle();
      expect(
        container.read(themeControllerProvider).liquidGlass,
        equals(LiquidGlassQuality.ultra),
      );
      expect(
        LiquidGlassScope.qualityOf(tester.element(find.byType(HomeShell))),
        equals(LiquidGlassQuality.ultra),
      );
      expect(prefs.getString(ThemeStorageKeys.liquidGlass), equals('ultra'));

      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(container.read(themeControllerProvider).liquidGlass, isNull);
      expect(
        LiquidGlassScope.of(tester.element(find.byType(HomeShell))),
        isFalse,
      );
      expect(prefs.getString(ThemeStorageKeys.liquidGlass), equals('off'));

      // Switch seed color swatch.
      final newSeed = kPresetSeedColors[1];
      await tester.tap(
        find.byKey(ValueKey<String>('seed_swatch_${newSeed.hex}')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(themeControllerProvider).seedColor.toARGB32(),
        equals(newSeed.toARGB32()),
      );
      expect(
        prefs.getInt(ThemeStorageKeys.seedColorArgb),
        equals(newSeed.toARGB32()),
      );
    },
  );

  testWidgets(
    'adapts navigation across <640, 640-959, and >=960 breakpoints while pausing inactive tabs',
    (tester) async {
      final prefs = await _createPrefs();

      // 1. `< 640`: bottom NavigationDock
      _setViewportSize(tester, const Size(420, 800));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('home_navigation_dock')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('home_navigation_sidebar')),
        findsNothing,
      );

      // Verify PageActivityScope & TickerMode on active (tab 0) vs inactive (tab 1).
      final tab0Ctx = tester.element(
        find.byType(Stage1HomePlaceholderPage, skipOffstage: false),
      );
      final tab1Ctx = tester.element(
        find.byType(Stage1DecksPlaceholderPage, skipOffstage: false),
      );
      expect(PageActivityScope.isActiveOf(tab0Ctx), isTrue);
      expect(TickerMode.valuesOf(tab0Ctx).enabled, isTrue);
      expect(PageActivityScope.isActiveOf(tab1Ctx), isFalse);
      expect(TickerMode.valuesOf(tab1Ctx).enabled, isFalse);

      // Switch to Decks tab via NavigationDock.
      final dock = tester.widget<NavigationDock>(
        find.byKey(const ValueKey<String>('home_navigation_dock')),
      );
      dock.onSelected(1);
      await tester.pumpAndSettle();

      expect(
        PageActivityScope.isActiveOf(
          tester.element(
            find.byType(Stage1DecksPlaceholderPage, skipOffstage: false),
          ),
        ),
        isTrue,
      );

      // 2. `640–959`: collapsed rail + top hamburger button opening overlay sidebar
      tester.view.physicalSize = const Size(760, 800);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('home_navigation_dock')),
        findsNothing,
      );
      final compactSidebarFinder = find.byKey(
        const ValueKey<String>('home_navigation_sidebar'),
      );
      expect(compactSidebarFinder, findsOneWidget);

      final compactSidebar = tester.widget<NavigationSidebar>(
        compactSidebarFinder,
      );
      expect(compactSidebar.expanded, isFalse);
      expect(compactSidebar.onToggle, isNull);

      // Tap the collapsed hamburger toggle at top-start of NavigationSidebar
      // to open the floating overlay drawer, then select Settings.
      final sidebarTopLeft = tester.getTopLeft(compactSidebarFinder);
      await tester.tapAt(sidebarTopLeft + const Offset(24, 24));
      await tester.pumpAndSettle();

      // Overlay drawer renders an expanded NavigationSidebar item for '设置'.
      await tester.tap(find.text('设置').last);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      expect(container.read(homeTabIndexProvider), equals(2));

      // 3. `>= 960`: permanent expanded NavigationSidebar
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();

      final wideSidebar = tester.widget<NavigationSidebar>(
        find.byKey(const ValueKey<String>('home_navigation_sidebar')),
      );
      expect(wideSidebar.expanded, isTrue);
      expect(wideSidebar.onToggle, isNotNull);
    },
  );

  testWidgets(
    'preserves editor input state and scroll offset across nested sheet push and pop',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 820));
      final prefs = await _createPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Open deck from Home placeholder.
      await tester.tap(
        find.byKey(const ValueKey<String>('home_open_sample_deck')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Stage1DeckDetailPage), findsOneWidget);

      // Step 2: Open Card Editor nested sheet.
      await tester.tap(
        find.byKey(const ValueKey<String>('deck_open_editor_sheet')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Stage1CardEditorSheet), findsOneWidget);

      // Enter multiline question and leading-zero answer `0012`.
      await tester.enterText(
        find.byKey(const ValueKey<String>('editor_front_input')),
        '第一行问题\n第二行补充',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('editor_back_input')),
        '0012',
      );
      await tester.pump();

      // Scroll down inside the editor sheet and record the exact offset.
      final editorScrollFinder = find.byKey(
        const ValueKey<String>('stage1_editor_scroll_view'),
      );
      final scrollController = tester
          .widget<SingleChildScrollView>(editorScrollFinder)
          .controller!;
      scrollController.jumpTo(180.0);
      await tester.pump();
      final offsetBeforePush = scrollController.offset;
      expect(offsetBeforePush, greaterThanOrEqualTo(120.0));

      // Scroll to a known offset and invoke the deck picker tile to push nested page.
      scrollController.jumpTo(140.0);
      await tester.pump();
      final targetOffset = scrollController.offset;

      // Trigger nested push inside the same NestedPagedSheet.
      final pickTile = tester.widget<Card>(
        find.byKey(
          const ValueKey<String>('editor_pick_deck_tile'),
          skipOffstage: false,
        ),
      );
      pickTile.onPressed!.call();
      await tester.pumpAndSettle();

      expect(find.byType(Stage1DeckPickerSheetPage), findsOneWidget);

      // Select another deck in the nested child page, popping back to editor.
      await tester.tap(
        find.byKey(const ValueKey<String>('nested_pick_deck_deck-en')),
      );
      await tester.pumpAndSettle();

      // Verify we are back on Stage1CardEditorSheet with deck, inputs, and
      // scroll position completely intact.
      expect(find.byType(Stage1CardEditorSheet), findsOneWidget);
      expect(find.text('英语高频词根词缀'), findsOneWidget);

      final frontField = tester.widget<TextField>(
        find.byKey(
          const ValueKey<String>('editor_front_input'),
          skipOffstage: false,
        ),
      );
      final backField = tester.widget<TextField>(
        find.byKey(
          const ValueKey<String>('editor_back_input'),
          skipOffstage: false,
        ),
      );
      expect(frontField.controller?.text, equals('第一行问题\n第二行补充'));
      expect(backField.controller?.text, equals('0012'));
      expect(scrollController.offset, closeTo(targetOffset, 0.5));
    },
  );

  testWidgets(
    'renders SettingsPage provider slots and opens offline NOTICE viewer sheet',
    (tester) async {
      _setViewportSize(tester, const Size(1100, 820));
      final prefs = await _createPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            reviewSettingsSectionBuilderProvider.overrideWithValue(
              (_) => const Text('自定义复习配额插槽已挂载'),
            ),
            aiSettingsSectionBuilderProvider.overrideWithValue(
              (_) => const Text('自定义AI配置插槽已挂载'),
            ),
          ],
          child: const Application(platformOverride: TargetPlatform.windows),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      container.read(homeTabIndexProvider.notifier).select(2);
      await tester.pumpAndSettle();

      expect(find.text('自定义复习配额插槽已挂载'), findsOneWidget);
      expect(find.text('自定义AI配置插槽已挂载'), findsOneWidget);

      final noticeButton = tester.widget<Card>(
        find.byKey(const ValueKey<String>('settings_open_notice_button')),
      );
      noticeButton.onPressed!.call();
      await tester.pumpAndSettle();

      expect(find.textContaining('mc00Flash Open Source Notice'), findsOneWidget);
    },
  );
}
