import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/window/desktop_window_manager.dart';
import '../app/window/window_header_shell.dart';
import '../core/contracts/contracts.dart';
import '../core/models/csv_models.dart';
import '../features/settings/settings_page.dart';
import 'nested_sheet.dart';
import 'prism.dart';
import 'widgets/widgets.dart';

/// Overridable slot builder for the primary Home ("学习首页") tab.
/// Overridden by WP8 / WP12 when real feature views are wired.
final homePageBuilderProvider = Provider<WidgetBuilder?>((ref) => null);

/// Overridable slot builder for the primary Decks ("卡组库") tab.
/// Overridden by WP8 / WP12 when real feature views are wired.
final decksPageBuilderProvider = Provider<WidgetBuilder?>((ref) => null);

/// Selected primary navigation tab index (`0`: 学习首页, `1`: 卡组库, `2`: 设置).
final homeTabIndexProvider = NotifierProvider<HomeTabController, int>(
  HomeTabController.new,
);

class HomeTabController extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) {
    if (index < 0 || index > 2 || state == index) {
      return;
    }
    state = index;
  }
}

/// Primary navigation destination metadata shared by [NavigationSidebar] and
/// [NavigationDock].
const List<({Glyph glyph, String label})> kPrimaryDestinations =
    <({Glyph glyph, String label})>[
      (glyph: AppGlyphs.home, label: '学习首页'),
      (glyph: AppGlyphs.decks, label: '卡组库'),
      (glyph: AppGlyphs.settings, label: '设置'),
    ];

/// Three-breakpoint responsive navigation shell:
/// - `< 640 px`: bottom [NavigationDock]
/// - `640–959 px`: compact 48 px [NavigationSidebar] with top hamburger button
///   opening a floating overlay sidebar
/// - `>= 960 px`: permanent expanded 220 px [NavigationSidebar] (collapsible)
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  final GlobalKey _tabsStackKey = GlobalKey(debugLabel: 'home_shell_tabs');
  bool _wideSidebarExpanded = true;
  StreamSubscription<IncomingCsvPayload>? _incomingCsvSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _bindIncomingCsvSource();
    });
  }

  @override
  void dispose() {
    unawaited(_incomingCsvSubscription?.cancel() ?? Future<void>.value());
    super.dispose();
  }

  void _bindIncomingCsvSource() {
    final IncomingCsvSource source;
    try {
      source = ref.read(incomingCsvSourceProvider);
    } on Object {
      return;
    }

    _incomingCsvSubscription = source.watchIncomingCsv().listen((payload) {
      if (!mounted) {
        return;
      }
      unawaited(_openIncomingCsvPayload(payload));
    });

    unawaited(
      source.consumeInitialCsv().then((initialPayload) async {
        if (!mounted || initialPayload == null) {
          return;
        }
        await _openIncomingCsvPayload(initialPayload);
      }),
    );
  }

  Future<void> _openIncomingCsvPayload(IncomingCsvPayload payload) async {
    try {
      await ref
          .read(appFeatureLauncherProvider)
          .openCsvImportFlow(context, incomingPayload: payload);
    } on UnimplementedError {
      // Unwired in isolated Stage 1 placeholder widget tests.
    } on Object catch (error) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '打开外部 CSV 失败：$error',
          level: BannerLevel.error,
        );
      }
    }
  }

  static final List<SidebarDestination> _sidebarDestinations = [
    for (final item in kPrimaryDestinations)
      SidebarDestination(glyph: item.glyph, label: item.label),
  ];

  static final List<NavigationDockDestination> _dockDestinations = [
    for (final item in kPrimaryDestinations)
      NavigationDockDestination(glyph: item.glyph, label: item.label),
  ];

  void _handleSelectTab(int index) {
    ref.read(homeTabIndexProvider.notifier).select(index);
  }

  void _handleToggleWideSidebar() {
    setState(() {
      _wideSidebarExpanded = !_wideSidebarExpanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(homeTabIndexProvider);
    final homeBuilder = ref.watch(homePageBuilderProvider);
    final decksBuilder = ref.watch(decksPageBuilderProvider);
    final viewSize = ViewScope.sizeOf(context);
    final width = viewSize.width;
    final platform = Theme.of(context).platform;

    final pages = <Widget>[
      homeBuilder != null
          ? Builder(builder: homeBuilder)
          : Stage1HomePlaceholderPage(
              onOpenDecksTab: () => _handleSelectTab(1),
            ),
      decksBuilder != null
          ? Builder(builder: decksBuilder)
          : const Stage1DecksPlaceholderPage(),
      const SettingsPage(),
    ];

    final tabsBody = KeyedSubtree(
      key: _tabsStackKey,
      child: IndexedStack(
        index: selectedIndex,
        children: [
          for (final (index, page) in pages.indexed)
            KeepScope(
              key: ValueKey<String>('primary_tab_$index'),
              child: PageActivityScope(
                isActive: index == selectedIndex,
                child: TickerMode(
                  enabled: index == selectedIndex,
                  child: ExcludeFocus(
                    excluding: index != selectedIndex,
                    child: page,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    // Breakpoint 1: `< 640 px` -> bottom NavigationDock
    if (width < kMobileBreakpoint) {
      final dockInset = NavigationDock.insetOf(context);
      return Stack(
        fit: StackFit.expand,
        children: [
          BottomInsetScope(
            inset: dockInset,
            child: tabsBody,
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: NavigationDock(
              key: const ValueKey<String>('home_navigation_dock'),
              destinations: _dockDestinations,
              selectedIndex: selectedIndex,
              onSelected: _handleSelectTab,
            ),
          ),
        ],
      );
    }

    // Breakpoints 2 & 3:
    // - `640–959 px`: collapsed rail + top hamburger button opening overlay drawer
    // - `>= 960 px`: permanent expanded sidebar with in-place toggle
    final isWideDesktop = width >= kExpandedSidebarBreakpoint;
    final isWindows = !kIsWeb && platform == TargetPlatform.windows;
    final sidebarControls = DesktopWindowManager.sidebarWindowControlsFor(
      platform,
    );

    final sidebar = Surface(
      color: context.colorScheme.chromeSurface,
      shape: BorderDirectional(
        end: Divider.createBorderSide(context),
      ),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: isWindows,
        child: NavigationSidebar(
          key: const ValueKey<String>('home_navigation_sidebar'),
          destinations: _sidebarDestinations,
          selectedIndex: selectedIndex,
          expanded: isWideDesktop && _wideSidebarExpanded,
          onSelected: _handleSelectTab,
          onToggle: isWideDesktop ? _handleToggleWideSidebar : null,
          windowControls: sidebarControls,
        ),
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sidebar,
        Expanded(child: tabsBody),
      ],
    );
  }
}

// ============================================================================
// Stage 1 Interactive Placeholder Pages & Nested Sheet Verification Flow
// ============================================================================

const List<({String id, String name, String summary, int count})>
_kStage1SampleDecks = <({String id, String name, String summary, int count})>[
  (
    id: 'deck-net',
    name: '计算机网络核心概念',
    summary: 'TCP 三次握手、拥塞控制与 HTTP 缓存机制',
    count: 12,
  ),
  (
    id: 'deck-en',
    name: '英语高频词根词缀',
    summary: 'spect / dict / port 等常见词根拆解记忆',
    count: 24,
  ),
  (
    id: 'deck-algo',
    name: '数据结构与复杂度',
    summary: '红黑树、堆排序、并查集与图最短路边界条件',
    count: 18,
  ),
];

/// Default Stage 1 interactive Home placeholder view when
/// [homePageBuilderProvider] is not overridden.
class Stage1HomePlaceholderPage extends ConsumerStatefulWidget {
  const Stage1HomePlaceholderPage({
    super.key,
    required this.onOpenDecksTab,
  });

  final VoidCallback onOpenDecksTab;

  @override
  ConsumerState<Stage1HomePlaceholderPage> createState() =>
      _Stage1HomePlaceholderPageState();
}

class _Stage1HomePlaceholderPageState
    extends ConsumerState<Stage1HomePlaceholderPage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  void _openSampleDeck(BuildContext context) {
    final sample = _kStage1SampleDecks.first;
    unawaited(
      BaseNavigator.push<void>(
        context,
        Stage1DeckDetailPage(
          deckName: sample.name,
          deckSummary: sample.summary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reviewHomeBuilder = ref.watch(reviewHomeSectionBuilderProvider);
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: isCompact,
        listenable: _idleLoading,
        loading: _idleLoading,
        builder: (barContext) => const AppBar(
          title: Text('学习首页'),
        ),
      ),
      body: Builder(
        builder: (bodyContext) {
          final topPadding = bodyContext.sectionsTopPadding;
          final bottomPadding = bodyContext.bottomInset + 24;

          return SingleChildScrollView(
            key: const PageStorageKey<String>('stage1_home_scroll'),
            padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (reviewHomeBuilder != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: reviewHomeBuilder(bodyContext),
                      ),
                    const ListHeader(
                      title: '今日学习概览',
                      caption: '自然日按本地凌晨 04:00 跨天结算 · 新卡当天答对满 4 次毕业',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        spacing: 12,
                        children: const [
                          Expanded(
                            child: StatMetricTile(
                              label: '今日学习中',
                              value: '3 张',
                              caption: '还需 8 次记住',
                              tone: StatBadgeTone.primary,
                            ),
                          ),
                          Expanded(
                            child: StatMetricTile(
                              label: '今日待复习',
                              value: '9 张',
                              caption: '明日到期 5 张',
                              tone: StatBadgeTone.success,
                            ),
                          ),
                          Expanded(
                            child: StatMetricTile(
                              label: '本地卡组',
                              value: '3 组',
                              caption: '共 54 张闪卡',
                              tone: StatBadgeTone.neutral,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const ListHeader(
                      title: '快速开始',
                      caption: '阶段 1 底座验证：打开示例卡组、打开卡片编辑器并推入嵌套选组子页',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: EmptyStateCard(
                        maxWidth: double.infinity,
                        glyph: AppGlyphs.decks,
                        title: '准备开始离线闪卡学习',
                        description:
                            '支持多行正反面录入、保留 0012 前导零的标准 CSV 导入导出与每日四次学习复习。',
                        primaryAction: FilledButton.icon(
                          key: const ValueKey<String>('home_open_sample_deck'),
                          onPressed: () => _openSampleDeck(bodyContext),
                          icon: const GlyphIcon(AppGlyphs.folder, size: 18),
                          label: const Text('打开卡组'),
                        ),
                        secondaryAction: OutlinedButton.icon(
                          key: const ValueKey<String>('home_switch_to_decks'),
                          onPressed: widget.onOpenDecksTab,
                          icon: const GlyphIcon(AppGlyphs.decks, size: 18),
                          label: const Text('前往卡组库'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Default Stage 1 interactive Decks placeholder view when
/// [decksPageBuilderProvider] is not overridden.
class Stage1DecksPlaceholderPage extends StatefulWidget {
  const Stage1DecksPlaceholderPage({super.key});

  @override
  State<Stage1DecksPlaceholderPage> createState() =>
      _Stage1DecksPlaceholderPageState();
}

class _Stage1DecksPlaceholderPageState
    extends State<Stage1DecksPlaceholderPage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _idleLoading.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final normalizedQuery = _query.trim().toLowerCase();
    final filtered = _kStage1SampleDecks
        .where(
          (deck) =>
              normalizedQuery.isEmpty ||
              deck.name.toLowerCase().contains(normalizedQuery) ||
              deck.summary.toLowerCase().contains(normalizedQuery),
        )
        .toList(growable: false);

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: isCompact,
        listenable: _idleLoading,
        loading: _idleLoading,
        builder: (barContext) => const AppBar(
          title: Text('卡组库'),
        ),
      ),
      body: Builder(
        builder: (bodyContext) {
          final topPadding = bodyContext.contentTopPadding;
          final bottomPadding = bodyContext.bottomInset + 24;

          return SingleChildScrollView(
            key: const PageStorageKey<String>('stage1_decks_scroll'),
            padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    SearchField(
                      key: const ValueKey<String>('stage1_decks_search'),
                      controller: _searchController,
                      fill: bodyContext.raisedSurfaceLevel.colorOf(
                        bodyContext.colorScheme,
                      ),
                      hintText: '搜索示例卡组...',
                      onChanged: (value) => setState(() => _query = value),
                    ),
                    if (filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 32),
                        child: EmptyStateCard(
                          glyph: Glyphs.search,
                          title: '无匹配卡组',
                          description: '请尝试其他关键字或清空搜索条件。',
                        ),
                      )
                    else
                      for (final deck in filtered)
                        Card(
                          key: ValueKey<String>('stage1_deck_item_${deck.id}'),
                          radius: AppCorner.lg,
                          onPressed: () {
                            unawaited(
                              BaseNavigator.push<void>(
                                bodyContext,
                                Stage1DeckDetailPage(
                                  deckName: deck.name,
                                  deckSummary: deck.summary,
                                ),
                              ),
                            );
                          },
                          child: ListRow(
                            leading: const GlyphIcon(AppGlyphs.folder),
                            title: Text(deck.name),
                            subtitle: Text(deck.summary),
                            trailing: StatBadge(
                              label: '卡片',
                              count: deck.count,
                              tone: StatBadgeTone.primary,
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Stage 1 Deck Detail placeholder supporting opening [Stage1CardEditorSheet].
class Stage1DeckDetailPage extends StatefulWidget {
  const Stage1DeckDetailPage({
    super.key,
    required this.deckName,
    required this.deckSummary,
  });

  final String deckName;
  final String deckSummary;

  @override
  State<Stage1DeckDetailPage> createState() => _Stage1DeckDetailPageState();
}

class _Stage1DeckDetailPageState extends State<Stage1DeckDetailPage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);
  late String _lastSavedPreview = '状态码 0012：连接保持正常';

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  Future<void> _openEditorSheet(BuildContext context) async {
    final savedText = await showNestedSheet<String>(
      context,
      builder: (_) => Stage1CardEditorSheet(initialDeckName: widget.deckName),
    );
    if (savedText != null && savedText.isNotEmpty && mounted) {
      setState(() {
        _lastSavedPreview = savedText;
      });
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '已保存示例闪卡预览',
          level: BannerLevel.success,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: isCompact,
        listenable: _idleLoading,
        loading: _idleLoading,
        builder: (barContext) => AppBar(
          leading: Center(
            child: IconButton(
              tooltip: UiLocalizations.of(barContext).back,
              onPressed: () => Navigator.of(barContext).maybePop(),
              icon: GlyphIcon(Glyphs.backFor(Theme.of(barContext).platform)),
            ),
          ),
          title: Text(widget.deckName),
        ),
      ),
      body: Builder(
        builder: (bodyContext) {
          final topPadding = bodyContext.contentTopPadding;
          final bottomPadding = bodyContext.bottomInset + 24;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Card(
                      inert: true,
                      radius: AppCorner.lg,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Text(
                            widget.deckSummary,
                            style: bodyContext.listSubtitleStyle,
                          ),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                key: const ValueKey<String>(
                                  'deck_open_editor_sheet',
                                ),
                                onPressed: () => unawaited(
                                  _openEditorSheet(bodyContext),
                                ),
                                icon: const GlyphIcon(AppGlyphs.edit, size: 18),
                                label: const Text('打开编辑器面板'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Card(
                      inert: true,
                      radius: AppCorner.lg,
                      child: ListRow(
                        title: const Text('示例卡片 · 前导零保留校验'),
                        subtitle: Text(_lastSavedPreview),
                        trailing: const StatBadge(
                          label: '学习中',
                          tone: StatBadgeTone.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Stage 1 Card Editor sheet verifying that pushing a nested deck-picker page
/// via [pushNestedPage] and popping back preserves text inputs and scroll offset.
class Stage1CardEditorSheet extends StatefulWidget {
  const Stage1CardEditorSheet({
    super.key,
    required this.initialDeckName,
  });

  final String initialDeckName;

  @override
  State<Stage1CardEditorSheet> createState() => _Stage1CardEditorSheetState();
}

class _Stage1CardEditorSheetState extends State<Stage1CardEditorSheet> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);
  final TextEditingController _frontController = TextEditingController();
  final TextEditingController _backController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late String _selectedDeckName = widget.initialDeckName;

  static const List<String> _presetTags = <String>[
    '高频考点',
    '易错边界',
    '协议细节',
    '定义辨析',
    '前导零校验',
    '多行题面',
    '基础概念',
    '真题复盘',
    '公式推导',
    '算法复杂度',
    '网络分层',
    '并发安全',
  ];

  final Set<String> _selectedTags = <String>{'高频考点'};

  @override
  void dispose() {
    _idleLoading.dispose();
    _frontController.dispose();
    _backController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handlePickTargetDeck(BuildContext context) async {
    final chosen = await pushNestedPage<String>(
      context,
      builder: (_) => Stage1DeckPickerSheetPage(
        currentDeckName: _selectedDeckName,
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        _selectedDeckName = chosen;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final scheme = context.colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 460),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _idleLoading,
          loading: _idleLoading,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                tooltip: UiLocalizations.of(barContext).close,
                onPressed: () => barContext.safeNestedPop(),
                icon: const GlyphIcon(Glyphs.close),
              ),
            ),
            title: const Text('编辑闪卡'),
            actions: genActions(
              [
                FilledButton(
                  key: const ValueKey<String>('editor_save_button'),
                  onPressed: () {
                    final front = _frontController.text.trim();
                    final back = _backController.text.trim();
                    final summary = front.isEmpty && back.isEmpty
                        ? '目标卡组：$_selectedDeckName'
                        : '$front -> $back（$_selectedDeckName）';
                    barContext.safeNestedPop<String>(summary);
                  },
                  child: const Text('保存'),
                ),
              ],
              edge: AppBarActionEdge.container,
            ),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final topPadding = bodyContext.contentTopPadding;
            final bottomPadding = bodyContext.bottomInset + 20;

            return SingleChildScrollView(
              key: const ValueKey<String>('stage1_editor_scroll_view'),
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Card(
                    key: const ValueKey<String>('editor_pick_deck_tile'),
                    radius: AppCorner.lg,
                    onPressed: () => unawaited(
                      _handlePickTargetDeck(bodyContext),
                    ),
                    child: ListRow(
                      leading: const GlyphIcon(AppGlyphs.folder),
                      title: const Text('选择目标卡组'),
                      subtitle: Text(_selectedDeckName),
                      trailing: const GlyphIcon(
                        Glyphs.chevronForward,
                        size: 18,
                      ),
                    ),
                  ),
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Text('正面（问题）', style: bodyContext.listTitleStyle),
                        TextField(
                          key: const ValueKey<String>('editor_front_input'),
                          controller: _frontController,
                          maxLines: 3,
                          minLines: 2,
                          decoration: InputDecoration(
                            hintText: '输入多行问题内容...',
                            filled: true,
                            fillColor: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Text('背面（答案）', style: bodyContext.listTitleStyle),
                        TextField(
                          key: const ValueKey<String>('editor_back_input'),
                          controller: _backController,
                          maxLines: 3,
                          minLines: 2,
                          decoration: InputDecoration(
                            hintText: '输入答案（例如保留前导零 0012）...',
                            filled: true,
                            fillColor: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Text('历史标签复用', style: bodyContext.listTitleStyle),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final tag in _presetTags)
                              Chip(
                                label: tag,
                                selected: _selectedTags.contains(tag),
                                onPressed: () {
                                  setState(() {
                                    if (!_selectedTags.remove(tag)) {
                                      _selectedTags.add(tag);
                                    }
                                  });
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  for (var i = 1; i <= 6; i++)
                    Card(
                      inert: true,
                      radius: AppCorner.md,
                      child: ListRow(
                        title: Text('制卡排版提示 #$i'),
                        subtitle: const Text(
                          '在嵌套面板推入选择目标卡组子页并返回后，本滚动偏移与已输入草稿保持不变。',
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Nested child page pushed inside [Stage1CardEditorSheet]'s [NestedPagedSheet].
class Stage1DeckPickerSheetPage extends StatefulWidget {
  const Stage1DeckPickerSheetPage({
    super.key,
    required this.currentDeckName,
  });

  final String currentDeckName;

  @override
  State<Stage1DeckPickerSheetPage> createState() =>
      _Stage1DeckPickerSheetPageState();
}

class _Stage1DeckPickerSheetPageState extends State<Stage1DeckPickerSheetPage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 400),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _idleLoading,
          loading: _idleLoading,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('nested_deck_picker_back'),
                tooltip: UiLocalizations.of(barContext).back,
                onPressed: () => Navigator.of(barContext).pop(),
                icon: GlyphIcon(Glyphs.backFor(Theme.of(barContext).platform)),
              ),
            ),
            title: const Text('选择目标卡组'),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final topPadding = bodyContext.contentTopPadding;
            final bottomPadding = bodyContext.bottomInset + 20;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  for (final deck in _kStage1SampleDecks)
                    Card(
                      key: ValueKey<String>('nested_pick_deck_${deck.id}'),
                      radius: AppCorner.lg,
                      isSelected: deck.name == widget.currentDeckName,
                      onPressed: () {
                        Navigator.of(bodyContext).pop<String>(deck.name);
                      },
                      child: ListRow(
                        leading: const GlyphIcon(AppGlyphs.folder),
                        title: Text(deck.name),
                        subtitle: Text(deck.summary),
                        trailing: deck.name == widget.currentDeckName
                            ? const GlyphIcon(Glyphs.check, size: 18)
                            : null,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
