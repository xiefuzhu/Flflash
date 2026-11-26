import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/app_providers.dart';
import '../../core/models/models.dart';
import '../../core/platform/file_transfer_service.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import 'card_editor_sheet.dart';
import 'deck_detail_page.dart';
import 'decks_providers.dart';

/// Decks library view displaying all local decks with statistics, quick review
/// launch, deck creation/renaming `FormSheet`, CSV export/share, AI quiz, and
/// cascading delete confirmation.
class DecksPage extends ConsumerStatefulWidget {
  const DecksPage({super.key});

  @override
  ConsumerState<DecksPage> createState() => _DecksPageState();
}

class _DecksPageState extends ConsumerState<DecksPage> {
  final ValueNotifier<bool> _busy = ValueNotifier<bool>(false);
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'decks_page_search');
  String _searchQuery = '';

  @override
  void dispose() {
    _busy.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleCreateDeck(BuildContext context) async {
    final created = await showDeckFormSheet(context);
    if (created != null && context.mounted) {
      BannerHost.maybeOf(context)?.show(
        '已创建卡组「${created.name}」',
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

  Future<void> _handleRenameDeck(BuildContext context, DeckSummary deck) async {
    final updated = await showDeckFormSheet(context, existingDeck: deck);
    if (updated != null && context.mounted) {
      BannerHost.maybeOf(context)?.show(
        '已更新卡组「${updated.name}」',
        level: BannerLevel.success,
      );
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

  Future<void> _handleStartDeckReview(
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
          '复习模块尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '启动复习失败：$error',
          level: BannerLevel.error,
        );
      }
    }
  }

  Future<void> _handleOpenAiQuiz(
    BuildContext context,
    DeckSummary deck,
  ) async {
    try {
      await ref
          .read(appFeatureLauncherProvider)
          .openAiQuiz(context, deckId: deck.id);
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          'AI 测验模块尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '打开 AI 测验失败：$error',
          level: BannerLevel.error,
        );
      }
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

  Future<void> _handleExportDeckCsv(
    BuildContext context,
    DeckSummary deck,
  ) async {
    if (_busy.value) {
      return;
    }
    _busy.value = true;
    try {
      final csvService = ref.read(csvExchangeServiceProvider);
      final transfer = ref.read(fileTransferServiceProvider);
      final bytes = await csvService.exportDeckCsv(deck.id);
      final suggestedName = sanitizeCsvFileName('${deck.name}.csv');
      final savedPath = await transfer.saveCsvFile(
        suggestedFileName: suggestedName,
        bytes: bytes,
      );
      if (!context.mounted || savedPath == null) {
        return;
      }
      BannerHost.maybeOf(context)?.show(
        '已导出卡组「${deck.name}」至 $savedPath',
        level: BannerLevel.success,
      );
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          'CSV 导出服务尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '导出 CSV 失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _busy.value = false;
      }
    }
  }

  Future<void> _handleShareDeckCsv(
    BuildContext context,
    DeckSummary deck,
  ) async {
    if (_busy.value) {
      return;
    }
    _busy.value = true;
    try {
      final csvService = ref.read(csvExchangeServiceProvider);
      final transfer = ref.read(fileTransferServiceProvider);
      final bytes = await csvService.exportDeckCsv(deck.id);
      final fileName = sanitizeCsvFileName('${deck.name}.csv');
      final outcome = await transfer.shareCsvFile(
        fileName: fileName,
        bytes: bytes,
      );
      if (!context.mounted) {
        return;
      }
      switch (outcome.kind) {
        case ShareOutcomeKind.shared:
          BannerHost.maybeOf(context)?.show(
            '已发起卡组「${deck.name}」CSV 分享',
            level: BannerLevel.success,
          );
        case ShareOutcomeKind.savedFallback:
          BannerHost.maybeOf(context)?.show(
            '已回退保存 CSV 文件至 ${outcome.savedPath ?? fileName}',
            level: BannerLevel.success,
          );
        case ShareOutcomeKind.cancelled:
          break;
      }
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          'CSV 分享服务尚未装配，将在集成阶段打通。',
          level: BannerLevel.info,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '分享 CSV 失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _busy.value = false;
      }
    }
  }

  Future<void> _handleDeleteDeck(BuildContext context, DeckSummary deck) async {
    if (_busy.value) {
      return;
    }
    final confirmed = await showFloatingDialog<bool>(
      context: sheetNavigatorOf(context).context,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: '删除卡组「${deck.name}」？',
          destructive: true,
          actions: [
            TextButton(
              key: const ValueKey<String>('delete_deck_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const ValueKey<String>('delete_deck_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认删除'),
            ),
          ],
          child: Text(
            '该操作将级联删除组内全部 ${deck.totalCards} 张卡片及对应的学习进度与复习记录，且无法恢复。',
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    _busy.value = true;
    try {
      await ref.read(deckRepositoryProvider).deleteDeck(deck.id);
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '已删除卡组「${deck.name}」',
          level: BannerLevel.success,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '删除卡组失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _busy.value = false;
      }
    }
  }

  List<PopupMenuItem> _buildDeckMenuItems(
    BuildContext context,
    DeckSummary deck,
  ) {
    return <PopupMenuItem>[
      PopupMenuItem(
        label: '重命名卡组',
        glyph: AppGlyphs.edit,
        onPressed: () => unawaited(_handleRenameDeck(context, deck)),
      ),
      PopupMenuItem(
        label: 'AI 测验',
        glyph: AppGlyphs.quiz,
        onPressed: () => unawaited(_handleOpenAiQuiz(context, deck)),
      ),
      PopupMenuItem(
        label: '导出 CSV',
        glyph: AppGlyphs.exportCsv,
        onPressed: () => unawaited(_handleExportDeckCsv(context, deck)),
      ),
      PopupMenuItem(
        label: '分享 CSV',
        glyph: DecksFeatureGlyphs.share,
        onPressed: () => unawaited(_handleShareDeckCsv(context, deck)),
      ),
      PopupMenuItem(
        label: '删除卡组',
        glyph: DecksFeatureGlyphs.trash,
        danger: true,
        section: const PopupMenuSection(),
        onPressed: () => unawaited(_handleDeleteDeck(context, deck)),
      ),
    ];
  }

  Widget _buildDeckCard(BuildContext context, DeckSummary deck) {
    final menuItems = _buildDeckMenuItems(context, deck);
    final quotaexhausted =
        deck.newCardCount > 0 && deck.remainingDailyNewQuota <= 0;

    return ContextMenuRegion(
      menuItems: menuItems,
      child: Card(
        key: ValueKey<String>('deck_list_card_${deck.id}'),
        radius: AppCorner.lg,
        onPressed: () => unawaited(_handleOpenDeckDetail(context, deck)),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: GlyphIcon(
                    AppGlyphs.folder,
                    size: 22,
                    color: context.colorScheme.primary,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        deck.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.headline.of(context),
                      ),
                      if (deck.description.isNotEmpty)
                        Text(
                          deck.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.listSubtitleStyle,
                        ),
                    ],
                  ),
                ),
                PopupAnchor(
                  targetBuilder: (open) => IconButton(
                    key: ValueKey<String>('deck_card_menu_${deck.id}'),
                    tooltip: UiLocalizations.of(context).more,
                    onPressed: open,
                    icon: const GlyphIcon(Glyphs.more, size: 18),
                  ),
                  popupBuilder: (_) => PopupMenu(items: menuItems),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatBadge(
                  label: '共 ${deck.totalCards} 张',
                  tone: StatBadgeTone.neutral,
                ),
                StatBadge(
                  label: '今日待复习 ${deck.dueReviewCount}',
                  tone: deck.dueReviewCount > 0
                      ? StatBadgeTone.primary
                      : StatBadgeTone.neutral,
                ),
                StatBadge(
                  label: '新卡 ${deck.newCardCount}',
                  tone: deck.newCardCount > 0
                      ? StatBadgeTone.success
                      : StatBadgeTone.neutral,
                ),
                StatBadge(
                  label: quotaexhausted
                      ? '今日新卡已达上限'
                      : '今日新卡额度 ${deck.remainingDailyNewQuota}',
                  tone: quotaexhausted
                      ? StatBadgeTone.warning
                      : StatBadgeTone.neutral,
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                OutlinedButton(
                  key: ValueKey<String>('deck_card_manage_${deck.id}'),
                  onPressed: () =>
                      unawaited(_handleOpenDeckDetail(context, deck)),
                  child: const Text('管理卡片'),
                ),
                FilledButton.icon(
                  key: ValueKey<String>('deck_card_review_${deck.id}'),
                  onPressed: () =>
                      unawaited(_handleStartDeckReview(context, deck)),
                  icon: const GlyphIcon(AppGlyphs.play, size: 16),
                  label: const Text('开始复习'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final decksAsync = ref.watch(deckSummariesProvider);

    final shortcuts = <ShortcutBinding>[
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyN,
        platform: platform,
        allowWhenEditingText: false,
        onTrigger: () => unawaited(_handleCreateDeck(context)),
      ),
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyI,
        platform: platform,
        allowWhenEditingText: false,
        onTrigger: () => unawaited(_handleOpenCsvImport(context)),
      ),
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyF,
        platform: platform,
        allowWhenEditingText: true,
        onTrigger: () => _searchFocusNode.requestFocus(),
      ),
    ];

    return AppShortcutScope(
      bindings: shortcuts,
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _busy,
          loading: _busy,
          builder: (barContext) => AppBar(
            title: const Text('卡组库'),
            actions: genActions(
              [
                OutlinedButton(
                  key: const ValueKey<String>('decks_import_csv_button'),
                  onPressed: () => unawaited(_handleOpenCsvImport(barContext)),
                  child: const Text('导入 CSV'),
                ),
                FilledButton(
                  key: const ValueKey<String>('decks_create_deck_button'),
                  onPressed: () => unawaited(_handleCreateDeck(barContext)),
                  child: const Text('新建卡组'),
                ),
              ],
              edge: AppBarActionEdge.container,
            ),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final scheme = bodyContext.colorScheme;
            final topPadding = bodyContext.contentTopPadding;
            final bottomPadding = bodyContext.bottomInset + 24;

            return SingleChildScrollView(
              key: const PageStorageKey<String>('decks_page_scroll'),
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: decksAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(child: ActivityIndicator()),
                    ),
                    error: (error, _) => EmptyStateCard(
                      title: '读取卡组列表失败',
                      description: '$error',
                      glyph: AppGlyphs.info,
                    ),
                    data: (decks) {
                      if (decks.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: EmptyStateCard(
                            maxWidth: 520,
                            glyph: AppGlyphs.decks,
                            title: '还没有本地卡组',
                            description:
                                '新建第一个卡组开始离线连续制卡，或导入标准 CSV 备份还原已有卡片。',
                            primaryAction: FilledButton.icon(
                              key: const ValueKey<String>(
                                'decks_empty_create_button',
                              ),
                              onPressed: () =>
                                  unawaited(_handleCreateDeck(bodyContext)),
                              icon: const GlyphIcon(AppGlyphs.add, size: 18),
                              label: const Text('新建卡组'),
                            ),
                            secondaryAction: OutlinedButton.icon(
                              key: const ValueKey<String>(
                                'decks_empty_import_button',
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

                      final query = _searchQuery.trim().toLowerCase();
                      final filtered = query.isEmpty
                          ? decks
                          : decks
                                .where(
                                  (d) =>
                                      d.name.toLowerCase().contains(query) ||
                                      d.description.toLowerCase().contains(
                                        query,
                                      ),
                                )
                                .toList(growable: false);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          SearchField(
                            key: const ValueKey<String>('decks_search_field'),
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            hintText: '搜索卡组名称或简介...',
                            fill: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                            onChanged: (value) {
                              setState(() {
                                _searchQuery = value;
                              });
                            },
                          ),
                          if (filtered.isEmpty)
                            EmptyStateCard(
                              glyph: Glyphs.search,
                              title: UiLocalizations.of(
                                bodyContext,
                              ).noSearchResults,
                              description: '未找到匹配的卡组名称或简介。',
                            )
                          else
                            for (final deck in filtered)
                              _buildDeckCard(bodyContext, deck),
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
