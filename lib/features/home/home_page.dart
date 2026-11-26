import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/app_providers.dart';
import '../../core/models/models.dart';
import '../../ui/home_shell.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import '../decks/card_editor_sheet.dart';
import '../decks/deck_detail_page.dart';
import '../decks/decks_providers.dart';

/// Primary Home ("学习首页") view rendering empty-library onboarding when no
/// decks exist, or rendering [reviewHomeSectionBuilderProvider] (with a clean
/// aggregated due-summary fallback) alongside studyable/recent deck shortcuts.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  Future<void> _handleCreateDeckAndStartMakingCards(
    BuildContext context,
  ) async {
    final created = await showDeckFormSheet(context);
    if (created != null && context.mounted) {
      BannerHost.maybeOf(context)?.show(
        '已创建卡组「${created.name}」，可立即开始制卡',
        level: BannerLevel.success,
      );
      await BaseNavigator.push<void>(
        context,
        DeckDetailPage(
          deckId: created.id,
          initialDeckName: created.name,
          autoOpenCreatorOnNarrow: true,
        ),
      );
    }
  }

  Future<void> _handleOpenCsvImport(BuildContext context) async {
    try {
      await ref.read(appFeatureLauncherProvider).openCsvImportFlow(context);
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          'CSV 导入流程尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '打开 CSV 导入失败：$error',
          level: BannerLevel.error,
        );
      }
    }
  }

  Future<void> _handleOpenAllDueReview(BuildContext context) async {
    try {
      await ref.read(appFeatureLauncherProvider).openAllDueReview(context);
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '复习流程尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '开启全部待复习失败：$error',
          level: BannerLevel.error,
        );
      }
    }
  }

  Future<void> _handleOpenDeckReview(
    BuildContext context,
    DeckSummary deck,
  ) async {
    try {
      await ref
          .read(appFeatureLauncherProvider)
          .openDeckReview(context, deck.id);
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '复习流程尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '开启卡组复习失败：$error',
          level: BannerLevel.error,
        );
      }
    }
  }

  Future<void> _handleOpenDeckDetail(
    BuildContext context,
    DeckSummary deck,
  ) async {
    await BaseNavigator.push<void>(
      context,
      DeckDetailPage(
        deckId: deck.id,
        initialDeckName: deck.name,
      ),
    );
  }

  void _handleSwitchToDecksTab(BuildContext context) {
    try {
      ref.read(appFeatureLauncherProvider).switchToTab(context, 1);
    } on UnimplementedError {
      ref.read(homeTabIndexProvider.notifier).select(1);
    }
  }

  Widget _buildFallbackReviewOverview(
    BuildContext context,
    List<DeckSummary> decks,
  ) {
    var totalCards = 0;
    var totalDueReview = 0;
    var totalLearning = 0;
    var totalAvailableNew = 0;
    for (final deck in decks) {
      totalCards += deck.totalCards;
      totalDueReview += deck.dueReviewCount;
      totalLearning += deck.learningCount;
      totalAvailableNew += deck.availableNewToday;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tiles = <Widget>[
                StatMetricTile(
                  label: '今日学习中',
                  value: '$totalLearning 张',
                  caption: '每日四次记住即毕业',
                  tone: totalLearning > 0
                      ? StatBadgeTone.primary
                      : StatBadgeTone.neutral,
                ),
                StatMetricTile(
                  label: '今日待复习',
                  value: '$totalDueReview 张',
                  caption: '含学习中与已到期卡',
                  tone: totalDueReview > 0
                      ? StatBadgeTone.success
                      : StatBadgeTone.neutral,
                ),
                StatMetricTile(
                  label: '本地卡组',
                  value: '${decks.length} 组',
                  caption: '共 $totalCards 张 · 可引新卡 $totalAvailableNew 张',
                  tone: StatBadgeTone.neutral,
                ),
              ];

              if (constraints.maxWidth < 600) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: tiles,
                );
              }
              return Row(
                spacing: 12,
                children: [
                  for (final tile in tiles) Expanded(child: tile),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Card(
            inert: true,
            radius: AppCorner.lg,
            padding: const EdgeInsets.all(18),
            child: Row(
              spacing: 14,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        totalDueReview > 0
                            ? '今日共有 $totalDueReview 张待复习闪卡'
                            : '今日正式到期任务已清空',
                        style: AppTextStyle.headline.of(context),
                      ),
                      Text(
                        totalDueReview > 0
                            ? '汇总全库学习中与已到期复习卡，单次最多抽取 20 张。'
                            : '可选择下方卡组学习新卡，或在卡组内开启自由加练。',
                        style: context.listSubtitleStyle,
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  key: const ValueKey<String>('home_open_all_due_button'),
                  onPressed: () => unawaited(_handleOpenAllDueReview(context)),
                  icon: const GlyphIcon(AppGlyphs.play, size: 18),
                  label: const Text('今日全部待复习'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickDeckItem(BuildContext context, DeckSummary deck) {
    return Card(
      key: ValueKey<String>('home_deck_shortcut_${deck.id}'),
      radius: AppCorner.lg,
      onPressed: () => unawaited(_handleOpenDeckDetail(context, deck)),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            children: [
              GlyphIcon(
                AppGlyphs.folder,
                size: 20,
                color: context.colorScheme.primary,
              ),
              Expanded(
                child: Text(
                  deck.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.listTitleStyle,
                ),
              ),
              StatBadge(
                label: '待复习 ${deck.dueReviewCount}',
                tone: deck.dueReviewCount > 0
                    ? StatBadgeTone.primary
                    : StatBadgeTone.neutral,
              ),
              StatBadge(
                label: '新卡 ${deck.availableNewToday}/${deck.newCardCount}',
                tone: deck.availableNewToday > 0
                    ? StatBadgeTone.success
                    : StatBadgeTone.neutral,
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  deck.description.isNotEmpty
                      ? deck.description
                      : '共 ${deck.totalCards} 张闪卡 · 今日剩余新卡额度 ${deck.remainingDailyNewQuota}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.listSubtitleStyle,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: ValueKey<String>('home_deck_manage_${deck.id}'),
                onPressed: () => unawaited(_handleOpenDeckDetail(context, deck)),
                child: const Text('管理'),
              ),
              const SizedBox(width: 4),
              FilledButton(
                key: ValueKey<String>('home_deck_review_${deck.id}'),
                onPressed: () => unawaited(_handleOpenDeckReview(context, deck)),
                child: const Text('开始复习'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final decksAsync = ref.watch(deckSummariesProvider);
    final reviewSectionBuilder = ref.watch(reviewHomeSectionBuilderProvider);

    final shortcuts = <ShortcutBinding>[
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyN,
        platform: platform,
        allowWhenEditingText: false,
        onTrigger: () =>
            unawaited(_handleCreateDeckAndStartMakingCards(context)),
      ),
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyI,
        platform: platform,
        allowWhenEditingText: false,
        onTrigger: () => unawaited(_handleOpenCsvImport(context)),
      ),
    ];

    return AppShortcutScope(
      bindings: shortcuts,
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _idleLoading,
          loading: _idleLoading,
          builder: (barContext) => AppBar(
            title: const Text('学习首页'),
            actions: genActions(
              [
                OutlinedButton(
                  key: const ValueKey<String>('home_bar_import_csv_button'),
                  onPressed: () => unawaited(_handleOpenCsvImport(barContext)),
                  child: const Text('导入 CSV'),
                ),
                FilledButton(
                  key: const ValueKey<String>('home_bar_create_deck_button'),
                  onPressed: () => unawaited(
                    _handleCreateDeckAndStartMakingCards(barContext),
                  ),
                  child: const Text('新建卡组'),
                ),
              ],
              edge: AppBarActionEdge.container,
            ),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final topPadding = bodyContext.sectionsTopPadding;
            final bottomPadding = bodyContext.bottomInset + 24;

            return SingleChildScrollView(
              key: const PageStorageKey<String>('home_page_scroll'),
              padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: decksAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(child: ActivityIndicator()),
                    ),
                    error: (error, _) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: EmptyStateCard(
                        title: '加载首页数据失败',
                        description: '$error',
                        glyph: AppGlyphs.info,
                      ),
                    ),
                    data: (decks) {
                      if (decks.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
                          child: EmptyStateCard(
                            maxWidth: 540,
                            glyph: AppGlyphs.decks,
                            title: '欢迎使用 mc00Flash 离线闪卡',
                            description:
                                '当前本地卡库为空。你可以立即新建第一个卡组开启连续键盘制卡，或导入已有标准 CSV 文件恢复学习卡库。',
                            primaryAction: FilledButton.icon(
                              key: const ValueKey<String>(
                                'home_onboarding_create_deck_button',
                              ),
                              onPressed: () => unawaited(
                                _handleCreateDeckAndStartMakingCards(
                                  bodyContext,
                                ),
                              ),
                              icon: const GlyphIcon(AppGlyphs.add, size: 18),
                              label: const Text('新建卡组'),
                            ),
                            secondaryAction: OutlinedButton.icon(
                              key: const ValueKey<String>(
                                'home_onboarding_import_csv_button',
                              ),
                              onPressed: () =>
                                  unawaited(_handleOpenCsvImport(bodyContext)),
                              icon: const GlyphIcon(
                                AppGlyphs.importCsv,
                                size: 18,
                              ),
                              label: const Text('导入 CSV'),
                            ),
                          ),
                        );
                      }

                      // Prioritize decks with studyable cards today, then recent updatedAtMs.
                      final prioritizedDecks = List<DeckSummary>.of(decks)
                        ..sort((a, b) {
                          final aStudy = a.hasStudyableCardsToday ? 0 : 1;
                          final bStudy = b.hasStudyableCardsToday ? 0 : 1;
                          if (aStudy != bStudy) {
                            return aStudy.compareTo(bStudy);
                          }
                          final dueCmp = b.dueReviewCount.compareTo(
                            a.dueReviewCount,
                          );
                          if (dueCmp != 0) {
                            return dueCmp;
                          }
                          return b.updatedAtMs.compareTo(a.updatedAtMs);
                        });
                      final displayedDecks = prioritizedDecks
                          .take(6)
                          .toList(growable: false);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          if (reviewSectionBuilder != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Builder(builder: reviewSectionBuilder),
                            )
                          else
                            _buildFallbackReviewOverview(bodyContext, decks),
                          ListHeader(
                            title: '待学与最近卡组',
                            caption: '点击卡片进入管理与制卡，或直接开始单组复习',
                            trailing: TextButton(
                              key: const ValueKey<String>(
                                'home_view_all_decks_button',
                              ),
                              onPressed: () =>
                                  _handleSwitchToDecksTab(bodyContext),
                              child: const Text('全部卡组'),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 10,
                              children: [
                                for (final deck in displayedDecks)
                                  _buildQuickDeckItem(bodyContext, deck),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
