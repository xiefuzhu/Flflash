import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import '../../ui/nested_sheet.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import 'ai_settings_controller.dart';

/// Supported question count options for AI multiple-choice quizzes.
const List<int> kAiQuizQuestionCountOptions = <int>[5, 10, 20];

/// Opens [AiQuizPage] inside the active sheet stack or extended navigation flow.
Future<void> showAiQuizPage(
  BuildContext context, {
  String? deckId,
  List<String>? selectedCardIds,
}) {
  return pushNestedPage<void>(
    context,
    builder: (_) => AiQuizPage(
      deckId: deckId,
      selectedCardIds: selectedCardIds,
    ),
  );
}

enum _QuizViewPhase {
  initialLoading,
  setup,
  generating,
  answering,
  completed,
}

/// AI multiple-choice self-test page.
///
/// Supports generating 5 / 10 / 20 four-option questions from either a full
/// deck ([deckId]) or an explicit card subset ([selectedCardIds]), grading
/// locally in real time, viewing exact multiline / leading-zero source cards,
/// and launching practice review on wrong cards without ever mutating formal
/// review scheduling tables (`card_review_states` / `review_logs`).
class AiQuizPage extends ConsumerStatefulWidget {
  const AiQuizPage({
    super.key,
    this.deckId,
    this.selectedCardIds,
  });

  final String? deckId;
  final List<String>? selectedCardIds;

  @override
  ConsumerState<AiQuizPage> createState() => _AiQuizPageState();
}

class _AiQuizPageState extends ConsumerState<AiQuizPage> {
  final ValueNotifier<bool> _barLoading = ValueNotifier<bool>(true);

  _QuizViewPhase _phase = _QuizViewPhase.initialLoading;
  AiSettings _settings = const AiSettings();
  DeckSummary? _deckSummary;
  List<Flashcard> _candidateCards = const <Flashcard>[];
  Map<String, Flashcard> _cardsById = const <String, Flashcard>{};

  int _selectedQuestionCount = 5;
  AiCancellationToken? _quizCancelToken;
  String? _loadOrGenerateError;

  QuizGenerationResult? _quizResult;
  int _currentIndex = 0;
  final Map<int, int> _selectedAnswers = <int, int>{};

  bool get _isSelectedSubset =>
      widget.selectedCardIds != null && widget.selectedCardIds!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitialContext());
  }

  @override
  void dispose() {
    _quizCancelToken?.cancel();
    _barLoading.dispose();
    super.dispose();
  }

  Future<void> _loadInitialContext() async {
    _barLoading.value = true;
    try {
      final settingsStore = ref.read(aiSettingsStoreProvider);
      final deckRepo = ref.read(deckRepositoryProvider);

      final loadedSettings = await settingsStore.loadSettings();
      DeckSummary? summary;
      if (widget.deckId != null) {
        summary = await deckRepo.getDeckSummary(widget.deckId!);
      }

      List<Flashcard> cards;
      if (_isSelectedSubset) {
        cards = await deckRepo.getCardsByIds(widget.selectedCardIds!);
      } else if (widget.deckId != null) {
        cards = await deckRepo.listCardsInDeck(widget.deckId!);
      } else {
        cards = const <Flashcard>[];
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _settings = loadedSettings;
        _deckSummary = summary;
        _candidateCards = cards;
        _cardsById = <String, Flashcard>{
          for (final card in cards) card.id: card,
        };
        _phase = _QuizViewPhase.setup;
        _loadOrGenerateError = null;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = _QuizViewPhase.setup;
        _loadOrGenerateError = '加载闪卡数据失败，请返回后重试';
      });
    } finally {
      _barLoading.value = false;
    }
  }

  void _handleCloseOrBack(BuildContext context) {
    if (isSheetPage(context)) {
      context.safeNestedPop();
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  void _handleGoToSettings(BuildContext context) {
    final launcher = ref.read(appFeatureLauncherProvider);
    launcher.switchToTab(context, 2);
    _handleCloseOrBack(context);
  }

  Future<bool> _ensurePrivacyConfirmed(
    BuildContext context,
    AiSettings latestSettings,
  ) async {
    if (latestSettings.privacyConfirmed) {
      return true;
    }
    final targetBaseUrl = latestSettings.baseUrl.trim();
    final confirmed = await showFloatingDialog<bool>(
      context: context,
      dismissible: true,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey<String>('ai_quiz_privacy_dialog'),
          title: '发送闪卡内容确认',
          actions: [
            TextButton(
              key: const ValueKey<String>('ai_quiz_privacy_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const ValueKey<String>('ai_quiz_privacy_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('同意并继续'),
            ),
          ],
          child: Text(
            '所选卡片的正面与背面内容将发送至 $targetBaseUrl 用于生成测验题目（单次最多随机抽样 $kMaxAiQuizSampleCards 张，单字段超过 $kMaxAiCardFieldChars 字自动截断）。\n\n确认后将记住此选择，后续不再重复弹窗；可在设置页重置。',
          ),
        ),
      ),
    );

    if (confirmed != true) {
      return false;
    }

    await ref.read(aiSettingsStoreProvider).setPrivacyConfirmed(true);
    final refreshed = await ref.read(aiSettingsStoreProvider).loadSettings();
    if (mounted) {
      setState(() {
        _settings = refreshed;
      });
    }
    return true;
  }

  Future<void> _handleStartGeneration(BuildContext context) async {
    if (_phase == _QuizViewPhase.generating) {
      return;
    }

    final latestSettings = await ref.read(aiSettingsStoreProvider).loadSettings();
    if (!mounted) {
      return;
    }
    setState(() {
      _settings = latestSettings;
    });

    if (!latestSettings.isConfigured || _candidateCards.isEmpty) {
      return;
    }

    if (!context.mounted) {
      return;
    }
    final allowed = await _ensurePrivacyConfirmed(context, latestSettings);
    if (!allowed || !mounted) {
      return;
    }

    final token = AiCancellationToken();
    setState(() {
      _quizCancelToken = token;
      _phase = _QuizViewPhase.generating;
      _loadOrGenerateError = null;
    });
    _barLoading.value = true;

    try {
      final result = await ref.read(aiQuizServiceProvider).generateQuiz(
        cards: _candidateCards,
        questionCount: _selectedQuestionCount,
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) {
        return;
      }

      setState(() {
        _quizResult = result;
        _currentIndex = 0;
        _selectedAnswers.clear();
        _phase = _QuizViewPhase.answering;
        _loadOrGenerateError = null;
      });

      if (result.isPartial && context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '仅生成 ${result.questions.length} 题',
          level: BannerLevel.info,
        );
      }
    } on AiQuizException catch (error) {
      if (!mounted) {
        return;
      }
      if (error.kind == AiQuizErrorKind.cancelled || token.isCancelled) {
        setState(() {
          _phase = _QuizViewPhase.setup;
          _loadOrGenerateError = null;
        });
        if (context.mounted) {
          BannerHost.maybeOf(context)?.show(
            '已取消出题请求',
            level: BannerLevel.info,
          );
        }
        return;
      }
      setState(() {
        _phase = _QuizViewPhase.setup;
        _loadOrGenerateError = error.userMessage;
      });
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          error.userMessage,
          level: BannerLevel.error,
        );
      }
    } on Object {
      if (!mounted) {
        return;
      }
      const fallbackMessage = '生成测验题目失败，请检查配置或稍后重试';
      setState(() {
        _phase = _QuizViewPhase.setup;
        _loadOrGenerateError = fallbackMessage;
      });
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          fallbackMessage,
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted && identical(_quizCancelToken, token)) {
        _quizCancelToken = null;
        _barLoading.value = false;
      }
    }
  }

  void _handleCancelGeneration(BuildContext context) {
    final token = _quizCancelToken;
    if (token == null) {
      return;
    }
    token.cancel();
    setState(() {
      _quizCancelToken = null;
      _phase = _QuizViewPhase.setup;
      _loadOrGenerateError = null;
    });
    _barLoading.value = false;
    BannerHost.maybeOf(context)?.show(
      '已取消出题请求',
      level: BannerLevel.info,
    );
  }

  void _handleSelectOption(int optionIndex) {
    if (_phase != _QuizViewPhase.answering) {
      return;
    }
    final questions = _quizResult?.questions;
    if (questions == null || _currentIndex >= questions.length) {
      return;
    }
    if (optionIndex < 0 || optionIndex >= 4) {
      return;
    }
    if (_selectedAnswers.containsKey(_currentIndex)) {
      return;
    }
    setState(() {
      _selectedAnswers[_currentIndex] = optionIndex;
    });
  }

  void _handleAdvanceQuestion() {
    if (_phase != _QuizViewPhase.answering) {
      return;
    }
    final questions = _quizResult?.questions;
    if (questions == null || !_selectedAnswers.containsKey(_currentIndex)) {
      return;
    }
    setState(() {
      if (_currentIndex + 1 < questions.length) {
        _currentIndex++;
      } else {
        _phase = _QuizViewPhase.completed;
      }
    });
  }

  Future<void> _handleOpenSourceCard(
    BuildContext context,
    String cardId,
  ) async {
    Flashcard? card = _cardsById[cardId];
    card ??= await ref.read(deckRepositoryProvider).getCardById(cardId);
    if (!context.mounted) {
      return;
    }
    if (card == null) {
      BannerHost.maybeOf(context)?.show(
        '来源原卡不存在或已被删除',
        level: BannerLevel.warning,
      );
      return;
    }
    final resolvedCard = card;
    await showNestedSheet<void>(
      context,
      builder: (_) => _SourceCardViewerSheet(
        card: resolvedCard,
        deckName: _deckSummary?.name,
      ),
    );
  }

  Future<void> _handlePracticeWrongCards(
    BuildContext context,
    List<String> wrongCardIds,
  ) async {
    if (wrongCardIds.isEmpty) {
      return;
    }
    try {
      await ref.read(appFeatureLauncherProvider).openPracticeReview(
        context,
        deckId: widget.deckId,
        cardIds: wrongCardIds,
      );
    } on UnimplementedError {
      if (context.mounted) {
        BannerHost.maybeOf(context)?.show(
          '自由加练入口将在集成阶段连接复习模块',
          level: BannerLevel.info,
        );
      }
    }
  }

  List<ShortcutBinding> _buildAnsweringShortcuts() {
    if (_phase != _QuizViewPhase.answering) {
      return const <ShortcutBinding>[];
    }
    final hasAnsweredCurrent = _selectedAnswers.containsKey(_currentIndex);
    if (!hasAnsweredCurrent) {
      return <ShortcutBinding>[
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.digit1),
          onTrigger: () => _handleSelectOption(0),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.numpad1),
          onTrigger: () => _handleSelectOption(0),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.digit2),
          onTrigger: () => _handleSelectOption(1),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.numpad2),
          onTrigger: () => _handleSelectOption(1),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.digit3),
          onTrigger: () => _handleSelectOption(2),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.numpad3),
          onTrigger: () => _handleSelectOption(2),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.digit4),
          onTrigger: () => _handleSelectOption(3),
        ),
        ShortcutBinding(
          activator: const SingleActivator(LogicalKeyboardKey.numpad4),
          onTrigger: () => _handleSelectOption(3),
        ),
      ];
    }
    return <ShortcutBinding>[
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.enter),
        onTrigger: _handleAdvanceQuestion,
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.space),
        onTrigger: _handleAdvanceQuestion,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final watchedSettings = ref.watch(aiSettingsStreamProvider);
    watchedSettings.whenData((next) {
      _settings = next;
    });

    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final canPopRoute =
        isSheetPage(context) || (Navigator.maybeOf(context)?.canPop() ?? false);
    final pageTitle = switch (_deckSummary?.name) {
      final name? when name.isNotEmpty => 'AI 测验 · $name',
      _ => _isSelectedSubset ? 'AI 测验 · 已选卡片' : 'AI 测验',
    };

    return AppShortcutScope(
      autofocus: true,
      bindings: _buildAnsweringShortcuts(),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _barLoading,
          loading: _barLoading,
          builder: (barContext) => AppBar(
            leading: canPopRoute
                ? Center(
                    child: IconButton(
                      key: const ValueKey<String>('ai_quiz_back_button'),
                      tooltip: UiLocalizations.of(barContext).back,
                      onPressed: () => _handleCloseOrBack(barContext),
                      icon: GlyphIcon(
                        Glyphs.backFor(Theme.of(barContext).platform),
                      ),
                    ),
                  )
                : null,
            title: Text(pageTitle),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final topPadding = bodyContext.contentTopPadding;
            final bottomPadding = bodyContext.bottomInset + 24;

            if (_phase == _QuizViewPhase.initialLoading) {
              return Padding(
                padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
                child: const Center(
                  child: ActivityIndicator.page(
                    semanticLabel: '正在加载闪卡',
                  ),
                ),
              );
            }

            if (!_settings.isConfigured &&
                _phase != _QuizViewPhase.answering &&
                _phase != _QuizViewPhase.completed) {
              return Padding(
                padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
                child: EmptyStateCard(
                  key: const ValueKey<String>('ai_quiz_unconfigured_card'),
                  glyph: AppGlyphs.quiz,
                  title: '尚未配置 AI 测验服务',
                  description:
                      '请先前往设置页填写 OpenAI 兼容接口地址与模型名称后再发起出题。AI 测验仅作即时自测，不会修改正式复习排期。',
                  primaryAction: FilledButton(
                    key: const ValueKey<String>('ai_quiz_go_settings_button'),
                    onPressed: () => _handleGoToSettings(bodyContext),
                    child: const Text('前往设置配置 AI 服务'),
                  ),
                ),
              );
            }

            if (_candidateCards.isEmpty &&
                _phase != _QuizViewPhase.answering &&
                _phase != _QuizViewPhase.completed) {
              return Padding(
                padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
                child: EmptyStateCard(
                  key: const ValueKey<String>('ai_quiz_empty_cards_card'),
                  glyph: AppGlyphs.decks,
                  title: '当前范围内暂无可用闪卡',
                  description: _loadOrGenerateError ?? '请先在卡组中添加闪卡后再发起 AI 测验。',
                ),
              );
            }

            if (_phase == _QuizViewPhase.generating) {
              return Padding(
                padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
                child: _buildGeneratingView(bodyContext),
              );
            }

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: switch (_phase) {
                    _QuizViewPhase.answering => _buildAnsweringView(
                      bodyContext,
                    ),
                    _QuizViewPhase.completed => _buildCompletedSummaryView(
                      bodyContext,
                    ),
                    _ => _buildSetupView(bodyContext),
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSetupView(BuildContext context) {
    final scheme = context.colorScheme;
    final totalCount = _candidateCards.length;
    final sampledCount = totalCount > kMaxAiQuizSampleCards
        ? kMaxAiQuizSampleCards
        : totalCount;
    final scopeDescription = _isSelectedSubset
        ? '已选 $totalCount 张闪卡'
        : '当前卡组共 $totalCount 张闪卡';

    return Column(
      key: const ValueKey<String>('ai_quiz_setup_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Card(
          inert: true,
          radius: AppCorner.lg,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('出题配置', style: context.listTitleStyle),
                  StatBadge(
                    label: totalCount > kMaxAiQuizSampleCards
                        ? '$scopeDescription（随机抽样 $sampledCount 张）'
                        : scopeDescription,
                    tone: StatBadgeTone.primary,
                  ),
                ],
              ),
              Text(
                '题型为四选一单选题，支持鼠标/触控点选或键盘数字键 1-4 作答；测验成绩独立于每日四次正式复习排期。',
                style: context.listSubtitleStyle,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text('选择题目数量', style: context.listTitleStyle),
                  SegmentedControl<int>(
                    key: const ValueKey<String>('ai_quiz_count_selector'),
                    segments: const <(int, String)>[
                      (5, '5 题'),
                      (10, '10 题'),
                      (20, '20 题'),
                    ],
                    value: _selectedQuestionCount,
                    onChanged: (count) {
                      setState(() {
                        _selectedQuestionCount = count;
                      });
                    },
                  ),
                ],
              ),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.raisedSurfaceLevel.colorOf(scheme),
                  shape: AppShape.md,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        '当前模型：${_settings.model.trim()}',
                        style: AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .copyWith(color: scheme.onSurface),
                      ),
                      Text(
                        '目标接口：${_settings.baseUrl.trim()}',
                        style: context.listCaptionStyle,
                      ),
                    ],
                  ),
                ),
              ),
              if (_settings.isInsecureRemoteHttp)
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: scheme.warningContainer,
                    shape: AppShape.md,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Text(
                      '注意：当前配置的接口使用非本机 http:// 明文传输，仅建议在可信局域网环境发起出题。',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: scheme.onWarningContainer),
                    ),
                  ),
                ),
              if (_loadOrGenerateError case final errText?
                  when errText.isNotEmpty)
                DecoratedBox(
                  key: const ValueKey<String>('ai_quiz_error_box'),
                  decoration: ShapeDecoration(
                    color: scheme.errorContainer,
                    shape: AppShape.md,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Text(
                      errText,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: scheme.onErrorContainer),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const ValueKey<String>('ai_quiz_start_button'),
                  onPressed: () => unawaited(_handleStartGeneration(context)),
                  icon: const GlyphIcon(AppGlyphs.quiz, size: 18),
                  label: Text(
                    _loadOrGenerateError == null ? '开始生成测验' : '重试生成测验',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGeneratingView(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Card(
          key: const ValueKey<String>('ai_quiz_generating_card'),
          inert: true,
          radius: AppCorner.xl,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              const ActivityIndicator(
                size: 32,
                semanticLabel: '正在生成题目',
              ),
              Text(
                '正在生成 $_selectedQuestionCount 道测验题...',
                textAlign: TextAlign.center,
                style: AppTextStyle.title3
                    .of(context)
                    .copyWith(color: scheme.onSurface),
              ),
              Text(
                '正在请求 ${_settings.model.trim()} 分析所选闪卡并校验题目结构，可随时取消。',
                textAlign: TextAlign.center,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              OutlinedButton(
                key: const ValueKey<String>('ai_quiz_cancel_button'),
                onPressed: () => _handleCancelGeneration(context),
                child: const Text('取消生成'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnsweringView(BuildContext context) {
    final result = _quizResult;
    if (result == null || result.questions.isEmpty) {
      return _buildSetupView(context);
    }

    final questions = result.questions;
    final question = questions[_currentIndex];
    final chosenOption = _selectedAnswers[_currentIndex];
    final isAnswered = chosenOption != null;
    final isCorrect = isAnswered && chosenOption == question.answerIndex;
    final scheme = context.colorScheme;
    final sourceCard = _cardsById[question.cardId];

    var answeredCorrectSoFar = 0;
    for (final entry in _selectedAnswers.entries) {
      if (entry.key < questions.length &&
          questions[entry.key].answerIndex == entry.value) {
        answeredCorrectSoFar++;
      }
    }

    return Column(
      key: const ValueKey<String>('ai_quiz_answering_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        // Progress & partial notice bar
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                StatBadge(
                  key: const ValueKey<String>('ai_quiz_progress_badge'),
                  label: '第 ${_currentIndex + 1} / ${questions.length} 题',
                  tone: StatBadgeTone.primary,
                ),
                if (result.isPartial)
                  StatBadge(
                    key: const ValueKey<String>('ai_quiz_partial_badge'),
                    label: '仅生成 ${questions.length} 题',
                    tone: StatBadgeTone.warning,
                  ),
              ],
            ),
            StatBadge(
              label: '已答对 $answeredCorrectSoFar 题',
              tone: StatBadgeTone.neutral,
            ),
          ],
        ),

        // Question stem card
        Card(
          inert: true,
          radius: AppCorner.lg,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                '单选题（按数字键 1-4 可快速选答）',
                style: context.listCaptionStyle,
              ),
              SelectableText(
                question.question,
                style: AppTextStyle.title3
                    .of(context)
                    .copyWith(color: scheme.onSurface, height: 1.4),
              ),
            ],
          ),
        ),

        // 4 Options
        for (var i = 0; i < question.options.length; i++)
          _QuizOptionTile(
            key: ValueKey<String>('ai_quiz_option_$i'),
            optionIndex: i,
            optionText: question.options[i],
            chosenIndex: chosenOption,
            correctIndex: question.answerIndex,
            onTap: isAnswered ? null : () => _handleSelectOption(i),
          ),

        // Instant grading, explanation, and source flashcard viewer button
        if (isAnswered)
          Card(
            key: const ValueKey<String>('ai_quiz_feedback_card'),
            inert: true,
            radius: AppCorner.lg,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    StatBadge(
                      key: const ValueKey<String>('ai_quiz_judgment_badge'),
                      label: isCorrect ? '回答正确' : '回答错误',
                      tone: isCorrect
                          ? StatBadgeTone.success
                          : StatBadgeTone.error,
                    ),
                    Text(
                      '正确答案：选项 ${question.answerIndex + 1}',
                      style: context.listCaptionStyle,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text('题目解析', style: context.listTitleStyle),
                    SelectableText(
                      question.explanation.isNotEmpty
                          ? question.explanation
                          : '本题无额外解析说明。',
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
                if (sourceCard != null)
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: context.raisedSurfaceLevel.colorOf(scheme),
                      shape: AppShape.md,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Text(
                                  '来源原卡',
                                  style: context.listCaptionStyle,
                                ),
                                Text(
                                  sourceCard.front,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.listTitleStyle,
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            key: const ValueKey<String>(
                              'ai_quiz_view_source_card_button',
                            ),
                            onPressed: () => unawaited(
                              _handleOpenSourceCard(context, question.cardId),
                            ),
                            child: const Text('查看原卡'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      key: const ValueKey<String>(
                        'ai_quiz_view_source_card_button',
                      ),
                      onPressed: () => unawaited(
                        _handleOpenSourceCard(context, question.cardId),
                      ),
                      child: const Text('查看原卡'),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const ValueKey<String>('ai_quiz_next_button'),
                    onPressed: _handleAdvanceQuestion,
                    child: Text(
                      _currentIndex + 1 < questions.length ? '下一题' : '查看测验结果',
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCompletedSummaryView(BuildContext context) {
    final result = _quizResult;
    if (result == null || result.questions.isEmpty) {
      return _buildSetupView(context);
    }

    final questions = result.questions;
    final scheme = context.colorScheme;
    var correctCount = 0;
    final wrongItems = <({
      int index,
      QuizQuestion question,
      int? chosenIndex,
    })>[];
    final seenWrongCardIds = <String>{};
    final wrongCardIds = <String>[];

    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final chosen = _selectedAnswers[i];
      if (chosen == q.answerIndex) {
        correctCount++;
      } else {
        wrongItems.add((index: i, question: q, chosenIndex: chosen));
        if (seenWrongCardIds.add(q.cardId)) {
          wrongCardIds.add(q.cardId);
        }
      }
    }

    return Column(
      key: const ValueKey<String>('ai_quiz_completed_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Card(
          inert: true,
          radius: AppCorner.lg,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('测验完成总结', style: context.listTitleStyle),
                  StatBadge(
                    key: const ValueKey<String>('ai_quiz_score_badge'),
                    label: '得分 $correctCount / ${questions.length}',
                    tone: wrongItems.isEmpty
                        ? StatBadgeTone.success
                        : StatBadgeTone.primary,
                  ),
                ],
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: StatMetricTile(
                      label: '答对题数',
                      value: '$correctCount',
                      tone: StatBadgeTone.success,
                    ),
                  ),
                  Expanded(
                    child: StatMetricTile(
                      label: '错题数量',
                      value: '${wrongItems.length}',
                      tone: wrongItems.isEmpty
                          ? StatBadgeTone.neutral
                          : StatBadgeTone.error,
                    ),
                  ),
                ],
              ),
              Text(
                '本次测验结果仅作自测参考，未写入正式学习与到期排期记录。',
                style: context.listCaptionStyle,
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    key: const ValueKey<String>('ai_quiz_back_to_setup_button'),
                    onPressed: () {
                      setState(() {
                        _phase = _QuizViewPhase.setup;
                      });
                    },
                    child: const Text('调整题数'),
                  ),
                  OutlinedButton(
                    key: const ValueKey<String>('ai_quiz_regenerate_button'),
                    onPressed: () => unawaited(_handleStartGeneration(context)),
                    child: const Text('重新出题'),
                  ),
                  if (wrongCardIds.isNotEmpty)
                    FilledButton.icon(
                      key: const ValueKey<String>(
                        'ai_quiz_practice_wrong_button',
                      ),
                      onPressed: () => unawaited(
                        _handlePracticeWrongCards(context, wrongCardIds),
                      ),
                      icon: const GlyphIcon(AppGlyphs.play, size: 18),
                      label: Text('错题对应卡片自由加练（${wrongCardIds.length} 张）'),
                    ),
                ],
              ),
            ],
          ),
        ),

        if (wrongItems.isEmpty)
          Card(
            inert: true,
            radius: AppCorner.lg,
            padding: const EdgeInsets.all(18),
            child: Text(
              '全部题目作答正确，本次测验没有错题。',
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: scheme.onSurface),
            ),
          )
        else ...[
          const ListHeader(
            title: '错题回顾与来源原卡',
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          ),
          for (final item in wrongItems)
            Card(
              key: ValueKey<String>('ai_quiz_wrong_item_${item.index}'),
              inert: true,
              radius: AppCorner.lg,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Text(
                    '第 ${item.index + 1} 题 · ${item.question.question}',
                    style: context.listTitleStyle,
                  ),
                  Text(
                    '你的选择：${item.chosenIndex != null ? item.question.options[item.chosenIndex!] : "未作答"}',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: scheme.error),
                  ),
                  Text(
                    '正确答案：${item.question.options[item.question.answerIndex]}',
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: scheme.success),
                  ),
                  if (item.question.explanation.isNotEmpty)
                    Text(
                      '解析：${item.question.explanation}',
                      style: context.listSubtitleStyle,
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      key: ValueKey<String>(
                        'ai_quiz_summary_source_card_${item.index}',
                      ),
                      onPressed: () => unawaited(
                        _handleOpenSourceCard(context, item.question.cardId),
                      ),
                      child: const Text('查看来源原卡'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _QuizOptionTile extends StatelessWidget {
  const _QuizOptionTile({
    super.key,
    required this.optionIndex,
    required this.optionText,
    required this.chosenIndex,
    required this.correctIndex,
    required this.onTap,
  });

  final int optionIndex;
  final String optionText;
  final int? chosenIndex;
  final int correctIndex;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final isAnswered = chosenIndex != null;
    final isChosen = chosenIndex == optionIndex;
    final isCorrectOption = optionIndex == correctIndex;

    Color? badgeFill;
    Color? badgeForeground;
    Glyph? trailingGlyph;
    Color? trailingColor;

    if (isAnswered) {
      if (isCorrectOption) {
        badgeFill = scheme.successContainer;
        badgeForeground = scheme.onSuccessContainer;
        trailingGlyph = Glyphs.check;
        trailingColor = scheme.success;
      } else if (isChosen) {
        badgeFill = scheme.errorContainer;
        badgeForeground = scheme.onErrorContainer;
        trailingGlyph = Glyphs.close;
        trailingColor = scheme.error;
      }
    }

    return Card(
      inert: isAnswered,
      isSelected: isAnswered && (isCorrectOption || isChosen),
      radius: AppCorner.lg,
      onPressed: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        spacing: 12,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              color: badgeFill ?? context.raisedSurfaceLevel.colorOf(scheme),
              shape: AppShape.md,
            ),
            child: SizedBox(
              width: 30,
              height: 30,
              child: Center(
                child: Text(
                  '${optionIndex + 1}',
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(
                        color: badgeForeground ?? scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              optionText,
              style: AppTextStyle.body.of(context).copyWith(
                color: scheme.onSurface,
              ),
            ),
          ),
          if (trailingGlyph != null)
            GlyphIcon(
              trailingGlyph,
              size: 18,
              color: trailingColor,
            ),
        ],
      ),
    );
  }
}

class _SourceCardViewerSheet extends StatefulWidget {
  const _SourceCardViewerSheet({
    required this.card,
    this.deckName,
  });

  final Flashcard card;
  final String? deckName;

  @override
  State<_SourceCardViewerSheet> createState() => _SourceCardViewerSheetState();
}

class _SourceCardViewerSheetState extends State<_SourceCardViewerSheet> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final canPopInner = isSheetPage(context) && Navigator.of(context).canPop();
    final scheme = context.colorScheme;

    return ConstrainedBox(
      key: const ValueKey<String>('ai_quiz_source_card_sheet'),
      constraints: const BoxConstraints(maxHeight: 560),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _idleLoading,
          loading: _idleLoading,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('ai_quiz_source_card_close_button'),
                tooltip: canPopInner
                    ? UiLocalizations.of(barContext).back
                    : UiLocalizations.of(barContext).close,
                onPressed: () {
                  if (canPopInner) {
                    Navigator.of(barContext).pop();
                  } else {
                    barContext.safeNestedPop();
                  }
                },
                icon: GlyphIcon(
                  canPopInner
                      ? Glyphs.backFor(Theme.of(barContext).platform)
                      : Glyphs.close,
                ),
              ),
            ),
            title: const Text('来源原卡详情'),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final topInset = bodyContext.contentTopPadding;
            final bottomInset = bodyContext.bottomInset + 20;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, topInset, 16, bottomInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (widget.deckName case final name? when name.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StatBadge(
                        label: '所属卡组：$name',
                        tone: StatBadgeTone.neutral,
                      ),
                    ),
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Text('正面（问题）', style: bodyContext.listCaptionStyle),
                        SelectableText(
                          key: const ValueKey<String>(
                            'ai_quiz_source_card_front_text',
                          ),
                          widget.card.front,
                          style: AppTextStyle.body
                              .of(bodyContext)
                              .copyWith(color: scheme.onSurface, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Text('背面（答案）', style: bodyContext.listCaptionStyle),
                        SelectableText(
                          key: const ValueKey<String>(
                            'ai_quiz_source_card_back_text',
                          ),
                          widget.card.back,
                          style: AppTextStyle.body
                              .of(bodyContext)
                              .copyWith(color: scheme.onSurface, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                  if (widget.card.tags.isNotEmpty)
                    Card(
                      inert: true,
                      radius: AppCorner.lg,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Text('标签', style: bodyContext.listCaptionStyle),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in widget.card.tags)
                                MetaChip(label: tag),
                            ],
                          ),
                        ],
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
