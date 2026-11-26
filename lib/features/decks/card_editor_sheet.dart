import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/app_providers.dart';
import '../../core/models/models.dart';
import '../../ui/nested_sheet.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import 'decks_providers.dart';

/// Additional 24x24 geometric glyphs scoped to the Decks feature.
abstract final class DecksFeatureGlyphs {
  /// Trash bin glyph for single and batch delete actions.
  static const Glyph trash = Glyph([
    GlyphPolyline([
      GlyphVertex(4.5, 6.8),
      GlyphVertex(19.5, 6.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.2, 6.8),
      GlyphVertex(9.2, 4.4, 1.0),
      GlyphVertex(14.8, 4.4, 1.0),
      GlyphVertex(14.8, 6.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(6.6, 6.8),
      GlyphVertex(7.4, 19.4, 2.0),
      GlyphVertex(16.6, 19.4, 2.0),
      GlyphVertex(17.4, 6.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10.4, 10.6),
      GlyphVertex(10.4, 16.2),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(13.6, 10.6),
      GlyphVertex(13.6, 16.2),
    ], role: GlyphRole.detail),
  ]);

  /// Share arrow-out-of-box glyph for CSV sharing.
  static const Glyph share = Glyph([
    GlyphPolyline([
      GlyphVertex(12.0, 14.2),
      GlyphVertex(12.0, 3.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.4, 7.4),
      GlyphVertex(12.0, 3.8, 0.4),
      GlyphVertex(15.6, 7.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.5, 10.6),
      GlyphVertex(5.2, 10.6, 2.0),
      GlyphVertex(5.2, 19.6, 2.0),
      GlyphVertex(18.8, 19.6, 2.0),
      GlyphVertex(18.8, 10.6, 2.0),
      GlyphVertex(16.5, 10.6),
    ], role: GlyphRole.line),
  ]);

  /// Label tag glyph for tag filters and tag chips.
  static const Glyph tag = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(4.4, 4.4, 1.4),
        GlyphVertex(11.6, 4.4, 1.2),
        GlyphVertex(19.6, 12.4, 1.6),
        GlyphVertex(12.4, 19.6, 1.6),
        GlyphVertex(4.4, 11.6, 1.2),
      ],
      closed: true,
    ),
    GlyphCircle(8.4, 8.4, 1.3, role: GlyphRole.detail, solid: true),
  ]);
}

/// Shows a `FormSheet` to create a new deck or rename an existing deck
/// (preserving `existingDeck.id`). Returns the created or updated [DeckSummary].
Future<DeckSummary?> showDeckFormSheet(
  BuildContext context, {
  DeckSummary? existingDeck,
}) {
  return showNestedSheet<DeckSummary>(
    context,
    form: true,
    builder: (_) => DeckFormSheetPage(existingDeck: existingDeck),
  );
}

/// Form sheet page for creating or renaming a deck.
class DeckFormSheetPage extends ConsumerStatefulWidget {
  const DeckFormSheetPage({
    super.key,
    this.existingDeck,
  });

  final DeckSummary? existingDeck;

  bool get isRename => existingDeck != null;

  @override
  ConsumerState<DeckFormSheetPage> createState() => _DeckFormSheetPageState();
}

class _DeckFormSheetPageState extends ConsumerState<DeckFormSheetPage> {
  final ValueNotifier<bool> _saving = ValueNotifier<bool>(false);
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existingDeck?.name ?? '',
  );
  late final TextEditingController _descriptionController =
      TextEditingController(text: widget.existingDeck?.description ?? '');
  String? _validationError;

  @override
  void dispose() {
    _saving.dispose();
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_saving.value) {
      return;
    }
    final trimmedName = _nameController.text.trim();
    if (trimmedName.isEmpty) {
      setState(() {
        _validationError = '卡组名称不能为空';
      });
      BannerHost.maybeOf(context)?.show(
        '请输入非空的卡组名称',
        level: BannerLevel.warning,
      );
      return;
    }

    setState(() {
      _validationError = null;
    });
    _saving.value = true;
    try {
      final repo = ref.read(deckRepositoryProvider);
      final clock = ref.read(clockProvider);
      final description = _descriptionController.text.trim();
      late final DeckSummary result;
      if (widget.existingDeck case final existing?) {
        await repo.renameDeck(
          deckId: existing.id,
          name: trimmedName,
          description: description,
        );
        result =
            await repo.getDeckSummary(existing.id, now: clock.now()) ??
            existing.copyWith(name: trimmedName, description: description);
      } else {
        result = await repo.createDeck(
          name: trimmedName,
          description: description,
        );
      }
      if (!mounted) {
        return;
      }
      if (isSheetPage(context) && Navigator.of(context).canPop()) {
        Navigator.of(context).pop<DeckSummary>(result);
      } else {
        context.safeNestedPop<DeckSummary>(result);
      }
    } on Object catch (error) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '保存卡组失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _saving.value = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final scheme = context.colorScheme;
    final canPopInner = isSheetPage(context) && Navigator.of(context).canPop();

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _saving,
          loading: _saving,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('deck_form_close_button'),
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
            title: Text(widget.isRename ? '重命名卡组' : '新建卡组'),
            actions: genActions(
              [
                ValueListenableBuilder<bool>(
                  valueListenable: _saving,
                  builder: (_, isSaving, _) => FilledButton(
                    key: const ValueKey<String>('deck_form_submit_button'),
                    onPressed: isSaving ? null : () => unawaited(_handleSubmit()),
                    child: Text(widget.isRename ? '保存' : '创建'),
                  ),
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
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Text('卡组名称', style: bodyContext.listTitleStyle),
                        TextField(
                          key: const ValueKey<String>('deck_form_name_input'),
                          controller: _nameController,
                          autofocus: true,
                          maxLines: 1,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) {
                            if (_validationError != null) {
                              setState(() {
                                _validationError = null;
                              });
                            }
                          },
                          onSubmitted: (_) => unawaited(_handleSubmit()),
                          decoration: InputDecoration(
                            hintText: '例如：计算机网络核心概念',
                            filled: true,
                            fillColor: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                          ),
                        ),
                        if (_validationError case final errorText?)
                          Text(
                            errorText,
                            style: AppTextStyle.caption1
                                .of(bodyContext)
                                .copyWith(color: scheme.error),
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
                        Text('简介（可选）', style: bodyContext.listTitleStyle),
                        TextField(
                          key: const ValueKey<String>(
                            'deck_form_description_input',
                          ),
                          controller: _descriptionController,
                          maxLines: 3,
                          minLines: 2,
                          decoration: InputDecoration(
                            hintText: '简要说明卡组学习范围或来源...',
                            filled: true,
                            fillColor: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                          ),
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

/// Nested sheet/page picker allowing the user to select an existing deck or
/// create a new target deck without losing parent sheet state.
class DeckPickerSheetPage extends ConsumerStatefulWidget {
  const DeckPickerSheetPage({
    super.key,
    required this.currentDeckId,
    this.title = '选择目标卡组',
    this.excludeDeckIds = const <String>{},
  });

  final String? currentDeckId;
  final String title;
  final Set<String> excludeDeckIds;

  @override
  ConsumerState<DeckPickerSheetPage> createState() =>
      _DeckPickerSheetPageState();
}

class _DeckPickerSheetPageState extends ConsumerState<DeckPickerSheetPage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  void _popWithResult(BuildContext context, DeckSummary deck) {
    if (isSheetPage(context) && Navigator.of(context).canPop()) {
      Navigator.of(context).pop<DeckSummary>(deck);
    } else if (isSheetPage(context)) {
      context.safeNestedPop<DeckSummary>(deck);
    } else {
      Navigator.of(context).pop<DeckSummary>(deck);
    }
  }

  void _popCancel(BuildContext context) {
    if (isSheetPage(context) && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (isSheetPage(context)) {
      context.safeNestedPop();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _handleCreateNewDeck(BuildContext context) async {
    final created = await pushNestedPage<DeckSummary>(
      context,
      builder: (_) => const DeckFormSheetPage(),
    );
    if (created != null && context.mounted) {
      _popWithResult(context, created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final decksAsync = ref.watch(deckSummariesProvider);
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final canGoBack = isSheetPage(context) && Navigator.of(context).canPop();

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 500),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _idleLoading,
          loading: _idleLoading,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('deck_picker_back_button'),
                tooltip: canGoBack
                    ? UiLocalizations.of(barContext).back
                    : UiLocalizations.of(barContext).close,
                onPressed: () => _popCancel(barContext),
                icon: GlyphIcon(
                  canGoBack
                      ? Glyphs.backFor(Theme.of(barContext).platform)
                      : Glyphs.close,
                ),
              ),
            ),
            title: Text(widget.title),
            actions: genActions(
              [
                TextButton(
                  key: const ValueKey<String>('deck_picker_create_deck_button'),
                  onPressed: () => unawaited(_handleCreateNewDeck(barContext)),
                  child: const Text('新建卡组'),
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

            return decksAsync.when(
              loading: () => const Center(child: ActivityIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('加载卡组失败：$error'),
                ),
              ),
              data: (allDecks) {
                final decks = allDecks
                    .where((d) => !widget.excludeDeckIds.contains(d.id))
                    .toList(growable: false);

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    topPadding,
                    16,
                    bottomPadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Card(
                        key: const ValueKey<String>('deck_picker_new_deck_card'),
                        radius: AppCorner.lg,
                        onPressed: () =>
                            unawaited(_handleCreateNewDeck(bodyContext)),
                        child: const ListRow(
                          leading: GlyphIcon(AppGlyphs.add),
                          title: Text('新建目标卡组'),
                          subtitle: Text('创建新卡组并立即选为目标归属'),
                          trailing: GlyphIcon(Glyphs.chevronForward, size: 18),
                        ),
                      ),
                      if (decks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            '暂无可选其他卡组，请点击上方新建目标卡组。',
                            textAlign: TextAlign.center,
                            style: bodyContext.listSubtitleStyle,
                          ),
                        )
                      else
                        for (final deck in decks)
                          Card(
                            key: ValueKey<String>('deck_picker_item_${deck.id}'),
                            radius: AppCorner.lg,
                            isSelected: deck.id == widget.currentDeckId,
                            onPressed: () => _popWithResult(bodyContext, deck),
                            child: ListRow(
                              leading: const GlyphIcon(AppGlyphs.folder),
                              title: Text(deck.name),
                              subtitle: Text(
                                '共 ${deck.totalCards} 张 · 待复习 ${deck.dueReviewCount} 张',
                              ),
                              trailing: deck.id == widget.currentDeckId
                                  ? const GlyphIcon(Glyphs.check, size: 18)
                                  : null,
                            ),
                          ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

@immutable
class _EditorSnapshot {
  const _EditorSnapshot({
    required this.deckId,
    required this.front,
    required this.back,
    required this.tags,
  });

  final String deckId;
  final String front;
  final String back;
  final List<String> tags;

  bool matches({
    required String deckId,
    required String front,
    required String back,
    required List<String> tags,
  }) {
    return this.deckId == deckId &&
        this.front == front &&
        this.back == back &&
        listEquals(this.tags, tags);
  }
}

/// Reusable embedded card editor wrapper for wide split-pane layouts (`>= 1024 px`).
class CardEditorPane extends StatelessWidget {
  const CardEditorPane({
    super.key,
    this.editorKey,
    required this.initialDeckId,
    this.initialDeckName,
    this.initialCard,
    this.onCardSaved,
    this.onSavedAndResetForNew,
    this.onEmbeddedReset,
  });

  final GlobalKey<CardEditorSheetState>? editorKey;
  final String initialDeckId;
  final String? initialDeckName;
  final Flashcard? initialCard;
  final ValueChanged<Flashcard>? onCardSaved;
  final VoidCallback? onSavedAndResetForNew;
  final VoidCallback? onEmbeddedReset;

  @override
  Widget build(BuildContext context) {
    return CardEditorSheet(
      key: editorKey,
      initialDeckId: initialDeckId,
      initialDeckName: initialDeckName,
      initialCard: initialCard,
      embedded: true,
      onCardSaved: onCardSaved,
      onSavedAndResetForNew: onSavedAndResetForNew,
      onEmbeddedReset: onEmbeddedReset,
    );
  }
}

/// Multiline flashcard creator & editor supporting modal/sheet presentation
/// (`< 1024 px`) and permanent side-by-side embedded presentation (`>= 1024 px`),
/// keyboard shortcuts (`Ctrl/Cmd + S`, `Ctrl/Cmd + Enter`, `Esc`), nested deck
/// picker, exact formatting preservation, and unsaved-changes confirmation.
class CardEditorSheet extends ConsumerStatefulWidget {
  const CardEditorSheet({
    super.key,
    required this.initialDeckId,
    this.initialDeckName,
    this.initialCard,
    this.embedded = false,
    this.onCardSaved,
    this.onSavedAndResetForNew,
    this.onEmbeddedReset,
  });

  final String initialDeckId;
  final String? initialDeckName;
  final Flashcard? initialCard;
  final bool embedded;
  final ValueChanged<Flashcard>? onCardSaved;
  final VoidCallback? onSavedAndResetForNew;
  final VoidCallback? onEmbeddedReset;

  /// Opens [CardEditorSheet] as a responsive nested sheet / full-page sheet
  /// with full unsaved-change protection across barrier tap, back, and Esc.
  static Future<bool> show(
    BuildContext context, {
    required String deckId,
    String? initialDeckName,
    Flashcard? card,
  }) async {
    final editorKey = GlobalKey<CardEditorSheetState>();
    final saved = await showNestedExtend<bool>(
      context,
      onExit: () {
        unawaited(
          editorKey.currentState?.requestClose() ?? Future<void>.value(),
        );
      },
      onDismiss: (hasPushedPages) async {
        final state = editorKey.currentState;
        if (state == null) {
          return;
        }
        await state.handleSheetDismiss(hasPushedPages: hasPushedPages);
      },
      builder: (_) => CardEditorSheet(
        key: editorKey,
        initialDeckId: deckId,
        initialDeckName: initialDeckName,
        initialCard: card,
      ),
    );
    return saved ?? false;
  }

  @override
  ConsumerState<CardEditorSheet> createState() => CardEditorSheetState();
}

class CardEditorSheetState extends ConsumerState<CardEditorSheet> {
  final ValueNotifier<bool> _saving = ValueNotifier<bool>(false);
  late final TextEditingController _frontController;
  late final TextEditingController _backController;
  final TextEditingController _tagInputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final FocusNode _frontFocusNode = FocusNode(debugLabel: 'card_editor_front');
  final FocusNode _backFocusNode = FocusNode(debugLabel: 'card_editor_back');
  final FocusNode _tagFocusNode = FocusNode(debugLabel: 'card_editor_tag');

  late String _selectedDeckId;
  String? _selectedDeckNameFallback;
  String? _editingCardId;
  late List<String> _selectedTags;
  late _EditorSnapshot _initialSnapshot;

  bool _keepTagsOnCreateNext = true;
  bool _didModifyAnything = false;
  bool _allowImmediatePop = false;
  bool _isShowingDiscardDialog = false;

  ValueNotifier<SheetDismissHandler?>? _attachedDismissScope;
  SheetDismissHandler? _previousDismissHandler;

  bool get isEditingExisting => _editingCardId != null;

  /// Whether the user has unsaved edits compared against [_initialSnapshot].
  bool get isDirty {
    if (_allowImmediatePop) {
      return false;
    }
    return !_initialSnapshot.matches(
      deckId: _selectedDeckId,
      front: _frontController.text,
      back: _backController.text,
      tags: _effectiveTags(),
    );
  }

  @override
  void initState() {
    super.initState();
    final card = widget.initialCard;
    _selectedDeckId = card?.deckId ?? widget.initialDeckId;
    _selectedDeckNameFallback = widget.initialDeckName;
    _editingCardId = card?.id;
    _selectedTags = List<String>.of(card?.tags ?? const <String>[]);
    _frontController = TextEditingController(text: card?.front ?? '');
    _backController = TextEditingController(text: card?.back ?? '');
    _initialSnapshot = _EditorSnapshot(
      deckId: _selectedDeckId,
      front: _frontController.text,
      back: _backController.text,
      tags: List<String>.unmodifiable(_selectedTags),
    );

    _frontController.addListener(_handleInputChanged);
    _backController.addListener(_handleInputChanged);
    _tagInputController.addListener(_handleInputChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSheetDismissScope();
  }

  @override
  void didUpdateWidget(covariant CardEditorSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.embedded &&
        (widget.initialCard?.id != oldWidget.initialCard?.id ||
            widget.initialDeckId != oldWidget.initialDeckId) &&
        !isDirty) {
      _applyTarget(
        deckId: widget.initialCard?.deckId ?? widget.initialDeckId,
        deckNameFallback: widget.initialDeckName,
        card: widget.initialCard,
      );
    }
  }

  void _syncSheetDismissScope() {
    if (widget.embedded) {
      _detachSheetDismissScope();
      return;
    }
    final scope = SheetDismissScope.of(context);
    if (identical(scope, _attachedDismissScope)) {
      return;
    }
    _detachSheetDismissScope();
    if (scope != null) {
      _attachedDismissScope = scope;
      if (scope.value != _handleDirectScopeDismiss) {
        _previousDismissHandler = scope.value;
      }
      scope.value = _handleDirectScopeDismiss;
    }
  }

  void _detachSheetDismissScope() {
    final scope = _attachedDismissScope;
    if (scope != null && scope.value == _handleDirectScopeDismiss) {
      scope.value = _previousDismissHandler;
    }
    _attachedDismissScope = null;
    _previousDismissHandler = null;
  }

  @override
  void dispose() {
    _detachSheetDismissScope();
    _frontController.removeListener(_handleInputChanged);
    _backController.removeListener(_handleInputChanged);
    _tagInputController.removeListener(_handleInputChanged);
    _saving.dispose();
    _frontController.dispose();
    _backController.dispose();
    _tagInputController.dispose();
    _scrollController.dispose();
    _frontFocusNode.dispose();
    _backFocusNode.dispose();
    _tagFocusNode.dispose();
    super.dispose();
  }

  void _handleInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Replaces the edited target cleanly (caller should invoke
  /// [confirmDiscardIfDirty] beforehand when switching targets in split view).
  void loadTarget({
    required String deckId,
    String? deckNameFallback,
    Flashcard? card,
    bool requestFrontFocus = false,
  }) {
    setState(() {
      _applyTarget(
        deckId: card?.deckId ?? deckId,
        deckNameFallback: deckNameFallback,
        card: card,
      );
    });
    if (requestFrontFocus && mounted) {
      _frontFocusNode.requestFocus();
    }
  }

  void _applyTarget({
    required String deckId,
    String? deckNameFallback,
    Flashcard? card,
  }) {
    _selectedDeckId = deckId;
    if (deckNameFallback != null) {
      _selectedDeckNameFallback = deckNameFallback;
    }
    _editingCardId = card?.id;
    _selectedTags = List<String>.of(card?.tags ?? const <String>[]);
    _frontController.text = card?.front ?? '';
    _backController.text = card?.back ?? '';
    _tagInputController.clear();
    _initialSnapshot = _EditorSnapshot(
      deckId: _selectedDeckId,
      front: _frontController.text,
      back: _backController.text,
      tags: List<String>.unmodifiable(_selectedTags),
    );
  }

  List<String> _splitPendingTags(String raw) {
    if (raw.trim().isEmpty) {
      return const <String>[];
    }
    return normalizeTags(raw.split(RegExp(r'[,，\n]')));
  }

  List<String> _effectiveTags() {
    final pending = _splitPendingTags(_tagInputController.text);
    if (pending.isEmpty) {
      return normalizeTags(_selectedTags);
    }
    return normalizeTags(<String>[..._selectedTags, ...pending]);
  }

  void _commitTagInputField() {
    final pending = _splitPendingTags(_tagInputController.text);
    if (pending.isEmpty) {
      _tagInputController.clear();
      return;
    }
    setState(() {
      _selectedTags = normalizeTags(<String>[..._selectedTags, ...pending]);
      _tagInputController.clear();
    });
  }

  void _toggleTag(String tag) {
    setState(() {
      final mutable = List<String>.of(_selectedTags);
      if (!mutable.remove(tag)) {
        mutable.add(tag);
      }
      _selectedTags = normalizeTags(mutable);
    });
  }

  Future<void> _handleDirectScopeDismiss() async {
    if (!mounted) {
      return;
    }
    if (isSheetPage(context) && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    await requestClose();
  }

  /// Invoked by [NestedPagedSheet.onDismiss] when outside barrier/drag dismiss occurs.
  Future<void> handleSheetDismiss({required bool hasPushedPages}) async {
    if (!mounted) {
      return;
    }
    if (hasPushedPages && isSheetPage(context) && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    await requestClose();
  }

  /// Prompts the user to confirm discarding unsaved changes if [isDirty] is
  /// `true`. Returns `true` if clean or user confirmed discard; `false` if the
  /// user chose to keep editing.
  Future<bool> confirmDiscardIfDirty() async {
    if (!isDirty) {
      return true;
    }
    if (_isShowingDiscardDialog) {
      return false;
    }
    _isShowingDiscardDialog = true;
    try {
      final shouldDiscard = await showFloatingDialog<bool>(
        context: sheetNavigatorOf(context).context,
        dismissible: false,
        child: Builder(
          builder: (dialogContext) => AlertDialog(
            title: '放弃未保存修改？',
            destructive: true,
            actions: [
              TextButton(
                key: const ValueKey<String>('discard_dialog_keep_editing'),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('继续编辑'),
              ),
              TextButton(
                key: const ValueKey<String>('discard_dialog_confirm_discard'),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('放弃未保存修改'),
              ),
            ],
            child: const Text('当前卡片包含未保存的内容，放弃后已编辑的正反面与标签修改不会写入卡库。'),
          ),
        ),
      );
      return shouldDiscard ?? false;
    } finally {
      _isShowingDiscardDialog = false;
    }
  }

  /// Requests closing or resetting the editor, showing the discard confirmation
  /// dialog whenever [isDirty] is `true`.
  Future<void> requestClose() async {
    if (_saving.value) {
      return;
    }
    if (!widget.embedded &&
        isSheetPage(context) &&
        Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }

    final allowed = await confirmDiscardIfDirty();
    if (!allowed || !mounted) {
      return;
    }

    if (widget.embedded) {
      setState(() {
        _selectedDeckId = _initialSnapshot.deckId;
        _selectedTags = List<String>.of(_initialSnapshot.tags);
        _frontController.text = _initialSnapshot.front;
        _backController.text = _initialSnapshot.back;
        _tagInputController.clear();
      });
      widget.onEmbeddedReset?.call();
      return;
    }

    setState(() {
      _allowImmediatePop = true;
    });
    if (isSheetPage(context)) {
      context.safeNestedPop<bool>(_didModifyAnything);
    } else if (Navigator.maybeOf(context)?.canPop() ?? false) {
      Navigator.of(context).pop<bool>(_didModifyAnything);
    }
  }

  Future<void> _handlePickDeck(BuildContext context) async {
    final picked = await pushNestedPage<DeckSummary>(
      context,
      builder: (_) => DeckPickerSheetPage(currentDeckId: _selectedDeckId),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDeckId = picked.id;
        _selectedDeckNameFallback = picked.name;
      });
    }
  }

  Future<void> _handleSave({required bool andCreateAnother}) async {
    if (_saving.value) {
      return;
    }
    // Validate non-empty after stripping whitespace, while preserving exact
    // raw text (leading zeros, multiline breaks, quotes, commas) on save.
    final rawFront = _frontController.text;
    final rawBack = _backController.text;
    if (rawFront.trim().isEmpty || rawBack.trim().isEmpty) {
      BannerHost.maybeOf(context)?.show(
        '正面和背面内容均不能为空',
        level: BannerLevel.warning,
      );
      if (rawFront.trim().isEmpty) {
        _frontFocusNode.requestFocus();
      } else {
        _backFocusNode.requestFocus();
      }
      return;
    }

    final tagsToSave = _effectiveTags();
    _saving.value = true;
    try {
      final repo = ref.read(deckRepositoryProvider);
      final savedCard = await repo.saveCard(
        SaveCardInput(
          id: _editingCardId,
          deckId: _selectedDeckId,
          front: rawFront,
          back: rawBack,
          tags: tagsToSave,
        ),
      );
      if (!mounted) {
        return;
      }

      _didModifyAnything = true;
      widget.onCardSaved?.call(savedCard);

      if (andCreateAnother) {
        final nextTags = _keepTagsOnCreateNext
            ? List<String>.of(tagsToSave)
            : <String>[];
        setState(() {
          _editingCardId = null;
          _selectedTags = nextTags;
          _frontController.clear();
          _backController.clear();
          _tagInputController.clear();
          _initialSnapshot = _EditorSnapshot(
            deckId: _selectedDeckId,
            front: '',
            back: '',
            tags: List<String>.unmodifiable(nextTags),
          );
        });
        widget.onSavedAndResetForNew?.call();
        BannerHost.maybeOf(context)?.show(
          '已保存，请继续输入下一张闪卡',
          level: BannerLevel.success,
        );
        _frontFocusNode.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_frontFocusNode.hasFocus) {
            _frontFocusNode.requestFocus();
          }
        });
        return;
      }

      if (widget.embedded) {
        setState(() {
          _editingCardId = savedCard.id;
          _selectedTags = List<String>.of(savedCard.tags);
          _tagInputController.clear();
          _initialSnapshot = _EditorSnapshot(
            deckId: savedCard.deckId,
            front: savedCard.front,
            back: savedCard.back,
            tags: List<String>.unmodifiable(savedCard.tags),
          );
        });
        BannerHost.maybeOf(context)?.show(
          '闪卡已保存',
          level: BannerLevel.success,
        );
        return;
      }

      setState(() {
        _allowImmediatePop = true;
      });
      if (isSheetPage(context)) {
        context.safeNestedPop<bool>(true);
      } else if (Navigator.maybeOf(context)?.canPop() ?? false) {
        Navigator.of(context).pop<bool>(true);
      }
    } on Object catch (error) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '保存闪卡失败：$error',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        _saving.value = false;
      }
    }
  }

  Widget _buildEditorBody(
    BuildContext bodyContext, {
    required String resolvedDeckName,
    required List<String> deckTags,
    required EdgeInsets padding,
  }) {
    final scheme = bodyContext.colorScheme;
    final allSelectableTags = <String>{
      ...deckTags,
      ..._selectedTags,
    }.toList(growable: false);

    return SingleChildScrollView(
      key: const ValueKey<String>('card_editor_scroll_view'),
      controller: _scrollController,
      padding: padding,
      child: FocusTraversalGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Focus(
              canRequestFocus: false,
              descendantsAreFocusable: false,
              child: Card(
                key: const ValueKey<String>('card_editor_deck_tile'),
                radius: AppCorner.lg,
                onPressed: () => unawaited(_handlePickDeck(bodyContext)),
                child: ListRow(
                  leading: const GlyphIcon(AppGlyphs.folder),
                  title: const Text('所属卡组'),
                  subtitle: Text(resolvedDeckName),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 18),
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '正面（问题）',
                          style: bodyContext.listTitleStyle,
                        ),
                      ),
                      Text(
                        '原样保留多行与前导零',
                        style: bodyContext.listCaptionStyle,
                      ),
                    ],
                  ),
                  TextField(
                    key: const ValueKey<String>('card_editor_front_input'),
                    controller: _frontController,
                    focusNode: _frontFocusNode,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    minLines: 3,
                    maxLines: 6,
                    decoration: InputDecoration(
                      hintText: '输入问题（支持多行文本、英文引号、逗号及 0012 前导零）...',
                      filled: true,
                      fillColor: bodyContext.raisedSurfaceLevel.colorOf(scheme),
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
                    key: const ValueKey<String>('card_editor_back_input'),
                    controller: _backController,
                    focusNode: _backFocusNode,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    minLines: 3,
                    maxLines: 6,
                    decoration: InputDecoration(
                      hintText: '输入答案或解析...',
                      filled: true,
                      fillColor: bodyContext.raisedSurfaceLevel.colorOf(scheme),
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
                spacing: 10,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('标签', style: bodyContext.listTitleStyle),
                      ),
                      Focus(
                        canRequestFocus: false,
                        descendantsAreFocusable: false,
                        child: Chip(
                          key: const ValueKey<String>(
                            'card_editor_keep_tags_chip',
                          ),
                          label: '连续制卡保留标签',
                          selected: _keepTagsOnCreateNext,
                          onPressed: () {
                            setState(() {
                              _keepTagsOnCreateNext = !_keepTagsOnCreateNext;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey<String>('card_editor_tag_input'),
                          controller: _tagInputController,
                          focusNode: _tagFocusNode,
                          maxLines: 1,
                          textInputAction: TextInputAction.done,
                          onChanged: (value) {
                            if (value.contains(',') || value.contains('，')) {
                              _commitTagInputField();
                            }
                          },
                          onSubmitted: (_) => _commitTagInputField(),
                          decoration: InputDecoration(
                            hintText: '输入标签，按回车或逗号添加...',
                            filled: true,
                            fillColor: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                          ),
                        ),
                      ),
                      Focus(
                        canRequestFocus: false,
                        descendantsAreFocusable: false,
                        child: OutlinedButton(
                          key: const ValueKey<String>(
                            'card_editor_add_tag_button',
                          ),
                          onPressed: _commitTagInputField,
                          child: const Text('添加'),
                        ),
                      ),
                    ],
                  ),
                  if (allSelectableTags.isNotEmpty)
                    Focus(
                      canRequestFocus: false,
                      descendantsAreFocusable: false,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final tag in allSelectableTags)
                            Chip(
                              key: ValueKey<String>('card_editor_tag_chip_$tag'),
                              label: tag,
                              selected: _selectedTags.contains(tag),
                              onPressed: () => _toggleTag(tag),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Focus(
              canRequestFocus: false,
              descendantsAreFocusable: false,
              child: ValueListenableBuilder<bool>(
                valueListenable: _saving,
                builder: (_, isSaving, _) => Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (widget.embedded && (isDirty || isEditingExisting))
                      TextButton(
                        key: const ValueKey<String>(
                          'card_editor_embedded_cancel_button',
                        ),
                        onPressed: isSaving
                            ? null
                            : () => unawaited(requestClose()),
                        child: Text(isDirty ? '放弃修改' : '切换为新建'),
                      ),
                    OutlinedButton(
                      key: const ValueKey<String>(
                        'card_editor_save_and_new_button',
                      ),
                      onPressed: isSaving
                          ? null
                          : () =>
                                unawaited(_handleSave(andCreateAnother: true)),
                      child: const Text('保存并新建'),
                    ),
                    FilledButton(
                      key: const ValueKey<String>('card_editor_save_button'),
                      onPressed: isSaving
                          ? null
                          : () =>
                                unawaited(_handleSave(andCreateAnother: false)),
                      child: const Text('保存'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
    final deckSummaryAsync = ref.watch(deckSummaryByIdProvider(_selectedDeckId));
    final deckTagsAsync = ref.watch(deckTagsProvider(_selectedDeckId));

    final resolvedDeckName =
        deckSummaryAsync.asData?.value?.name ??
        _selectedDeckNameFallback ??
        '已选卡组';
    final deckTags = deckTagsAsync.asData?.value ?? const <String>[];

    final shortcuts = <ShortcutBinding>[
      ShortcutBinding.primaryCommand(
        LogicalKeyboardKey.keyS,
        platform: platform,
        allowWhenEditingText: true,
        onTrigger: () => unawaited(_handleSave(andCreateAnother: false)),
      ),
      ShortcutBinding(
        activator: SingleActivator(
          LogicalKeyboardKey.enter,
          control: !isApple,
          meta: isApple,
        ),
        allowWhenEditingText: true,
        onTrigger: () => unawaited(_handleSave(andCreateAnother: true)),
      ),
      ShortcutBinding(
        activator: SingleActivator(
          LogicalKeyboardKey.numpadEnter,
          control: !isApple,
          meta: isApple,
        ),
        allowWhenEditingText: true,
        onTrigger: () => unawaited(_handleSave(andCreateAnother: true)),
      ),
      ShortcutBinding(
        activator: const SingleActivator(LogicalKeyboardKey.escape),
        allowWhenEditingText: true,
        onTrigger: () => unawaited(requestClose()),
      ),
    ];

    if (widget.embedded) {
      final scheme = context.colorScheme;
      return AppShortcutScope(
        bindings: shortcuts,
        child: Card(
          key: const ValueKey<String>('card_editor_embedded_pane'),
          inert: true,
          radius: AppCorner.xl,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 16, 12),
                child: Row(
                  spacing: 10,
                  children: [
                    GlyphIcon(
                      isEditingExisting ? AppGlyphs.edit : AppGlyphs.add,
                      size: 20,
                      color: scheme.primary,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            isEditingExisting ? '编辑闪卡' : '新建闪卡',
                            style: AppTextStyle.headline.of(context),
                          ),
                          Text(
                            isDirty
                                ? '存在未保存更改 · Ctrl+S 保存 / Ctrl+Enter 保存并新建'
                                : 'Ctrl+S 保存 · Ctrl+Enter 连续制卡',
                            style: context.listCaptionStyle,
                          ),
                        ],
                      ),
                    ),
                    if (isDirty)
                      const StatBadge(
                        label: '未保存',
                        tone: StatBadgeTone.warning,
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _buildEditorBody(
                  context,
                  resolvedDeckName: resolvedDeckName,
                  deckTags: deckTags,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    return PopScope(
      canPop: !isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(requestClose());
        }
      },
      child: AppShortcutScope(
        bindings: shortcuts,
        child: PrismScaffold(
          bar: ScaffoldBar(
            isCompact: isCompact,
            listenable: _saving,
            loading: _saving,
            builder: (barContext) => AppBar(
              leading: Center(
                child: IconButton(
                  key: const ValueKey<String>('card_editor_close_button'),
                  tooltip: UiLocalizations.of(barContext).close,
                  onPressed: () => unawaited(requestClose()),
                  icon: const GlyphIcon(Glyphs.close),
                ),
              ),
              title: Text(isEditingExisting ? '编辑闪卡' : '新建闪卡'),
              actions: genActions(
                [
                  ValueListenableBuilder<bool>(
                    valueListenable: _saving,
                    builder: (_, isSaving, _) => FilledButton(
                      key: const ValueKey<String>(
                        'card_editor_bar_save_button',
                      ),
                      onPressed: isSaving
                          ? null
                          : () => unawaited(
                              _handleSave(andCreateAnother: false),
                            ),
                      child: const Text('保存'),
                    ),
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
              return _buildEditorBody(
                bodyContext,
                resolvedDeckName: resolvedDeckName,
                deckTags: deckTags,
                padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              );
            },
          ),
        ),
      ),
    );
  }
}
