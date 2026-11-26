import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/app_providers.dart';
import '../../core/models/models.dart';
import '../../core/platform/file_transfer_service.dart';
import '../../ui/nested_sheet.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import 'card_editor_sheet.dart';
import 'decks_providers.dart';

/// Breakpoint (`>= 1024 px`) at which [DeckDetailPage] mounts a permanent
/// side-by-side [CardEditorPane] on the right.
const double kDeckDetailSplitBreakpoint = 1024.0;

/// Deck detail view providing real-time search, tag filtering, multi-selection
/// batch actions (`FloatingFootBar`), and responsive `< 1024 px` sheet editing
/// vs `>= 1024 px` side-by-side split-pane editing.
class DeckDetailPage extends ConsumerStatefulWidget {
  const DeckDetailPage({
    super.key,
    required this.deckId,
    this.initialDeckName,
    this.autoOpenCreatorOnNarrow = false,
  });

  final String deckId;
  final String? initialDeckName;
  final bool autoOpenCreatorOnNarrow;

  @override
  ConsumerState<DeckDetailPage> createState() => _DeckDetailPageState();
}

class _DeckDetailPageState extends ConsumerState<DeckDetailPage> {
  final ValueNotifier<bool> _busy = ValueNotifier<bool>(false);
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode(
    debugLabel: 'deck_detail_search',
  );
  final GlobalKey<CardEditorSheetState> _embeddedEditorKey =
      GlobalKey<CardEditorSheetState>(debugLabel: 'deck_detail_embedded_editor');
  final GlobalKey _bodySubtreeKey = GlobalKey(
    debugLabel: 'deck_detail_body_subtree',
  );

  Flashcard? _wideEditingCard;
  bool _didAutoOpenNarrowCreator = false;
  bool _allowPagePop = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoOpenCreatorOnNarrow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _didAutoOpenNarrowCreator) {
          return;
        }
        _didAutoOpenNarrowCreator = true;
        final width = MediaQuery.sizeOf(context).width;
        if (width < kDeckDetailSplitBreakpoint) {
          unawaited(_openCardEditorNarrow(context));
        } else {
          _embeddedEditorKey.currentState?.loadTarget(
            deckId: widget.deckId,
            deckNameFallback: widget.initialDeckName,
            requestFrontFocus: true,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _busy.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  String _resolvedDeckName(DeckSummary? summary) {
    return summary?.name ?? widget.initialDeckName ?? '卡组详情';
  }

  Future<void> _handleBackRequest(BuildContext context) async {
    final uiState = ref.read(deckDetailUiProvider(widget.deckId));
    if (uiState.isSelectionMode) {
      ref.read(deckDetailUiProvider(widget.deckId).notifier).exitSelectionMode();
      return;
    }

    final editorState = _embeddedEditorKey.currentState;
    if (editorState != null && editorState.isDirty) {
      final canDiscard = await editorState.confirmDiscardIfDirty();
      if (!canDiscard || !context.mounted) {
        return;
      }
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _allowPagePop = true;
    });
    if (Navigator.maybeOf(context)?.canPop() ?? false) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openCardEditorNarrow(
    BuildContext context, {
    Flashcard? card,
  }) async {
    final summary = ref.read(deckSummaryByIdProvider(widget.deckId)).asData?.value;
    await CardEditorSheet.show(
      context,
      deckId: widget.deckId,
      initialDeckName: _resolvedDeckName(summary),
      card: card,
    );
  }

  Future<void> _handleCreateNewCard(
    BuildContext context, {
    required bool isWideSplit,
  }) async {
    if (!isWideSplit) {
      await _openCardEditorNarrow(context);
      return;
    }

    final editorState = _embeddedEditorKey.currentState;
    if (editorState != null) {
      final allowed = await editorState.confirmDiscardIfDirty();
      if (!allowed || !mounted) {
        return;
      }
      final summary =
          ref.read(deckSummaryByIdProvider(widget.deckId)).asData?.value;
      setState(() {
        _wideEditingCard = null;
      });
      editorState.loadTarget(
        deckId: widget.deckId,
        deckNameFallback: _resolvedDeckName(summary),
        requestFrontFocus: true,
      );
    }
  }

  Future<void> _handleTapCard(
    BuildContext context,
    Flashcard card, {
    required bool isWideSplit,
  }) async {
    final uiController = ref.read(deckDetailUiProvider(widget.deckId).notifier);
    final uiState = ref.read(deckDetailUiProvider(widget.deckId));
    if (uiState.isSelectionMode) {
      uiController.toggleCardSelection(card.id);
      return;
    }

    if (!isWideSplit) {
      await _openCardEditorNarrow(context, card: card);
      return;
    }

    if (_wideEditingCard?.id == card.id &&
        _embeddedEditorKey.currentState?.isEditingExisting == true) {
      return;
    }

    final editorState = _embeddedEditorKey.currentState;
    if (editorState != null) {
      final allowed = await editorState.confirmDiscardIfDirty();
      if (!allowed || !mounted) {
        return;
      }
      final summary =
          ref.read(deckSummaryByIdProvider(widget.deckId)).asData?.value;
      setState(() {
        _wideEditingCard = card;
      });
      editorState.loadTarget(
        deckId: widget.deckId,
        deckNameFallback: _resolvedDeckName(summary),
        card: card,
      );
    } else {
      setState(() {
        _wideEditingCard = card;
      });
    }
  }

  Future<void> _handleStartDeckReview(BuildContext context) async {
    try {
      await ref
          .read(appFeatureLauncherProvider)
          .openDeckReview(context, widget.deckId);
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
          '开启复习失败：$error',
          level: BannerLevel.error,
        );
      }
    }
  }

  Future<void> _handleOpenAiQuiz(
    BuildContext context, {
    List<String>? selectedCardIds,
  }) async {
    try {
      await ref.read(appFeatureLauncherProvider).openAiQuiz(
        context,
        deckId: widget.deckId,
        selectedCardIds: selectedCardIds,
      );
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
      await ref.read(appFeatureLauncherProvider).openCsvImportFlow(
        context,
        defaultDeckId: widget.deckId,
      );
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          'CSV 导入面板尚未装配，将在集成阶段打通。',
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

  Future<void> _handleMoveCards(
    BuildContext context,
    Set<String> cardIds, {
    bool exitSelectionAfter = false,
  }) async {
    if (cardIds.isEmpty || _busy.value) {
      if (cardIds.isEmpty) {
        BannerHost.maybeOf(context)?.show(
          '请先选择至少一张卡片',
          level: BannerLevel.info,
        );
      }
      return;
    }

    final targetDeck = await showNestedSheet<DeckSummary>(
      context,
      form: true,
      builder: (_) => DeckPickerSheetPage(
        currentDeckId: widget.deckId,
        title: '移动到其他卡组',
        excludeDeckIds: <String>{widget.deckId},
      ),
    );
    if (targetDeck == null || !mounted || targetDeck.id == widget.deckId) {
      return;
    }

    _busy.value = true;
    try {
      await ref
          .read(deckRepositoryProvider)
          .moveCardsToDeck(Set<String>.of(cardIds), targetDeck.id);
      if (!mounted) {
        return;
      }
      if (_wideEditingCard != null && cardIds.contains(_wideEditingCard!.id)) {
        setState(() {
          _wideEditingCard = null;
        });
        _embeddedEditorKey.currentState?.loadTarget(deckId: widget.deckId);
      }
      if (exitSelectionAfter) {
        ref
            .read(deckDetailUiProvider(widget.deckId).notifier)
            .exitSelectionMode();
      }
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '已移动 ${cardIds.length} 张卡片至「${targetDeck.name}」',
          level: BannerLevel.success,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '移动卡片失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _busy.value = false;
      }
    }
  }

  Future<void> _handleDeleteCards(
    BuildContext context,
    Set<String> cardIds, {
    bool exitSelectionAfter = false,
  }) async {
    if (cardIds.isEmpty || _busy.value) {
      if (cardIds.isEmpty) {
        BannerHost.maybeOf(context)?.show(
          '请先勾选要删除的卡片',
          level: BannerLevel.info,
        );
      }
      return;
    }

    final confirmed = await showFloatingDialog<bool>(
      context: sheetNavigatorOf(context).context,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: cardIds.length == 1
              ? '删除这张卡片？'
              : '批量删除 ${cardIds.length} 张卡片？',
          destructive: true,
          actions: [
            TextButton(
              key: const ValueKey<String>('delete_cards_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const ValueKey<String>('delete_cards_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
          child: Text(
            cardIds.length == 1
                ? '删除后该卡片及其学习进度将被永久移除。'
                : '将永久移除已勾选的 ${cardIds.length} 张卡片及其学习记录，未勾选的卡片不受影响。',
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    _busy.value = true;
    try {
      await ref
          .read(deckRepositoryProvider)
          .deleteCards(Set<String>.of(cardIds));
      if (!mounted) {
        return;
      }
      if (_wideEditingCard != null && cardIds.contains(_wideEditingCard!.id)) {
        setState(() {
          _wideEditingCard = null;
        });
        _embeddedEditorKey.currentState?.loadTarget(deckId: widget.deckId);
      }
      if (exitSelectionAfter) {
        ref
            .read(deckDetailUiProvider(widget.deckId).notifier)
            .exitSelectionMode();
      }
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '已删除 ${cardIds.length} 张卡片',
          level: BannerLevel.success,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '删除卡片失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _busy.value = false;
      }
    }
  }

  Future<void> _handleExportCardsCsv(
    BuildContext context,
    Set<String> cardIds,
    String deckName,
  ) async {
    if (cardIds.isEmpty || _busy.value) {
      if (cardIds.isEmpty) {
        BannerHost.maybeOf(context)?.show(
          '请先勾选要导出的卡片',
          level: BannerLevel.info,
        );
      }
      return;
    }

    _busy.value = true;
    try {
      final csvService = ref.read(csvExchangeServiceProvider);
      final transfer = ref.read(fileTransferServiceProvider);
      final bytes = await csvService.exportCardsCsv(cardIds);
      final suggestedName = sanitizeCsvFileName(
        '${deckName}_选中${cardIds.length}张.csv',
      );
      final savedPath = await transfer.saveCsvFile(
        suggestedFileName: suggestedName,
        bytes: bytes,
      );
      if (!context.mounted || savedPath == null) {
        return;
      }
      BannerHost.maybeOf(context)?.show(
        '已导出 ${cardIds.length} 张卡片至 $savedPath',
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

  Future<void> _handleShareCardsCsv(
    BuildContext context,
    Set<String> cardIds,
    String deckName,
  ) async {
    if (cardIds.isEmpty || _busy.value) {
      if (cardIds.isEmpty) {
        BannerHost.maybeOf(context)?.show(
          '请先勾选要分享的卡片',
          level: BannerLevel.info,
        );
      }
      return;
    }

    _busy.value = true;
    try {
      final csvService = ref.read(csvExchangeServiceProvider);
      final transfer = ref.read(fileTransferServiceProvider);
      final bytes = await csvService.exportCardsCsv(cardIds);
      final fileName = sanitizeCsvFileName(
        '${deckName}_分享${cardIds.length}张.csv',
      );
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
            '已发起 ${cardIds.length} 张卡片的 CSV 分享',
            level: BannerLevel.success,
          );
        case ShareOutcomeKind.savedFallback:
          BannerHost.maybeOf(context)?.show(
            '当前平台已回退保存 CSV 至 ${outcome.savedPath ?? fileName}',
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

  Widget _buildSummaryAndToolbarCard(
    BuildContext context, {
    required DeckSummary? summary,
    required bool isWideSplit,
  }) {
    final total = summary?.totalCards ?? 0;
    final due = summary?.dueReviewCount ?? 0;
    final newCount = summary?.newCardCount ?? 0;
    final remainingQuota = summary?.remainingDailyNewQuota ?? 0;

    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatBadge(label: '共 $total 张', tone: StatBadgeTone.neutral),
              StatBadge(
                label: '待复习 $due',
                tone: due > 0 ? StatBadgeTone.primary : StatBadgeTone.neutral,
              ),
              StatBadge(
                label: '新卡 $newCount',
                tone: newCount > 0
                    ? StatBadgeTone.success
                    : StatBadgeTone.neutral,
              ),
              StatBadge(
                label:
                    remainingQuota > 0 ? '今日新卡额度 $remainingQuota' : '今日新卡已达上限',
                tone: remainingQuota > 0
                    ? StatBadgeTone.neutral
                    : StatBadgeTone.warning,
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey<String>('deck_detail_new_card_button'),
                onPressed: () => unawaited(
                  _handleCreateNewCard(context, isWideSplit: isWideSplit),
                ),
                icon: const GlyphIcon(AppGlyphs.add, size: 18),
                label: const Text('新建卡片'),
              ),
              OutlinedButton.icon(
                key: const ValueKey<String>('deck_detail_start_review_button'),
                onPressed: () => unawaited(_handleStartDeckReview(context)),
                icon: const GlyphIcon(AppGlyphs.play, size: 18),
                label: const Text('开始复习'),
              ),
              OutlinedButton.icon(
                key: const ValueKey<String>('deck_detail_ai_quiz_button'),
                onPressed: () => unawaited(_handleOpenAiQuiz(context)),
                icon: const GlyphIcon(AppGlyphs.quiz, size: 18),
                label: const Text('AI 测验'),
              ),
              OutlinedButton.icon(
                key: const ValueKey<String>('deck_detail_import_csv_button'),
                onPressed: () => unawaited(_handleOpenCsvImport(context)),
                icon: const GlyphIcon(AppGlyphs.importCsv, size: 18),
                label: const Text('导入 CSV'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndTagFilters(
    BuildContext context, {
    required DeckDetailUiState uiState,
    required List<String> deckTags,
  }) {
    final scheme = context.colorScheme;
    final uiController = ref.read(deckDetailUiProvider(widget.deckId).notifier);
    final displayTags = <String>{
      ...deckTags,
      ?uiState.selectedTag,
    }.toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        SearchField(
          key: const ValueKey<String>('deck_detail_search_field'),
          controller: _searchController,
          focusNode: _searchFocusNode,
          hintText: '搜索正面、背面或标签...',
          fill: context.raisedSurfaceLevel.colorOf(scheme),
          onChanged: uiController.setSearchQuery,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              key: const ValueKey<String>('deck_detail_tag_filter_all'),
              label: '全部',
              selected: uiState.selectedTag == null,
              onPressed: () => uiController.setSelectedTag(null),
            ),
            for (final tag in displayTags)
              Chip(
                key: ValueKey<String>('deck_detail_tag_filter_$tag'),
                label: tag,
                selected: uiState.selectedTag == tag,
                onPressed: () => uiController.setSelectedTag(
                  uiState.selectedTag == tag ? null : tag,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCardStatusBadge(Flashcard card, int nowMs) {
    final state = card.reviewState;
    if (state == null) {
      return const StatBadge(label: '新卡', tone: StatBadgeTone.success);
    }
    if (state.learningRemaining > 0) {
      return StatBadge(
        label: '学习中 · 剩 ${state.learningRemaining} 次',
        tone: StatBadgeTone.primary,
      );
    }
    if (state.dueAtMs <= nowMs) {
      return const StatBadge(label: '待复习', tone: StatBadgeTone.warning);
    }
    return const StatBadge(label: '已掌握', tone: StatBadgeTone.neutral);
  }

  Widget _buildCardRow(
    BuildContext context,
    Flashcard card, {
    required DeckDetailUiState uiState,
    required bool isWideSplit,
    required String deckName,
    required int nowMs,
  }) {
    final scheme = context.colorScheme;
    final uiController = ref.read(deckDetailUiProvider(widget.deckId).notifier);
    final isChecked = uiState.selectedCardIds.contains(card.id);
    final isWideEditingThis =
        isWideSplit && !uiState.isSelectionMode && _wideEditingCard?.id == card.id;

    final menuItems = uiState.isSelectionMode
        ? null
        : <PopupMenuItem>[
            PopupMenuItem(
              label: '编辑卡片',
              glyph: AppGlyphs.edit,
              onPressed: () => unawaited(
                _handleTapCard(context, card, isWideSplit: isWideSplit),
              ),
            ),
            PopupMenuItem(
              label: '多选卡片',
              glyph: Glyphs.check,
              onPressed: () =>
                  uiController.enterSelectionMode(initialCardId: card.id),
            ),
            PopupMenuItem(
              label: '移动到其他卡组',
              glyph: AppGlyphs.folder,
              onPressed: () =>
                  unawaited(_handleMoveCards(context, <String>{card.id})),
            ),
            PopupMenuItem(
              label: '导出此卡 CSV',
              glyph: AppGlyphs.exportCsv,
              onPressed: () => unawaited(
                _handleExportCardsCsv(context, <String>{card.id}, deckName),
              ),
            ),
            PopupMenuItem(
              label: '删除卡片',
              glyph: DecksFeatureGlyphs.trash,
              danger: true,
              section: const PopupMenuSection(),
              onPressed: () =>
                  unawaited(_handleDeleteCards(context, <String>{card.id})),
            ),
          ];

    return ContextMenuRegion(
      menuItems: menuItems,
      child: GestureDetector(
        onLongPress: uiState.isSelectionMode
            ? null
            : () => uiController.enterSelectionMode(initialCardId: card.id),
        child: Card(
          key: ValueKey<String>('deck_card_item_${card.id}'),
          radius: AppCorner.lg,
          isSelected: uiState.isSelectionMode ? isChecked : isWideEditingThis,
          onPressed: () => unawaited(
            _handleTapCard(context, card, isWideSplit: isWideSplit),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (uiState.isSelectionMode)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: isChecked
                      ? SelectionBadge(
                          key: ValueKey<String>('card_selected_badge_${card.id}'),
                        )
                      : SizedBox.square(
                          key: ValueKey<String>(
                            'card_unselected_badge_${card.id}',
                          ),
                          dimension: 22,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              shape: CircleBorder(
                                side: BorderSide(
                                  color: scheme.outlineVariant,
                                  width: 1.6,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            card.front,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.listTitleStyle,
                          ),
                        ),
                        _buildCardStatusBadge(card, nowMs),
                      ],
                    ),
                    Text(
                      card.back,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.listSubtitleStyle,
                    ),
                    if (card.tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in card.tags)
                              StatBadge(
                                label: tag,
                                tone: StatBadgeTone.neutral,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (uiState.isSelectionMode && isChecked)
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: SelectionCheck(),
                )
              else if (!uiState.isSelectionMode)
                PopupAnchor(
                  targetBuilder: (open) => IconButton(
                    key: ValueKey<String>('deck_card_more_${card.id}'),
                    tooltip: UiLocalizations.of(context).more,
                    onPressed: open,
                    icon: const GlyphIcon(Glyphs.more, size: 18),
                  ),
                  popupBuilder: (_) => PopupMenu(items: menuItems!),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionFootBar(
    BuildContext context, {
    required DeckDetailUiState uiState,
    required List<Flashcard> visibleCards,
    required String deckName,
  }) {
    final uiController = ref.read(deckDetailUiProvider(widget.deckId).notifier);
    final selectedIds = uiState.selectedCardIds;
    final visibleIds = visibleCards.map((c) => c.id).toList(growable: false);
    final allVisibleSelected =
        visibleIds.isNotEmpty && visibleIds.every(selectedIds.contains);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '已选 ${selectedIds.length} 项',
              style: AppTextStyle.subheadline.of(context, emphasized: true),
            ),
          ),
          TextButton(
            key: const ValueKey<String>('footbar_select_all_button'),
            onPressed: visibleIds.isEmpty
                ? null
                : () => uiController.selectAllVisible(visibleIds),
            child: Text(allVisibleSelected ? '取消全选' : '全选'),
          ),
          TextButton(
            key: const ValueKey<String>('footbar_move_cards_button'),
            onPressed: selectedIds.isEmpty
                ? null
                : () => unawaited(
                    _handleMoveCards(
                      context,
                      selectedIds,
                      exitSelectionAfter: true,
                    ),
                  ),
            child: const Text('移动卡组'),
          ),
          TextButton(
            key: const ValueKey<String>('footbar_ai_quiz_button'),
            onPressed: selectedIds.isEmpty
                ? null
                : () => unawaited(
                    _handleOpenAiQuiz(
                      context,
                      selectedCardIds: selectedIds.toList(growable: false),
                    ),
                  ),
            child: const Text('AI 测验'),
          ),
          TextButton(
            key: const ValueKey<String>('footbar_export_csv_button'),
            onPressed: selectedIds.isEmpty
                ? null
                : () => unawaited(
                    _handleExportCardsCsv(context, selectedIds, deckName),
                  ),
            child: const Text('导出 CSV'),
          ),
          TextButton(
            key: const ValueKey<String>('footbar_share_csv_button'),
            onPressed: selectedIds.isEmpty
                ? null
                : () => unawaited(
                    _handleShareCardsCsv(context, selectedIds, deckName),
                  ),
            child: const Text('分享 CSV'),
          ),
          TextButton(
            key: const ValueKey<String>('footbar_delete_cards_button'),
            onPressed: selectedIds.isEmpty
                ? null
                : () => unawaited(
                    _handleDeleteCards(
                      context,
                      selectedIds,
                      exitSelectionAfter: true,
                    ),
                  ),
            child: Text(
              '删除',
              style: TextStyle(
                color: selectedIds.isEmpty
                    ? null
                    : context.colorScheme.destructive,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardsListSection(
    BuildContext context, {
    required AsyncValue<List<Flashcard>> cardsAsync,
    required DeckDetailUiState uiState,
    required bool isWideSplit,
    required String deckName,
  }) {
    final nowMs = ref.read(clockProvider).now().toUtc().millisecondsSinceEpoch;
    final hasFilter =
        uiState.searchQuery.trim().isNotEmpty || uiState.selectedTag != null;

    return cardsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: ActivityIndicator()),
      ),
      error: (error, _) => EmptyStateCard(
        title: '加载卡片失败',
        description: '$error',
        glyph: AppGlyphs.info,
      ),
      data: (cards) {
        if (cards.isEmpty) {
          if (hasFilter) {
            return EmptyStateCard(
              glyph: Glyphs.search,
              title: UiLocalizations.of(context).noSearchResults,
              description: '没有匹配当前关键词或标签筛选条件的闪卡。',
              primaryAction: OutlinedButton(
                key: const ValueKey<String>('deck_detail_clear_filters_button'),
                onPressed: () {
                  _searchController.clear();
                  ref
                      .read(deckDetailUiProvider(widget.deckId).notifier)
                      .setSearchQuery('');
                  ref
                      .read(deckDetailUiProvider(widget.deckId).notifier)
                      .setSelectedTag(null);
                },
                child: const Text('清除筛选'),
              ),
            );
          }

          return EmptyStateCard(
            glyph: AppGlyphs.decks,
            title: '当前卡组还没有闪卡',
            description: isWideSplit
                ? '可直接在右侧编辑器录入第一张闪卡，或从外部导入标准 CSV。'
                : '点击「新建卡片」开始连续制卡，或导入已有 CSV 文件。',
            primaryAction: FilledButton.icon(
              key: const ValueKey<String>('deck_detail_empty_create_button'),
              onPressed: () => unawaited(
                _handleCreateNewCard(context, isWideSplit: isWideSplit),
              ),
              icon: const GlyphIcon(AppGlyphs.add, size: 18),
              label: const Text('新建第一张卡片'),
            ),
            secondaryAction: OutlinedButton.icon(
              onPressed: () => unawaited(_handleOpenCsvImport(context)),
              icon: const GlyphIcon(AppGlyphs.importCsv, size: 18),
              label: const Text('导入 CSV'),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final card in cards)
              _buildCardRow(
                context,
                card,
                uiState: uiState,
                isWideSplit: isWideSplit,
                deckName: deckName,
                nowMs: nowMs,
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final isWideSplit = viewportWidth >= kDeckDetailSplitBreakpoint;
    final isCompact = isCompactBar(context, viewportWidth < 640);

    final summaryAsync = ref.watch(deckSummaryByIdProvider(widget.deckId));
    final summary = summaryAsync.asData?.value;
    final deckName = _resolvedDeckName(summary);

    final uiState = ref.watch(deckDetailUiProvider(widget.deckId));
    final uiController = ref.read(deckDetailUiProvider(widget.deckId).notifier);
    final deckTags =
        ref.watch(deckTagsProvider(widget.deckId)).asData?.value ??
        const <String>[];

    final cardsFilter = DeckCardsFilter(
      deckId: widget.deckId,
      searchQuery: uiState.searchQuery,
      tagFilter: uiState.selectedTag,
    );
    final filteredCardsAsync = ref.watch(filteredDeckCardsProvider(cardsFilter));
    final visibleCards = filteredCardsAsync.asData?.value ?? const <Flashcard>[];

    final shortcuts = <ShortcutBinding>[
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyF,
        platform: platform,
        allowWhenEditingText: true,
        onTrigger: () => _searchFocusNode.requestFocus(),
      ),
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyN,
        platform: platform,
        allowWhenEditingText: false,
        onTrigger: () =>
            unawaited(_handleCreateNewCard(context, isWideSplit: isWideSplit)),
      ),
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyI,
        platform: platform,
        allowWhenEditingText: false,
        onTrigger: () => unawaited(_handleOpenCsvImport(context)),
      ),
      if (uiState.isSelectionMode) ...[
        ShortcutBinding.primaryCommand(
          LogicalKeyboardKey.keyA,
          platform: platform,
          allowWhenEditingText: false,
          onTrigger: () =>
              uiController.selectAllVisible(visibleCards.map((c) => c.id)),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.escape),
          allowWhenEditingText: false,
          onTrigger: uiController.exitSelectionMode,
        ),
      ],
    ];

    final canPopDirectly =
        _allowPagePop ||
        (!uiState.isSelectionMode &&
            !(_embeddedEditorKey.currentState?.isDirty ?? false));

    return PopScope(
      canPop: canPopDirectly,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_handleBackRequest(context));
        }
      },
      child: AppShortcutScope(
        bindings: shortcuts,
        child: PrismScaffold(
          bar: ScaffoldBar(
            isCompact: isCompact,
            listenable: _busy,
            loading: _busy,
            builder: (barContext) => AppBar(
              leading: (Navigator.maybeOf(barContext)?.canPop() ?? false)
                  ? Center(
                      child: IconButton(
                        key: const ValueKey<String>('deck_detail_back_button'),
                        tooltip: UiLocalizations.of(barContext).back,
                        onPressed: () => unawaited(_handleBackRequest(barContext)),
                        icon: GlyphIcon(
                          Glyphs.backFor(Theme.of(barContext).platform),
                        ),
                      ),
                    )
                  : null,
              title: Text(
                deckName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: genActions(
                [
                  TextButton(
                    key: const ValueKey<String>(
                      'deck_detail_toggle_select_button',
                    ),
                    onPressed: uiController.toggleSelectionMode,
                    child: Text(uiState.isSelectionMode ? '完成' : '选择'),
                  ),
                ],
                edge: AppBarActionEdge.container,
              ),
            ),
          ),
          body: Builder(
            builder: (bodyContext) {
              final topPadding = bodyContext.contentTopPadding;
              final bottomPadding = bodyContext.bottomInset + 24;

              Widget mainBody;
              if (isWideSplit) {
                mainBody = Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    topPadding,
                    16,
                    bottomPadding,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      Expanded(
                        flex: 6,
                        child: SingleChildScrollView(
                          key: const PageStorageKey<String>(
                            'deck_detail_wide_left_scroll',
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              _buildSummaryAndToolbarCard(
                                bodyContext,
                                summary: summary,
                                isWideSplit: true,
                              ),
                              _buildSearchAndTagFilters(
                                bodyContext,
                                uiState: uiState,
                                deckTags: deckTags,
                              ),
                              _buildCardsListSection(
                                bodyContext,
                                cardsAsync: filteredCardsAsync,
                                uiState: uiState,
                                isWideSplit: true,
                                deckName: deckName,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: CardEditorPane(
                          editorKey: _embeddedEditorKey,
                          initialDeckId: widget.deckId,
                          initialDeckName: deckName,
                          initialCard: _wideEditingCard,
                          onCardSaved: (savedCard) {
                            if (savedCard.deckId == widget.deckId) {
                              setState(() {
                                _wideEditingCard = savedCard;
                              });
                            } else {
                              setState(() {
                                _wideEditingCard = null;
                              });
                              _embeddedEditorKey.currentState?.loadTarget(
                                deckId: widget.deckId,
                                deckNameFallback: deckName,
                              );
                            }
                          },
                          onSavedAndResetForNew: () {
                            setState(() {
                              _wideEditingCard = null;
                            });
                          },
                          onEmbeddedReset: () {
                            setState(() {
                              _wideEditingCard = null;
                            });
                            _embeddedEditorKey.currentState?.loadTarget(
                              deckId: widget.deckId,
                              deckNameFallback: deckName,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              } else {
                mainBody = SingleChildScrollView(
                  key: const PageStorageKey<String>('deck_detail_narrow_scroll'),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    topPadding,
                    16,
                    bottomPadding,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 840),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          _buildSummaryAndToolbarCard(
                            bodyContext,
                            summary: summary,
                            isWideSplit: false,
                          ),
                          _buildSearchAndTagFilters(
                            bodyContext,
                            uiState: uiState,
                            deckTags: deckTags,
                          ),
                          _buildCardsListSection(
                            bodyContext,
                            cardsAsync: filteredCardsAsync,
                            uiState: uiState,
                            isWideSplit: false,
                            deckName: deckName,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              final keyedBody = KeyedSubtree(
                key: _bodySubtreeKey,
                child: mainBody,
              );

              if (!uiState.isSelectionMode) {
                return keyedBody;
              }

              return FloatingFootBar(
                key: const ValueKey<String>('deck_detail_floating_footbar'),
                bar: _buildSelectionFootBar(
                  bodyContext,
                  uiState: uiState,
                  visibleCards: visibleCards,
                  deckName: deckName,
                ),
                body: keyedBody,
              );
            },
          ),
        ),
      ),
    );
  }
}
