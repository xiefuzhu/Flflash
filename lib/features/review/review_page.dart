import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import 'review_controller.dart';

/// Focused flashcard review view supporting formal deck review, global all-due
/// review, active-session resume, and schedule-neutral free practice.
class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({
    super.key,
    this.request = const ReviewLaunchRequest.resume(),
  });

  ReviewPage.deck({
    super.key,
    required String deckId,
    bool forceAbandonOther = false,
  }) : request = ReviewLaunchRequest.deck(
         deckId: deckId,
         forceAbandonOther: forceAbandonOther,
       );

  ReviewPage.allDue({
    super.key,
    bool forceAbandonOther = false,
  }) : request = ReviewLaunchRequest.allDue(
         forceAbandonOther: forceAbandonOther,
       );

  const ReviewPage.resume({super.key})
    : request = const ReviewLaunchRequest.resume();

  ReviewPage.practice({
    super.key,
    String? deckId,
    Iterable<String>? cardIds,
    bool forceAbandonOther = false,
  }) : request = ReviewLaunchRequest.practice(
         deckId: deckId,
         cardIds: cardIds,
         forceAbandonOther: forceAbandonOther,
       );

  final ReviewLaunchRequest request;

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  final ValueNotifier<bool> _barLoading = ValueNotifier<bool>(true);
  final FocusNode _shortcutFocusNode = FocusNode(
    debugLabel: 'review_page_shortcuts',
  );
  ProviderSubscription<ReviewViewState>? _barLoadingSub;
  String? _promptedConflictSessionId;
  bool _conflictDialogOpen = false;

  ReviewController get _controller =>
      ref.read(reviewControllerProvider(widget.request).notifier);

  @override
  void initState() {
    super.initState();
    _bindBarLoadingListener();
  }

  @override
  void didUpdateWidget(covariant ReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request != widget.request) {
      _bindBarLoadingListener();
    }
  }

  void _bindBarLoadingListener() {
    _barLoadingSub?.close();
    _barLoadingSub = ref.listenManual<ReviewViewState>(
      reviewControllerProvider(widget.request),
      (_, next) {
        final busy = next.isLoading || next.isSubmitting;
        if (_barLoading.value != busy) {
          _barLoading.value = busy;
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _barLoadingSub?.close();
    _barLoading.dispose();
    _shortcutFocusNode.dispose();
    super.dispose();
  }

  bool _isTopRoute(BuildContext context) {
    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  void _handleSafeExit(BuildContext context) {
    if (isSheetPage(context)) {
      context.safeNestedPop();
      return;
    }
    unawaited(Navigator.of(context).maybePop());
  }

  Future<void> _handleEditCurrentCard(BuildContext context) async {
    final viewState = ref.read(reviewControllerProvider(widget.request));
    final card = viewState.snapshot?.currentCard;
    if (card == null || viewState.isSubmitting || viewState.isLoading) {
      return;
    }

    final banner = BannerHost.maybeOf(context);
    try {
      final launcher = ref.read(appFeatureLauncherProvider);
      final saved = await launcher.openCardEditor(
        context,
        deckId: card.deckId,
        card: card,
      );
      if (!mounted) {
        return;
      }
      if (saved) {
        await _controller.syncAfterCardEditorSaved(card.id);
      }
      _shortcutFocusNode.requestFocus();
    } on UnimplementedError {
      banner?.show(
        '卡片编辑器将在集成阶段接入当前入口。',
        level: BannerLevel.info,
      );
    } on Object catch (err) {
      banner?.show(
        '打开卡片编辑器失败：$err',
        level: BannerLevel.error,
      );
    }
  }

  Future<void> _handleCreateFirstCard(
    BuildContext context,
    String deckId,
  ) async {
    final banner = BannerHost.maybeOf(context);
    try {
      final launcher = ref.read(appFeatureLauncherProvider);
      final saved = await launcher.openCardEditor(
        context,
        deckId: deckId,
      );
      if (!mounted) {
        return;
      }
      if (saved) {
        await _controller.reload();
      }
    } on UnimplementedError {
      banner?.show(
        '卡片编辑器将在集成阶段接入当前入口。',
        level: BannerLevel.info,
      );
    }
  }

  Future<void> _handleOpenCsvImport(
    BuildContext context,
    String? deckId,
  ) async {
    final banner = BannerHost.maybeOf(context);
    try {
      final launcher = ref.read(appFeatureLauncherProvider);
      await launcher.openCsvImportFlow(context, defaultDeckId: deckId);
      if (mounted) {
        await _controller.reload();
      }
    } on UnimplementedError {
      banner?.show(
        'CSV 导入流程将在集成阶段接入当前入口。',
        level: BannerLevel.info,
      );
    }
  }

  void _handleOpenSettings(BuildContext context) {
    final banner = BannerHost.maybeOf(context);
    try {
      final launcher = ref.read(appFeatureLauncherProvider);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      launcher.switchToTab(context, 2);
    } on UnimplementedError {
      banner?.show(
        '请在设置页调整每组每日新卡上限。',
        level: BannerLevel.info,
      );
    }
  }

  Future<void> _maybeShowConflictDialog(
    BuildContext context,
    ReviewSessionSnapshot conflict,
  ) async {
    if (!mounted ||
        _conflictDialogOpen ||
        _promptedConflictSessionId == conflict.sessionId) {
      return;
    }
    _promptedConflictSessionId = conflict.sessionId;
    _conflictDialogOpen = true;

    final scopeLabel = _scopeTitle(conflict.scopeType);
    final deckSuffix = (conflict.deckName != null &&
            conflict.deckName!.trim().isNotEmpty)
        ? '（${conflict.deckName}）'
        : '';

    final confirmed = await showFloatingDialog<bool>(
      context: context,
      child: AlertDialog(
        key: const ValueKey<String>('review_conflict_dialog'),
        title: '结束当前复习并开始新的复习？',
        actions: <Widget>[
          TextButton(
            key: const ValueKey<String>('review_conflict_cancel_button'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const ValueKey<String>('review_conflict_confirm_button'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('结束并开始新复习'),
          ),
        ],
        child: Text(
          '当前仍有未完成的$scopeLabel$deckSuffix，本次还需 ${conflict.remainingOperations} 次操作。结束旧会话不会丢失已记录的学习进度。',
        ),
      ),
    );
    _conflictDialogOpen = false;
    if (!mounted) {
      return;
    }
    if (confirmed == true) {
      await _controller.confirmAbandonConflictAndStart();
      _shortcutFocusNode.requestFocus();
    }
  }

  List<ShortcutBinding> _buildShortcuts(
    BuildContext context,
    ReviewViewState viewState,
  ) {
    void whenTopRoute(VoidCallback action) {
      if (!_isTopRoute(context)) {
        return;
      }
      action();
    }

    return <ShortcutBinding>[
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.escape),
        onTrigger: () => whenTopRoute(() => _handleSafeExit(context)),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.space),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && !viewState.isRevealed) {
            unawaited(_controller.reveal());
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.enter),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && !viewState.isRevealed) {
            unawaited(_controller.reveal());
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.numpadEnter),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && !viewState.isRevealed) {
            unawaited(_controller.reveal());
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.digit1),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && viewState.isRevealed) {
            unawaited(_controller.submitRating(Rating.forgot));
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.numpad1),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && viewState.isRevealed) {
            unawaited(_controller.submitRating(Rating.forgot));
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.arrowLeft),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && viewState.isRevealed) {
            unawaited(_controller.submitRating(Rating.forgot));
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.digit2),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && viewState.isRevealed) {
            unawaited(_controller.submitRating(Rating.remembered));
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.numpad2),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && viewState.isRevealed) {
            unawaited(_controller.submitRating(Rating.remembered));
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.arrowRight),
        onTrigger: () => whenTopRoute(() {
          if (viewState.hasActiveCard && viewState.isRevealed) {
            unawaited(_controller.submitRating(Rating.remembered));
          }
        }),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.keyE),
        onTrigger: () => whenTopRoute(
          () => unawaited(_handleEditCurrentCard(context)),
        ),
      ),
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyE,
        allowWhenEditingText: false,
        onTrigger: () => whenTopRoute(
          () => unawaited(_handleEditCurrentCard(context)),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final viewState = ref.watch(reviewControllerProvider(widget.request));

    final conflict = viewState.conflictSession;
    if (conflict != null && _promptedConflictSessionId != conflict.sessionId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_maybeShowConflictDialog(context, conflict));
        }
      });
    } else if (conflict == null) {
      _promptedConflictSessionId = null;
    }

    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final snapshot = viewState.snapshot;
    final activeScope = snapshot?.scopeType ?? _fallbackScope(widget.request);
    final titleText = _scopeTitle(activeScope);
    final deckBadgeLabel =
        snapshot?.currentCardDeckName ??
        snapshot?.deckName ??
        viewState.deckSummary?.name;

    return AppShortcutScope(
      autofocus: true,
      focusNode: _shortcutFocusNode,
      bindings: _buildShortcuts(context, viewState),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _barLoading,
          loading: _barLoading,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('review_exit_button'),
                tooltip: UiLocalizations.of(barContext).back,
                onPressed: () => _handleSafeExit(barContext),
                icon: GlyphIcon(
                  Glyphs.backFor(Theme.of(barContext).platform),
                ),
              ),
            ),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Flexible(
                  child: Text(
                    titleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (deckBadgeLabel != null &&
                    deckBadgeLabel.trim().isNotEmpty)
                  Flexible(
                    child: MetaChip(
                      key: const ValueKey<String>('review_deck_tag_chip'),
                      label: deckBadgeLabel,
                    ),
                  ),
                if (snapshot != null && !snapshot.isCompleted)
                  StatBadge(
                    key: const ValueKey<String>('review_remaining_ops_badge'),
                    label: '本次还需 ${snapshot.remainingOperations} 次',
                    tone: StatBadgeTone.primary,
                  ),
              ],
            ),
            actions: genActions(
              <Widget>[
                if (viewState.hasSingleLearningCardRemaining)
                  OutlinedButton(
                    key: const ValueKey<String>('review_finish_early_button'),
                    onPressed: viewState.isSubmitting
                        ? null
                        : () => _handleSafeExit(barContext),
                    child: const Text('结束本次复习（剩余次数保留，可随时继续）'),
                  ),
                if (viewState.hasActiveCard)
                  OutlinedButton.icon(
                    key: const ValueKey<String>('review_edit_card_button'),
                    onPressed: viewState.isSubmitting
                        ? null
                        : () => unawaited(_handleEditCurrentCard(barContext)),
                    icon: const GlyphIcon(AppGlyphs.edit, size: 16),
                    label: const Text('编辑'),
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

            return Padding(
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: _buildBodyContent(bodyContext, viewState),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBodyContent(BuildContext context, ReviewViewState viewState) {
    if (viewState.isLoading) {
      return Center(
        child: Text(
          '正在准备复习队列...',
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
      );
    }

    if (viewState.conflictSession case final conflict?) {
      return _ConflictFallbackView(
        conflict: conflict,
        onResumeExisting: () => unawaited(_controller.resumeConflictingSession()),
        onAbandonAndStartNew: () =>
            unawaited(_controller.confirmAbandonConflictAndStart()),
      );
    }

    if (viewState.errorMessage case final errMsg?
        when viewState.snapshot == null) {
      return EmptyStateCard(
        key: const ValueKey<String>('review_error_state'),
        glyph: AppGlyphs.info,
        title: '无法加载复习会话',
        description: errMsg,
        primaryAction: FilledButton(
          onPressed: () => unawaited(_controller.reload()),
          child: const Text('重试'),
        ),
        secondaryAction: OutlinedButton(
          onPressed: () => _handleSafeExit(context),
          child: const Text('返回'),
        ),
      );
    }

    final deckSummary = viewState.deckSummary;
    final snapshot = viewState.snapshot;

    // 1. Empty deck onboarding (`totalCards == 0`).
    if (deckSummary != null &&
        deckSummary.totalCards == 0 &&
        (snapshot == null || snapshot.queue.isEmpty)) {
      return EmptyStateCard(
        key: const ValueKey<String>('review_empty_deck_state'),
        glyph: AppGlyphs.decks,
        title: '该卡组还没有闪卡',
        description: '新建第一张闪卡或导入标准 CSV 后即可开始每日四次记忆学习。',
        primaryAction: FilledButton.icon(
          key: const ValueKey<String>('review_empty_create_card_button'),
          onPressed: () =>
              unawaited(_handleCreateFirstCard(context, deckSummary.id)),
          icon: const GlyphIcon(AppGlyphs.add, size: 18),
          label: const Text('新建第一张卡'),
        ),
        secondaryAction: OutlinedButton.icon(
          key: const ValueKey<String>('review_empty_import_csv_button'),
          onPressed: () =>
              unawaited(_handleOpenCsvImport(context, deckSummary.id)),
          icon: const GlyphIcon(AppGlyphs.importCsv, size: 18),
          label: const Text('导入 CSV'),
        ),
      );
    }

    // 2. Active card in queue.
    if (snapshot != null && !snapshot.isCompleted && snapshot.currentCard != null) {
      return _ActiveCardStudyView(
        snapshot: snapshot,
        viewState: viewState,
        onReveal: () => unawaited(_controller.reveal()),
        onRate: (rating) => unawaited(_controller.submitRating(rating)),
        onFinishEarly: () => _handleSafeExit(context),
      );
    }

    // 3. Session completed after evaluating at least one step.
    final evaluations = snapshot?.completedSummary?.totalEvaluations ?? 0;
    if (snapshot != null &&
        snapshot.isCompleted &&
        (viewState.hadStudyCardsOnStart || evaluations > 0)) {
      return _CompletedSummaryView(
        snapshot: snapshot,
        onDone: () => _handleSafeExit(context),
        onStartPractice: (snapshot.deckId ?? widget.request.deckId) != null
            ? () => unawaited(
                _controller.startPracticeForCurrentDeck(
                  deckId: snapshot.deckId ?? widget.request.deckId,
                ),
              )
            : null,
      );
    }

    // 4. Non-empty deck (or allDue / resume) with 0 drawable study cards today.
    return _NoStudyableCardsView(
      request: viewState.request,
      deckSummary: deckSummary,
      nextGlobalDueAtMs: viewState.nextGlobalDueAtMs,
      onStartPractice: (deckSummary?.id ?? widget.request.deckId) != null
          ? () => unawaited(
              _controller.startPracticeForCurrentDeck(
                deckId: deckSummary?.id ?? widget.request.deckId,
              ),
            )
          : null,
      onOpenSettings: () => _handleOpenSettings(context),
      onExit: () => _handleSafeExit(context),
    );
  }

  static ReviewScopeType _fallbackScope(ReviewLaunchRequest req) {
    return switch (req.mode) {
      ReviewLaunchMode.deck => ReviewScopeType.deck,
      ReviewLaunchMode.allDue => ReviewScopeType.allDue,
      ReviewLaunchMode.practice => ReviewScopeType.practice,
      ReviewLaunchMode.resume => ReviewScopeType.deck,
    };
  }

  static String _scopeTitle(ReviewScopeType scope) {
    return switch (scope) {
      ReviewScopeType.deck => '正式复习',
      ReviewScopeType.allDue => '全局待复习',
      ReviewScopeType.practice => '自由加练',
    };
  }
}

class _ActiveCardStudyView extends StatelessWidget {
  const _ActiveCardStudyView({
    required this.snapshot,
    required this.viewState,
    required this.onReveal,
    required this.onRate,
    required this.onFinishEarly,
  });

  final ReviewSessionSnapshot snapshot;
  final ReviewViewState viewState;
  final VoidCallback onReveal;
  final ValueChanged<Rating> onRate;
  final VoidCallback onFinishEarly;

  String _phaseBadgeLabel() {
    if (snapshot.scopeType == ReviewScopeType.practice) {
      return '自由加练';
    }
    final learningStep = snapshot.currentCardLearningStep;
    if (learningStep != null) {
      return '今日第 $learningStep / $kDailyLearningReps 次';
    }
    return '复习';
  }

  StatBadgeTone _phaseBadgeTone() {
    if (snapshot.scopeType == ReviewScopeType.practice) {
      return StatBadgeTone.neutral;
    }
    if (snapshot.currentCardLearningStep != null) {
      return StatBadgeTone.primary;
    }
    return StatBadgeTone.success;
  }

  @override
  Widget build(BuildContext context) {
    final card = snapshot.currentCard!;
    final scheme = context.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final deckLabel = snapshot.currentCardDeckName ?? snapshot.deckName;

    final revealedSection = snapshot.isRevealed
        ? Column(
            key: const ValueKey<String>('review_revealed_back_section'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 18),
              Text(
                '答案',
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Text(
                card.back,
                key: const ValueKey<String>('review_card_back_text'),
                style: AppTextStyle.title3.of(context).copyWith(
                  color: scheme.onSurface,
                  height: 1.5,
                ),
              ),
              if (card.tags.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  key: const ValueKey<String>('review_card_tags_wrap'),
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in card.tags) MetaChip(label: tag),
                  ],
                ),
              ],
            ],
          )
        : const SizedBox.shrink(
            key: ValueKey<String>('review_unrevealed_placeholder'),
          );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (viewState.errorMessage case final errMsg?) ...[
              Card(
                inert: true,
                isError: true,
                radius: AppCorner.md,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Text(errMsg),
              ),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: Card(
                key: const ValueKey<String>('review_flashcard_card'),
                inert: true,
                radius: AppCorner.xl,
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Flexible(
                          child: (deckLabel != null && deckLabel.isNotEmpty)
                              ? Text(
                                  deckLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.caption1
                                      .of(context, emphasized: true)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                )
                              : const SizedBox.shrink(),
                        ),
                        StatBadge(
                          key: const ValueKey<String>('review_card_phase_badge'),
                          label: _phaseBadgeLabel(),
                          tone: _phaseBadgeTone(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: SingleChildScrollView(
                        key: ValueKey<String>(
                          'review_card_scroll_${card.id}_${snapshot.stepSequence}',
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '问题',
                              style: AppTextStyle.caption1
                                  .of(context, emphasized: true)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              card.front,
                              key: const ValueKey<String>(
                                'review_card_front_text',
                              ),
                              style: AppTextStyle.title2.of(context).copyWith(
                                color: scheme.onSurface,
                                height: 1.45,
                              ),
                            ),
                            if (disableAnimations)
                              revealedSection
                            else
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                child: revealedSection,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (!snapshot.isRevealed)
              SizedBox(
                height: 48,
                child: FilledButton(
                  key: const ValueKey<String>('review_reveal_button'),
                  onPressed: viewState.isSubmitting ? null : onReveal,
                  child: const Text('揭晓答案（Space / Enter）'),
                ),
              )
            else
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        key: const ValueKey<String>('review_rate_forgot_button'),
                        onPressed: viewState.isSubmitting
                            ? null
                            : () => onRate(Rating.forgot),
                        child: const Text('忘了（1）'),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        key: const ValueKey<String>(
                          'review_rate_remembered_button',
                        ),
                        onPressed: viewState.isSubmitting
                            ? null
                            : () => onRate(Rating.remembered),
                        child: const Text('记住了（2）'),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ConflictFallbackView extends StatelessWidget {
  const _ConflictFallbackView({
    required this.conflict,
    required this.onResumeExisting,
    required this.onAbandonAndStartNew,
  });

  final ReviewSessionSnapshot conflict;
  final VoidCallback onResumeExisting;
  final VoidCallback onAbandonAndStartNew;

  @override
  Widget build(BuildContext context) {
    final deckInfo =
        (conflict.deckName != null && conflict.deckName!.trim().isNotEmpty)
        ? '「${conflict.deckName}」'
        : '当前进行中会话';

    return EmptyStateCard(
      key: const ValueKey<String>('review_conflict_fallback_card'),
      glyph: AppGlyphs.play,
      title: '结束当前复习并开始新的复习？',
      description:
          '$deckInfo还有未完成的卡片（还需 ${conflict.remainingOperations} 次）。结束旧会话不会丢失已记录的学习次数。',
      primaryAction: FilledButton(
        key: const ValueKey<String>('review_conflict_card_confirm_button'),
        onPressed: onAbandonAndStartNew,
        child: const Text('结束并开始新复习'),
      ),
      secondaryAction: OutlinedButton(
        key: const ValueKey<String>('review_conflict_card_resume_button'),
        onPressed: onResumeExisting,
        child: const Text('继续上次复习'),
      ),
    );
  }
}

class _NoStudyableCardsView extends StatelessWidget {
  const _NoStudyableCardsView({
    required this.request,
    required this.deckSummary,
    required this.nextGlobalDueAtMs,
    required this.onStartPractice,
    required this.onOpenSettings,
    required this.onExit,
  });

  final ReviewLaunchRequest request;
  final DeckSummary? deckSummary;
  final int? nextGlobalDueAtMs;
  final VoidCallback? onStartPractice;
  final VoidCallback onOpenSettings;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final nextDueMs = deckSummary?.nextDueAtMs ?? nextGlobalDueAtMs;
    final quotaExhausted =
        deckSummary != null &&
        deckSummary!.newCardCount > 0 &&
        deckSummary!.remainingDailyNewQuota <= 0;

    final nextDueLine = nextDueMs != null
        ? '下次最近到期时间：${_formatLocalDateTime(nextDueMs)}'
        : (request.mode == ReviewLaunchMode.resume
              ? '当前没有进行中的未完成复习会话。'
              : '当前暂无已到期复习卡片。');

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Card(
          key: const ValueKey<String>('review_no_due_cards_state'),
          inert: true,
          radius: AppCorner.xl,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Column(
                spacing: 8,
                children: [
                  Text(
                    '当前暂无可学习卡片',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.title3
                        .of(context)
                        .copyWith(color: scheme.onSurface),
                  ),
                  Text(
                    nextDueLine,
                    key: const ValueKey<String>('review_next_due_text'),
                    textAlign: TextAlign.center,
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              if (quotaExhausted)
                Card(
                  key: const ValueKey<String>(
                    'review_daily_quota_exhausted_banner',
                  ),
                  inert: true,
                  radius: AppCorner.lg,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const StatBadge(
                            label: '今日新卡已达上限',
                            tone: StatBadgeTone.warning,
                          ),
                          Text(
                            '未引入新卡 ${deckSummary!.newCardCount} 张',
                            style: context.listCaptionStyle,
                          ),
                        ],
                      ),
                      Text(
                        '本卡组今日引入新卡数量已达上限，可在设置页调整每组每日新卡上限，或使用自由加练提前熟悉卡片。',
                        style: context.listSubtitleStyle,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey<String>(
                            'review_quota_open_settings_button',
                          ),
                          onPressed: onOpenSettings,
                          child: const Text('前往设置调整上限'),
                        ),
                      ),
                    ],
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (onStartPractice != null)
                    FilledButton.icon(
                      key: const ValueKey<String>(
                        'review_start_practice_button',
                      ),
                      onPressed: onStartPractice,
                      icon: const GlyphIcon(AppGlyphs.play, size: 18),
                      label: const Text('自由加练（不改动排期）'),
                    ),
                  OutlinedButton(
                    onPressed: onExit,
                    child: const Text('返回'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompletedSummaryView extends StatelessWidget {
  const _CompletedSummaryView({
    required this.snapshot,
    required this.onDone,
    this.onStartPractice,
  });

  final ReviewSessionSnapshot snapshot;
  final VoidCallback onDone;
  final VoidCallback? onStartPractice;

  @override
  Widget build(BuildContext context) {
    final summary = snapshot.completedSummary ?? const ReviewSessionSummary();
    final isPractice = snapshot.scopeType == ReviewScopeType.practice;
    final scheme = context.colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          key: const ValueKey<String>('review_completed_summary_card'),
          inert: true,
          radius: AppCorner.xl,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Column(
                spacing: 6,
                children: [
                  Text(
                    isPractice ? '自由加练已完成' : '本次复习已完成',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.title2
                        .of(context)
                        .copyWith(color: scheme.onSurface),
                  ),
                  Text(
                    isPractice
                        ? '共完成 ${summary.totalEvaluations} 次练习操作，正式复习排期保持不变。'
                        : '共完成 ${summary.totalEvaluations} 次评价，所有到期与学习任务已记录。',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              if (!isPractice) ...[
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: StatMetricTile(
                        label: '本次毕业学会',
                        value: '${summary.graduatedCount} 张',
                        tone: StatBadgeTone.primary,
                      ),
                    ),
                    Expanded(
                      child: StatMetricTile(
                        label: '复习通过',
                        value: '${summary.reviewPassedCount} 张',
                        tone: StatBadgeTone.success,
                      ),
                    ),
                  ],
                ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: StatMetricTile(
                        label: '遗忘重学',
                        value: '${summary.forgotCount} 次',
                        tone: summary.forgotCount > 0
                            ? StatBadgeTone.warning
                            : StatBadgeTone.neutral,
                      ),
                    ),
                    Expanded(
                      child: StatMetricTile(
                        label: '明日 04:00 到期',
                        value: '${summary.tomorrowDueCount} 张',
                        tone: StatBadgeTone.neutral,
                      ),
                    ),
                  ],
                ),
              ] else
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: StatMetricTile(
                        label: '练习总次数',
                        value: '${summary.totalEvaluations} 次',
                        tone: StatBadgeTone.primary,
                      ),
                    ),
                    Expanded(
                      child: StatMetricTile(
                        label: '重练错卡',
                        value: '${summary.forgotCount} 次',
                        tone: StatBadgeTone.neutral,
                      ),
                    ),
                  ],
                ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton(
                    key: const ValueKey<String>('review_completed_done_button'),
                    onPressed: onDone,
                    child: const Text('完成返回'),
                  ),
                  if (onStartPractice != null)
                    OutlinedButton(
                      key: const ValueKey<String>(
                        'review_completed_practice_again_button',
                      ),
                      onPressed: onStartPractice,
                      child: const Text('自由加练本组'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatLocalDateTime(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs).toLocal();
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}
