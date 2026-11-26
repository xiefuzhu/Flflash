import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import '../../ui/nested_sheet.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';

/// Encoding selection mode in [CsvImportPreviewSheet].
enum CsvEncodingMode {
  auto,
  utf8,
  gbk,
}

/// Ordered list of semantic column roles presented in the preview mapper.
const List<CsvFieldRole> _kConfigurableRoles = <CsvFieldRole>[
  CsvFieldRole.front,
  CsvFieldRole.back,
  CsvFieldRole.tags,
  CsvFieldRole.deckName,
  CsvFieldRole.deckId,
  CsvFieldRole.cardId,
];

/// Opens [CsvImportPreviewSheet] inside a [NestedPagedSheet] so nested child
/// pages (such as [CsvTargetDeckPickerSheetPage]) push into the same sheet
/// navigator while keeping mapping, filters, per-row overrides, and scroll
/// offsets intact.
Future<CsvImportCommitResult?> showCsvImportPreviewSheet(
  BuildContext context, {
  required String fileName,
  required Uint8List bytes,
  String? initialDeckId,
  CsvTargetDeckChoice? initialTargetDeck,
  Future<PickedCsvFile?> Function()? onPickAnotherFile,
  bool form = true,
}) {
  return showNestedSheet<CsvImportCommitResult>(
    context,
    form: form,
    builder: (_) => CsvImportPreviewSheet(
      fileName: fileName,
      bytes: bytes,
      initialDeckId: initialDeckId,
      initialTargetDeck: initialTargetDeck,
      onPickAnotherFile: onPickAnotherFile,
    ),
  );
}

/// Interactive CSV import preview, column mapper, conflict resolver, and
/// nested deck selector sheet.
class CsvImportPreviewSheet extends ConsumerStatefulWidget {
  const CsvImportPreviewSheet({
    super.key,
    required this.fileName,
    required this.bytes,
    this.initialDeckId,
    this.initialTargetDeck,
    this.onPickAnotherFile,
  });

  factory CsvImportPreviewSheet.fromPickedFile({
    Key? key,
    required PickedCsvFile file,
    String? initialDeckId,
    CsvTargetDeckChoice? initialTargetDeck,
    Future<PickedCsvFile?> Function()? onPickAnotherFile,
  }) {
    return CsvImportPreviewSheet(
      key: key,
      fileName: file.fileName,
      bytes: file.bytes,
      initialDeckId: initialDeckId,
      initialTargetDeck: initialTargetDeck,
      onPickAnotherFile: onPickAnotherFile,
    );
  }

  final String fileName;
  final Uint8List bytes;
  final String? initialDeckId;
  final CsvTargetDeckChoice? initialTargetDeck;
  final Future<PickedCsvFile?> Function()? onPickAnotherFile;

  @override
  ConsumerState<CsvImportPreviewSheet> createState() =>
      _CsvImportPreviewSheetState();
}

class _CsvImportPreviewSheetState extends ConsumerState<CsvImportPreviewSheet> {
  final ValueNotifier<bool> _loadingNotifier = ValueNotifier<bool>(true);
  final ScrollController _scrollController = ScrollController();

  late String _fileName = widget.fileName;
  late Uint8List _bytes = widget.bytes;

  CsvEncodingMode _encodingMode = CsvEncodingMode.auto;
  CsvDecodeResult? _decoded;
  CsvFormatException? _decodeError;
  String? _analysisError;

  CsvColumnMapping? _mapping;
  bool _userCustomizedMapping = false;
  CsvFieldRole? _expandedRole;

  CsvTargetDeckChoice? _targetDeck;
  final Map<String, SameNameDeckResolution> _sameNameResolutions =
      <String, SameNameDeckResolution>{};

  ConflictResolution _batchConflictResolution =
      ConflictResolution.overwriteLocal;
  DuplicateSuspectResolution _batchSuspectResolution =
      DuplicateSuspectResolution.skip;
  bool _syncDeckOnOverwrite = false;
  bool _skipErrorItems = false;

  final Map<int, ConflictResolution> _itemConflictOverrides =
      <int, ConflictResolution>{};
  final Map<int, DuplicateSuspectResolution> _itemSuspectOverrides =
      <int, DuplicateSuspectResolution>{};

  CsvImportCategory? _categoryFilter;
  final Set<int> _expandedDiffRecords = <int>{};

  CsvImportPlan? _plan;
  CsvImportCommitResult? _commitResult;
  String? _commitError;
  bool _committing = false;
  int _analysisToken = 0;

  @override
  void initState() {
    super.initState();
    _targetDeck = widget.initialTargetDeck;
    unawaited(_initialize());
  }

  @override
  void dispose() {
    _loadingNotifier.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (_targetDeck == null && widget.initialDeckId != null) {
      final initialId = widget.initialDeckId!.trim();
      if (initialId.isNotEmpty) {
        try {
          final summary = await ref
              .read(deckRepositoryProvider)
              .getDeckSummary(initialId);
          if (summary != null && mounted) {
            _targetDeck = CsvTargetDeckChoice(
              deckId: summary.id,
              deckName: summary.name,
            );
          }
        } on Object {
          // Proceed without preselected deck if lookup fails.
        }
      }
    }
    await _decodeAndRebuildPlan();
  }

  CsvEncoding? _forcedEncodingFor(CsvEncodingMode mode) {
    return switch (mode) {
      CsvEncodingMode.auto => null,
      CsvEncodingMode.utf8 => CsvEncoding.utf8,
      CsvEncodingMode.gbk => CsvEncoding.gbk,
    };
  }

  Future<void> _decodeAndRebuildPlan() async {
    if (!mounted) {
      return;
    }
    _loadingNotifier.value = true;
    try {
      final codec = ref.read(csvCodecProvider);
      final analyzer = ref.read(csvImportAnalyzerProvider);
      final decoded = codec.decodeCsvBytes(
        _bytes,
        forcedEncoding: _forcedEncodingFor(_encodingMode),
      );
      final currentHasHeader = _mapping?.hasHeader ?? true;
      final nextMapping = (_userCustomizedMapping && _mapping != null)
          ? _mapping!
          : analyzer.inferColumnMapping(
              decoded.rows,
              hasHeader: currentHasHeader,
            );

      setState(() {
        _decoded = decoded;
        _decodeError = null;
        _analysisError = null;
        _mapping = nextMapping;
      });
      await _rebuildPlan();
    } on CsvFormatException catch (err) {
      if (!mounted) {
        return;
      }
      setState(() {
        _decoded = null;
        _plan = null;
        _decodeError = err;
        _analysisError = null;
      });
      _loadingNotifier.value = false;
    } on Object catch (err) {
      if (!mounted) {
        return;
      }
      setState(() {
        _decoded = null;
        _plan = null;
        _decodeError = null;
        _analysisError = '解析 CSV 文件失败：$err';
      });
      _loadingNotifier.value = false;
    }
  }

  Future<void> _rebuildPlan() async {
    final decoded = _decoded;
    final mapping = _mapping;
    if (decoded == null || mapping == null || !mounted) {
      _loadingNotifier.value = false;
      return;
    }

    final token = ++_analysisToken;
    _loadingNotifier.value = true;
    try {
      final analyzer = ref.read(csvImportAnalyzerProvider);
      final nextPlan = await analyzer.buildImportPlan(
        sourceFileName: _fileName,
        decoded: decoded,
        mappingOverride: mapping,
        defaultTargetDeck: _targetDeck,
        sameNameResolutions: _sameNameResolutions,
        batchConflictResolution: _batchConflictResolution,
        batchSuspectResolution: _batchSuspectResolution,
        syncDeckOnOverwrite: _syncDeckOnOverwrite,
        skipErrorItems: _skipErrorItems,
        itemConflictOverrides: _itemConflictOverrides,
        itemSuspectOverrides: _itemSuspectOverrides,
      );
      if (!mounted || token != _analysisToken) {
        return;
      }
      setState(() {
        _plan = nextPlan;
        _analysisError = null;
      });
    } on Object catch (err) {
      if (!mounted || token != _analysisToken) {
        return;
      }
      setState(() {
        _analysisError = '生成导入预览失败：$err';
      });
    } finally {
      if (mounted && token == _analysisToken) {
        _loadingNotifier.value = false;
      }
    }
  }

  Future<void> _handleRepickFile() async {
    PickedCsvFile? picked;
    if (widget.onPickAnotherFile != null) {
      picked = await widget.onPickAnotherFile!();
    } else {
      try {
        picked = await ref.read(fileTransferServiceProvider).pickCsvFile();
      } on UnimplementedError {
        picked = null;
      }
    }
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _fileName = picked!.fileName;
      _bytes = picked.bytes;
      _userCustomizedMapping = false;
      _mapping = null;
      _expandedRole = null;
      _sameNameResolutions.clear();
      _itemConflictOverrides.clear();
      _itemSuspectOverrides.clear();
      _expandedDiffRecords.clear();
      _categoryFilter = null;
      _skipErrorItems = false;
      _commitResult = null;
      _commitError = null;
    });
    await _decodeAndRebuildPlan();
  }

  void _handleChangeEncodingMode(CsvEncodingMode mode) {
    if (_encodingMode == mode) {
      return;
    }
    setState(() {
      _encodingMode = mode;
      _commitError = null;
    });
    unawaited(_decodeAndRebuildPlan());
  }

  void _handleToggleHasHeader(bool nextHasHeader) {
    final decoded = _decoded;
    if (decoded == null) {
      return;
    }
    final analyzer = ref.read(csvImportAnalyzerProvider);
    final reInferred = analyzer.inferColumnMapping(
      decoded.rows,
      hasHeader: nextHasHeader,
    );
    setState(() {
      _userCustomizedMapping = true;
      _mapping = reInferred;
      _itemConflictOverrides.clear();
      _itemSuspectOverrides.clear();
      _expandedDiffRecords.clear();
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleAssignRoleToColumn(CsvFieldRole role, int? columnIndex) {
    final current = _mapping;
    if (current == null) {
      return;
    }
    final maxCols = _detectedColumnCount;
    final nextRoles = <int, CsvFieldRole>{
      for (var i = 0; i < maxCols; i++)
        i: current.columnRoles[i] ?? CsvFieldRole.ignore,
    };

    for (final key in nextRoles.keys.toList(growable: false)) {
      if (nextRoles[key] == role) {
        nextRoles[key] = CsvFieldRole.ignore;
      }
    }
    if (columnIndex != null && columnIndex >= 0 && columnIndex < maxCols) {
      nextRoles[columnIndex] = role;
    }

    setState(() {
      _userCustomizedMapping = true;
      _mapping = CsvColumnMapping(
        hasHeader: current.hasHeader,
        columnRoles: nextRoles,
      );
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  Future<void> _handleOpenTargetDeckPicker(BuildContext bodyContext) async {
    final chosen = await pushNestedPage<CsvTargetDeckChoice>(
      bodyContext,
      builder: (_) => CsvTargetDeckPickerSheetPage(currentChoice: _targetDeck),
    );
    if (chosen == null || !mounted) {
      return;
    }
    setState(() {
      _targetDeck = chosen;
      _commitError = null;
    });
    await _rebuildPlan();
  }

  void _handleSameNameResolution(
    String fileDeckId,
    SameNameDeckResolution resolution,
  ) {
    setState(() {
      _sameNameResolutions[fileDeckId] = resolution;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleBatchConflictResolution(ConflictResolution resolution) {
    if (_batchConflictResolution == resolution) {
      return;
    }
    setState(() {
      _batchConflictResolution = resolution;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleBatchSuspectResolution(DuplicateSuspectResolution resolution) {
    if (_batchSuspectResolution == resolution) {
      return;
    }
    setState(() {
      _batchSuspectResolution = resolution;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleToggleSyncDeckOnOverwrite(bool value) {
    setState(() {
      _syncDeckOnOverwrite = value;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleToggleSkipErrorItems(bool value) {
    setState(() {
      _skipErrorItems = value;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleItemConflictOverride(
    int recordIndex,
    ConflictResolution resolution,
  ) {
    setState(() {
      _itemConflictOverrides[recordIndex] = resolution;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  void _handleItemSuspectOverride(
    int recordIndex,
    DuplicateSuspectResolution resolution,
  ) {
    setState(() {
      _itemSuspectOverrides[recordIndex] = resolution;
      _commitError = null;
    });
    unawaited(_rebuildPlan());
  }

  Future<void> _handleCommitImport() async {
    final plan = _plan;
    if (plan == null || !plan.canCommit || _committing) {
      return;
    }
    setState(() {
      _committing = true;
      _commitError = null;
    });
    _loadingNotifier.value = true;
    try {
      final result = await ref
          .read(csvExchangeServiceProvider)
          .commitImportPlan(plan);
      if (!mounted) {
        return;
      }
      setState(() {
        _committing = false;
        _commitResult = result;
      });
    } on Object catch (err) {
      if (!mounted) {
        return;
      }
      setState(() {
        _committing = false;
        _commitError = '导入提交失败，已全量回滚：$err';
      });
    } finally {
      if (mounted) {
        _loadingNotifier.value = false;
      }
    }
  }

  Future<void> _handleStartReview(BuildContext context) async {
    final result = _commitResult;
    final deckId = result?.primaryDeckId;
    if (result == null || deckId == null || deckId.isEmpty) {
      return;
    }
    final launcher = ref.read(appFeatureLauncherProvider);
    final inSheet = isSheetPage(context);
    final outerContext = inSheet ? sheetNavigatorOf(context).context : context;
    if (inSheet || Navigator.maybeOf(context)?.canPop() == true) {
      context.safeNestedPop<CsvImportCommitResult>(result);
    }
    final targetContext = outerContext.mounted ? outerContext : context;
    if (targetContext.mounted) {
      await launcher.openDeckReview(targetContext, deckId);
    }
  }

  int get _detectedColumnCount {
    final decoded = _decoded;
    if (decoded == null || decoded.rows.isEmpty) {
      return 0;
    }
    var maxCols = 0;
    for (final row in decoded.rows) {
      if (row.length > maxCols) {
        maxCols = row.length;
      }
    }
    return maxCols;
  }

  String _columnPreviewLabel(int colIndex) {
    final decoded = _decoded;
    final mapping = _mapping;
    if (decoded == null || decoded.rows.isEmpty) {
      return '第 ${colIndex + 1} 列';
    }
    final firstRow = decoded.rows.first;
    final raw = colIndex < firstRow.length ? firstRow[colIndex].trim() : '';
    final singleLine = raw.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final clipped = singleLine.length > 14
        ? '${singleLine.substring(0, 14)}...'
        : singleLine;
    if (clipped.isEmpty) {
      return '第 ${colIndex + 1} 列';
    }
    final prefix = (mapping?.hasHeader ?? true) ? '表头' : '示例';
    return '第 ${colIndex + 1} 列（$prefix：$clipped）';
  }

  static String _roleTitle(CsvFieldRole role) {
    return switch (role) {
      CsvFieldRole.front => '正面（front，必填）',
      CsvFieldRole.back => '背面（back，必填）',
      CsvFieldRole.tags => '标签（tags）',
      CsvFieldRole.deckName => '卡组名称（deck）',
      CsvFieldRole.deckId => '卡组 ID（deck_id）',
      CsvFieldRole.cardId => '卡片 ID（card_id）',
      CsvFieldRole.ignore => '忽略',
    };
  }

  static String _categoryLabel(CsvImportCategory category) {
    return switch (category) {
      CsvImportCategory.newCard => '新增',
      CsvImportCategory.identicalSkip => '相同跳过',
      CsvImportCategory.updateConflict => '同 ID 冲突',
      CsvImportCategory.duplicateFrontSuspect => '疑似重复',
      CsvImportCategory.inFileDuplicateIdError => '文件内同 ID 矛盾',
      CsvImportCategory.validationError => '字段校验错误',
    };
  }

  static StatBadgeTone _categoryTone(CsvImportCategory category) {
    return switch (category) {
      CsvImportCategory.newCard => StatBadgeTone.success,
      CsvImportCategory.identicalSkip => StatBadgeTone.neutral,
      CsvImportCategory.updateConflict => StatBadgeTone.warning,
      CsvImportCategory.duplicateFrontSuspect => StatBadgeTone.warning,
      CsvImportCategory.inFileDuplicateIdError => StatBadgeTone.error,
      CsvImportCategory.validationError => StatBadgeTone.error,
    };
  }

  String _encodingStatusText() {
    final decoded = _decoded;
    if (decoded == null) {
      return switch (_encodingMode) {
        CsvEncodingMode.auto => '自动识别',
        CsvEncodingMode.utf8 => '强制 UTF-8',
        CsvEncodingMode.gbk => '强制 GBK',
      };
    }
    if (decoded.fellBackToGbk) {
      return '已按 GBK 编码读取（UTF-8 回退）';
    }
    if (decoded.usedEncoding == CsvEncoding.utf8) {
      return decoded.hadUtf8Bom ? '当前识别：UTF-8（含 BOM）' : '当前识别：UTF-8';
    }
    return '当前识别：GBK';
  }

  String _targetDeckSubtitle(CsvImportPlan? plan) {
    final choice = _targetDeck;
    if (choice != null) {
      if (choice.createIfMissing &&
          (choice.deckId == null || choice.deckId!.isEmpty)) {
        return '将新建卡组：${choice.deckName}（确认导入时一并创建）';
      }
      return '已选卡组：${choice.deckName}';
    }
    if (plan != null && !plan.hasMissingTargetDeck) {
      return '按 CSV 列内卡组信息自动匹配或新建';
    }
    return '未选择（无卡组列记录需先指定目标卡组）';
  }

  String? _blockingReasonText(CsvImportPlan plan) {
    if (plan.items.isEmpty) {
      return '当前文件未解析出有效数据行，请检查表头开关或重新选择文件。';
    }
    if (plan.hasUnresolvedSameNameDeckConflict) {
      return '存在同名但不同 deck_id 的卡组冲突，请先在上方逐项确认归属方式。';
    }
    if (plan.hasMissingTargetDeck) {
      return '存在未指定目标卡组的卡片记录，请点击「默认目标卡组」选择或新建卡组。';
    }
    if (plan.totalErrorCount > 0 && !plan.skipErrorItems) {
      return '检测到 ${plan.totalErrorCount} 条错误记录，请先修正文件重选或显式开启「跳过错误记录仅导入有效项」。';
    }
    if (!plan.items.any((e) => !e.isError)) {
      return '全部记录均为错误项，无可导入的有效卡片。';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final canPopInner = isSheetPage(context) && Navigator.of(context).canPop();
    final commitResult = _commitResult;
    final plan = _plan;
    final canCommitNow =
        commitResult == null &&
        plan != null &&
        plan.canCommit &&
        !_committing &&
        _decodeError == null;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 680),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _loadingNotifier,
          loading: _loadingNotifier,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('csv_preview_close_button'),
                tooltip: canPopInner
                    ? UiLocalizations.of(barContext).back
                    : UiLocalizations.of(barContext).close,
                onPressed: () {
                  if (canPopInner) {
                    Navigator.of(barContext).pop(commitResult);
                  } else {
                    barContext.safeNestedPop<CsvImportCommitResult>(
                      commitResult,
                    );
                  }
                },
                icon: GlyphIcon(
                  canPopInner
                      ? Glyphs.backFor(Theme.of(barContext).platform)
                      : Glyphs.close,
                ),
              ),
            ),
            title: Text(commitResult != null ? 'CSV 导入完成' : 'CSV 导入预览'),
            actions: commitResult != null
                ? const <Widget>[]
                : genActions(
                    <Widget>[
                      FilledButton(
                        key: const ValueKey<String>(
                          'csv_confirm_import_button',
                        ),
                        onPressed: canCommitNow
                            ? () => unawaited(_handleCommitImport())
                            : null,
                        child: Text(_committing ? '正在导入...' : '确认导入'),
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

            if (commitResult != null) {
              return _buildCommitSuccessBody(
                bodyContext,
                commitResult,
                topPadding: topPadding,
                bottomPadding: bottomPadding,
              );
            }

            return SingleChildScrollView(
              key: const ValueKey<String>('csv_preview_scroll_view'),
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: <Widget>[
                      _buildFileAndEncodingCard(bodyContext),
                      _buildExcelRiskWarningCard(bodyContext),
                      if (_decodeError != null)
                        _buildDecodeErrorCard(bodyContext, _decodeError!)
                      else if (_analysisError != null && plan == null)
                        _buildGenericErrorCard(bodyContext, _analysisError!)
                      else if (plan == null)
                        _buildLoadingCard(bodyContext)
                      else ...<Widget>[
                        if (_commitError != null)
                          _buildGenericErrorCard(bodyContext, _commitError!),
                        _buildMappingCard(bodyContext),
                        _buildTargetDeckCard(bodyContext, plan),
                        if (plan.sameNameDeckConflicts.isNotEmpty)
                          _buildSameNameConflictsCard(bodyContext, plan),
                        _buildCategoryStatsCard(bodyContext, plan),
                        _buildConflictPoliciesCard(bodyContext, plan),
                        if (plan.totalErrorCount > 0)
                          _buildErrorSummaryCard(bodyContext, plan),
                        if (_blockingReasonText(plan) case final String reason)
                          _buildBlockingReasonBanner(bodyContext, reason),
                        ..._buildFilteredItemCards(bodyContext, plan),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFileAndEncodingCard(BuildContext context) {
    final decoded = _decoded;
    final tone = decoded?.fellBackToGbk == true
        ? StatBadgeTone.warning
        : StatBadgeTone.primary;

    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: <Widget>[
          Row(
            spacing: 8,
            children: <Widget>[
              const GlyphIcon(AppGlyphs.importCsv, size: 20),
              Expanded(
                child: Text(
                  _fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.listTitleStyle,
                ),
              ),
              StatBadge(
                key: const ValueKey<String>('csv_detected_encoding_badge'),
                label: _encodingStatusText(),
                tone: tone,
              ),
            ],
          ),
          SegmentedControl<CsvEncodingMode>(
            key: const ValueKey<String>('csv_encoding_mode_control'),
            segments: const <(CsvEncodingMode, String)>[
              (CsvEncodingMode.auto, '自动识别'),
              (CsvEncodingMode.utf8, '强制 UTF-8'),
              (CsvEncodingMode.gbk, '强制 GBK'),
            ],
            value: _encodingMode,
            onChanged: _handleChangeEncodingMode,
          ),
          if (widget.onPickAnotherFile != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey<String>('csv_repick_file_button'),
                onPressed: () => unawaited(_handleRepickFile()),
                child: const Text('重新选择文件'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildExcelRiskWarningCard(BuildContext context) {
    final scheme = context.colorScheme;
    return Card(
      key: const ValueKey<String>('csv_excel_risk_banner'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: <Widget>[
          GlyphIcon(AppGlyphs.info, size: 20, color: scheme.warning),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: <Widget>[
                Text(
                  'Excel 编辑与编码风险提示',
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurface),
                ),
                Text(
                  '使用 Excel 直接打开并保存 CSV 可能会吞掉 0012 等前导零文本、改变 UTF-8/GBK 编码或换行格式。建议用文本编辑器修改，或在表格软件中以「文本」列格式导入后再编辑；打开来源不明的 CSV 请留意公式执行风险。',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDecodeErrorCard(BuildContext context, CsvFormatException err) {
    final scheme = context.colorScheme;
    return Card(
      key: const ValueKey<String>('csv_decode_error_card'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: <Widget>[
          StatBadge(
            label: err.isEncodingError ? '编码解析错误' : 'CSV 语法错误',
            tone: StatBadgeTone.error,
          ),
          Text(
            '物理第 ${err.lineNumber} 行（记录 #${err.recordIndex}）：${err.message}',
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: scheme.error),
          ),
          Text(
            '请尝试在上方切换 UTF-8 / GBK 编码，或修正 CSV 文件中的引号与编码后重新选择文件。',
            style: context.listSubtitleStyle,
          ),
        ],
      ),
    );
  }

  Widget _buildGenericErrorCard(BuildContext context, String message) {
    final scheme = context.colorScheme;
    return Card(
      key: const ValueKey<String>('csv_commit_or_analysis_error_card'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Text(
        message,
        style: AppTextStyle.subheadline
            .of(context, emphasized: true)
            .copyWith(color: scheme.error),
      ),
    );
  }

  Widget _buildLoadingCard(BuildContext context) {
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      child: Center(
        child: Text('正在分析 CSV 记录与冲突状态...', style: context.listSubtitleStyle),
      ),
    );
  }

  Widget _buildMappingCard(BuildContext context) {
    final mapping = _mapping!;
    final colCount = _detectedColumnCount;

    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text('首行是表头', style: context.listTitleStyle),
                    Text(
                      mapping.hasHeader
                          ? '第 1 行作为列名解析，不计入导入卡片数据'
                          : '无表头模式：第 1 行起即作为闪卡数据导入',
                      style: context.listSubtitleStyle,
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey<String>('csv_has_header_switch'),
                value: mapping.hasHeader,
                onChanged: _handleToggleHasHeader,
              ),
            ],
          ),
          const Divider(),
          Text('6 角色列索引映射（点击角色切换绑定列）', style: context.listTitleStyle),
          for (final role in _kConfigurableRoles)
            _buildRoleMappingRow(
              context,
              role: role,
              mappedColumn: mapping.indexOfRole(role),
              columnCount: colCount,
            ),
        ],
      ),
    );
  }

  Widget _buildRoleMappingRow(
    BuildContext context, {
    required CsvFieldRole role,
    required int? mappedColumn,
    required int columnCount,
  }) {
    final isExpanded = _expandedRole == role;
    final isRequired = role == CsvFieldRole.front || role == CsvFieldRole.back;
    final badgeTone = mappedColumn != null
        ? StatBadgeTone.primary
        : (isRequired ? StatBadgeTone.error : StatBadgeTone.neutral);
    final badgeText = mappedColumn != null
        ? _columnPreviewLabel(mappedColumn)
        : (isRequired ? '未映射（必填）' : '不映射');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        Card(
          key: ValueKey<String>('csv_role_row_${role.name}'),
          radius: AppCorner.md,
          isSelected: isExpanded,
          onPressed: () {
            setState(() {
              _expandedRole = isExpanded ? null : role;
            });
          },
          child: ListRow(
            title: Text(_roleTitle(role)),
            trailing: StatBadge(label: badgeText, tone: badgeTone),
          ),
        ),
        if (isExpanded)
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 8, bottom: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Chip(
                  key: ValueKey<String>('csv_role_${role.name}_col_none'),
                  label: '不映射',
                  selected: mappedColumn == null,
                  onPressed: () => _handleAssignRoleToColumn(role, null),
                ),
                for (var col = 0; col < columnCount; col++)
                  Chip(
                    key: ValueKey<String>('csv_role_${role.name}_col_$col'),
                    label: _columnPreviewLabel(col),
                    selected: mappedColumn == col,
                    onPressed: () => _handleAssignRoleToColumn(role, col),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTargetDeckCard(BuildContext context, CsvImportPlan plan) {
    final missing = plan.hasMissingTargetDeck;
    return Card(
      key: const ValueKey<String>('csv_target_deck_tile'),
      radius: AppCorner.lg,
      onPressed: () => unawaited(_handleOpenTargetDeckPicker(context)),
      child: ListRow(
        leading: const GlyphIcon(AppGlyphs.folder),
        title: const Text('默认目标卡组（选择已有或内嵌新建）'),
        subtitle: Text(_targetDeckSubtitle(plan)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: <Widget>[
            if (missing)
              const StatBadge(label: '需指定', tone: StatBadgeTone.error),
            const GlyphIcon(Glyphs.chevronForward, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildSameNameConflictsCard(BuildContext context, CsvImportPlan plan) {
    final scheme = context.colorScheme;
    return Card(
      key: const ValueKey<String>('csv_same_name_conflicts_section'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: <Widget>[
          Row(
            spacing: 8,
            children: <Widget>[
              const StatBadge(label: '需确认归属', tone: StatBadgeTone.warning),
              Expanded(
                child: Text(
                  '检测到同名但不同 deck_id 的卡组',
                  style: context.listTitleStyle,
                ),
              ),
            ],
          ),
          for (final conflict in plan.sameNameDeckConflicts.values)
            Container(
              key: ValueKey<String>(
                'csv_same_name_conflict_${conflict.fileDeckId}',
              ),
              padding: const EdgeInsets.all(12),
              decoration: ShapeDecoration(
                color: context.raisedSurfaceLevel.colorOf(scheme),
                shape: AppShape.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: <Widget>[
                  Text(
                    '卡组「${conflict.deckName}」：文件 ID (${conflict.fileDeckId}) 与本地同名卡组 ID (${conflict.localDeckId}) 不一致',
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      Chip(
                        key: ValueKey<String>(
                          'csv_same_name_merge_${conflict.fileDeckId}',
                        ),
                        label: '合并入本地同名卡组',
                        selected:
                            conflict.resolution ==
                            SameNameDeckResolution.mergeIntoLocalDeck,
                        onPressed: () => _handleSameNameResolution(
                          conflict.fileDeckId,
                          SameNameDeckResolution.mergeIntoLocalDeck,
                        ),
                      ),
                      Chip(
                        key: ValueKey<String>(
                          'csv_same_name_separate_${conflict.fileDeckId}',
                        ),
                        label: '按文件 ID 新建独立卡组',
                        selected:
                            conflict.resolution ==
                            SameNameDeckResolution.createSeparateWithFileId,
                        onPressed: () => _handleSameNameResolution(
                          conflict.fileDeckId,
                          SameNameDeckResolution.createSeparateWithFileId,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCategoryStatsCard(BuildContext context, CsvImportPlan plan) {
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: <Widget>[
          Text('6 类导入分类统计与筛选', style: context.listTitleStyle),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              Chip(
                key: const ValueKey<String>('csv_filter_all'),
                label: '全部 ${plan.items.length}',
                selected: _categoryFilter == null,
                onPressed: () {
                  setState(() {
                    _categoryFilter = null;
                  });
                },
              ),
              for (final category in CsvImportCategory.values)
                Chip(
                  key: ValueKey<String>('csv_filter_${category.name}'),
                  label:
                      '${_categoryLabel(category)} ${plan.countByCategory(category)}',
                  selected: _categoryFilter == category,
                  onPressed: () {
                    setState(() {
                      _categoryFilter = _categoryFilter == category
                          ? null
                          : category;
                    });
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConflictPoliciesCard(BuildContext context, CsvImportPlan plan) {
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: <Widget>[
          Text(
            '同 ID 内容冲突批量策略（共 ${plan.updateConflictCount} 条）',
            style: context.listTitleStyle,
          ),
          SegmentedControl<ConflictResolution>(
            key: const ValueKey<String>('csv_batch_conflict_control'),
            segments: const <(ConflictResolution, String)>[
              (ConflictResolution.overwriteLocal, '覆盖本地'),
              (ConflictResolution.keepLocal, '保留本地'),
            ],
            value: _batchConflictResolution,
            onChanged: _handleBatchConflictResolution,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text('覆盖时同步移入 CSV 卡组', style: context.listTitleStyle),
                    Text(
                      '默认关闭以保留本地原卡组归属；无论是否移组均完整保留本地复习进度',
                      style: context.listSubtitleStyle,
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey<String>(
                  'csv_sync_deck_on_overwrite_switch',
                ),
                value: _syncDeckOnOverwrite,
                onChanged: _handleToggleSyncDeckOnOverwrite,
              ),
            ],
          ),
          const Divider(),
          Text(
            '无 ID 同题疑似重复批量策略（共 ${plan.duplicateSuspectCount} 条）',
            style: context.listTitleStyle,
          ),
          SegmentedControl<DuplicateSuspectResolution>(
            key: const ValueKey<String>('csv_batch_suspect_control'),
            segments: const <(DuplicateSuspectResolution, String)>[
              (DuplicateSuspectResolution.skip, '跳过疑似重复'),
              (DuplicateSuspectResolution.keepBoth, '保留两张'),
            ],
            value: _batchSuspectResolution,
            onChanged: _handleBatchSuspectResolution,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorSummaryCard(BuildContext context, CsvImportPlan plan) {
    final scheme = context.colorScheme;
    final errorItems = plan.items.where((e) => e.isError).toList();

    return Card(
      key: const ValueKey<String>('csv_error_summary_card'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: <Widget>[
          Row(
            spacing: 8,
            children: <Widget>[
              StatBadge(
                label: '错误项 ${errorItems.length}',
                tone: StatBadgeTone.error,
              ),
              Expanded(
                child: Text('错误行物理行号定位列表', style: context.listTitleStyle),
              ),
            ],
          ),
          for (final errItem in errorItems)
            Text(
              _formatErrorItemSummary(errItem),
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.error, height: 1.4),
            ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text('跳过错误记录仅导入有效项', style: context.listTitleStyle),
                    Text(
                      '显式确认后将忽略上述错误行，仅在单事务内提交其余有效记录',
                      style: context.listSubtitleStyle,
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey<String>('csv_skip_error_items_switch'),
                value: _skipErrorItems,
                onChanged: _handleToggleSkipErrorItems,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatErrorItemSummary(CsvImportItem item) {
    final partnerNote = item.conflictPartnerLineNumbers.isNotEmpty
        ? '（与物理第 ${item.conflictPartnerLineNumbers.join("、")} 行矛盾）'
        : '';
    final reason = item.errorMessage ?? _categoryLabel(item.category);
    return '物理第 ${item.lineNumber} 行 · 记录 #${item.recordIndex}$partnerNote：$reason';
  }

  Widget _buildBlockingReasonBanner(BuildContext context, String reason) {
    final scheme = context.colorScheme;
    return Card(
      key: const ValueKey<String>('csv_blocking_reason_card'),
      inert: true,
      radius: AppCorner.md,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Text(
        reason,
        style: AppTextStyle.footnote
            .of(context, emphasized: true)
            .copyWith(color: scheme.warning),
      ),
    );
  }

  List<Widget> _buildFilteredItemCards(
    BuildContext context,
    CsvImportPlan plan,
  ) {
    final filter = _categoryFilter;
    final filtered = filter == null
        ? plan.items
        : plan.items.where((e) => e.category == filter).toList(growable: false);

    if (filtered.isEmpty) {
      return <Widget>[
        const EmptyStateCard(
          maxWidth: double.infinity,
          glyph: AppGlyphs.document,
          title: '当前分类下无记录',
          description: '可点击上方统计筛选切换查看其他类别记录。',
        ),
      ];
    }

    return <Widget>[
      for (final item in filtered) _buildSingleItemCard(context, plan, item),
    ];
  }

  Widget _buildSingleItemCard(
    BuildContext context,
    CsvImportPlan plan,
    CsvImportItem item,
  ) {
    final scheme = context.colorScheme;
    final hasDiff =
        item.localCard != null &&
        (item.category == CsvImportCategory.updateConflict ||
            item.category == CsvImportCategory.duplicateFrontSuspect);
    final isDiffExpanded = _expandedDiffRecords.contains(item.recordIndex);
    final targetDeckLabel =
        (item.resolvedDeckName != null &&
            item.resolvedDeckName!.trim().isNotEmpty)
        ? item.resolvedDeckName!
        : (item.resolvedDeckId ?? '未指定目标卡组');

    return Card(
      key: ValueKey<String>('csv_item_card_${item.recordIndex}'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: <Widget>[
          Row(
            spacing: 8,
            children: <Widget>[
              StatBadge(
                label: _categoryLabel(item.category),
                tone: _categoryTone(item.category),
              ),
              Text(
                '记录 #${item.recordIndex} · 第 ${item.lineNumber} 行',
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  '目标：$targetDeckLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.listCaptionStyle,
                ),
              ),
            ],
          ),
          Text(
            '正面：${item.front}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: context.listTitleStyle,
          ),
          Text(
            '背面：${item.back}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: context.listSubtitleStyle,
          ),
          if (item.tags.isNotEmpty)
            Text(
              '标签：${item.tags.join(" / ")}',
              style: context.listCaptionStyle,
            ),
          if (item.crossDeckConflict)
            Text(
              plan.syncDeckOnOverwrite
                  ? '跨卡组冲突：覆盖时将移入 CSV 指定卡组'
                  : '跨卡组保护：覆盖时仅更新内容，保留本地原卡组归属',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.warning),
            ),
          if (item.errorMessage != null)
            Text(
              _formatErrorItemSummary(item),
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(color: scheme.error),
            ),
          if (item.category == CsvImportCategory.updateConflict)
            _buildItemConflictControls(context, plan, item, hasDiff, isDiffExpanded),
          if (item.category == CsvImportCategory.duplicateFrontSuspect)
            _buildItemSuspectControls(context, plan, item, hasDiff, isDiffExpanded),
          if (hasDiff && isDiffExpanded)
            _buildItemDiffComparison(context, item),
        ],
      ),
    );
  }

  Widget _buildItemConflictControls(
    BuildContext context,
    CsvImportPlan plan,
    CsvImportItem item,
    bool hasDiff,
    bool isDiffExpanded,
  ) {
    final effective = item.effectiveConflictResolution(
      plan.batchConflictResolution,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Chip(
          key: ValueKey<String>(
            'csv_item_conflict_overwrite_${item.recordIndex}',
          ),
          label: '本行覆盖本地',
          selected: effective == ConflictResolution.overwriteLocal,
          onPressed: () => _handleItemConflictOverride(
            item.recordIndex,
            ConflictResolution.overwriteLocal,
          ),
        ),
        Chip(
          key: ValueKey<String>('csv_item_conflict_keep_${item.recordIndex}'),
          label: '本行保留本地',
          selected: effective == ConflictResolution.keepLocal,
          onPressed: () => _handleItemConflictOverride(
            item.recordIndex,
            ConflictResolution.keepLocal,
          ),
        ),
        if (hasDiff)
          TextButton(
            key: ValueKey<String>('csv_item_diff_toggle_${item.recordIndex}'),
            onPressed: () {
              setState(() {
                if (!_expandedDiffRecords.remove(item.recordIndex)) {
                  _expandedDiffRecords.add(item.recordIndex);
                }
              });
            },
            child: Text(isDiffExpanded ? '收起差异对比' : '展开差异对比'),
          ),
      ],
    );
  }

  Widget _buildItemSuspectControls(
    BuildContext context,
    CsvImportPlan plan,
    CsvImportItem item,
    bool hasDiff,
    bool isDiffExpanded,
  ) {
    final effective = item.effectiveSuspectResolution(
      plan.batchSuspectResolution,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Chip(
          key: ValueKey<String>('csv_item_suspect_skip_${item.recordIndex}'),
          label: '本行跳过',
          selected: effective == DuplicateSuspectResolution.skip,
          onPressed: () => _handleItemSuspectOverride(
            item.recordIndex,
            DuplicateSuspectResolution.skip,
          ),
        ),
        Chip(
          key: ValueKey<String>('csv_item_suspect_keep_${item.recordIndex}'),
          label: '本行保留两张',
          selected: effective == DuplicateSuspectResolution.keepBoth,
          onPressed: () => _handleItemSuspectOverride(
            item.recordIndex,
            DuplicateSuspectResolution.keepBoth,
          ),
        ),
        if (hasDiff)
          TextButton(
            key: ValueKey<String>('csv_item_diff_toggle_${item.recordIndex}'),
            onPressed: () {
              setState(() {
                if (!_expandedDiffRecords.remove(item.recordIndex)) {
                  _expandedDiffRecords.add(item.recordIndex);
                }
              });
            },
            child: Text(isDiffExpanded ? '收起差异对比' : '展开差异对比'),
          ),
      ],
    );
  }

  Widget _buildItemDiffComparison(BuildContext context, CsvImportItem item) {
    final local = item.localCard!;
    final scheme = context.colorScheme;
    return Container(
      key: ValueKey<String>('csv_item_diff_panel_${item.recordIndex}'),
      padding: const EdgeInsets.all(12),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(scheme),
        shape: AppShape.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: <Widget>[
          Text(
            '本地版本',
            style: AppTextStyle.caption1.of(context, emphasized: true),
          ),
          Text('正面：${local.front}', style: context.listCaptionStyle),
          Text('背面：${local.back}', style: context.listCaptionStyle),
          Text(
            '标签：${local.tags.isEmpty ? "无" : local.tags.join(" / ")}',
            style: context.listCaptionStyle,
          ),
          const Divider(),
          Text(
            '文件版本',
            style: AppTextStyle.caption1.of(context, emphasized: true),
          ),
          Text('正面：${item.front}', style: context.listCaptionStyle),
          Text('背面：${item.back}', style: context.listCaptionStyle),
          Text(
            '标签：${item.tags.isEmpty ? "无" : item.tags.join(" / ")}',
            style: context.listCaptionStyle,
          ),
        ],
      ),
    );
  }

  Widget _buildCommitSuccessBody(
    BuildContext context,
    CsvImportCommitResult result, {
    required double topPadding,
    required double bottomPadding,
  }) {
    final primaryDeckId = result.primaryDeckId;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, topPadding + 12, 16, bottomPadding),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Card(
            key: const ValueKey<String>('csv_import_result_card'),
            inert: true,
            radius: AppCorner.lg,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: <Widget>[
                Row(
                  spacing: 10,
                  children: <Widget>[
                    const StatBadge(label: '已完成', tone: StatBadgeTone.success),
                    Expanded(
                      child: Text(
                        '单事务导入已成功提交',
                        style: AppTextStyle.title3.of(context),
                      ),
                    ),
                  ],
                ),
                Row(
                  spacing: 10,
                  children: <Widget>[
                    Expanded(
                      child: StatMetricTile(
                        label: '新增卡片',
                        value: '${result.insertedCount} 张',
                        tone: StatBadgeTone.success,
                      ),
                    ),
                    Expanded(
                      child: StatMetricTile(
                        label: '覆盖更新',
                        value: '${result.updatedCount} 张',
                        tone: StatBadgeTone.primary,
                      ),
                    ),
                    Expanded(
                      child: StatMetricTile(
                        label: '跳过记录',
                        value: '${result.skippedCount} 条',
                        tone: StatBadgeTone.neutral,
                      ),
                    ),
                  ],
                ),
                if (result.createdDeckIds.isNotEmpty)
                  Text(
                    '本次同步新建卡组 ${result.createdDeckIds.length} 个，本地既有卡片复习进度均保持不变。',
                    style: context.listSubtitleStyle,
                  ),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.end,
                  children: <Widget>[
                    TextButton(
                      key: const ValueKey<String>('csv_result_done_button'),
                      onPressed: () =>
                          context.safeNestedPop<CsvImportCommitResult>(result),
                      child: const Text('完成关闭'),
                    ),
                    if (primaryDeckId != null && primaryDeckId.isNotEmpty)
                      FilledButton.icon(
                        key: const ValueKey<String>('csv_start_review_button'),
                        onPressed: () => unawaited(_handleStartReview(context)),
                        icon: const GlyphIcon(AppGlyphs.play, size: 18),
                        label: const Text('一键开始复习'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nested child sheet page pushed via [pushNestedPage] inside the active
/// [NestedPagedSheet] to select an existing deck or specify a new deck name
/// without leaving [CsvImportPreviewSheet].
class CsvTargetDeckPickerSheetPage extends ConsumerStatefulWidget {
  const CsvTargetDeckPickerSheetPage({
    super.key,
    this.currentChoice,
  });

  final CsvTargetDeckChoice? currentChoice;

  @override
  ConsumerState<CsvTargetDeckPickerSheetPage> createState() =>
      _CsvTargetDeckPickerSheetPageState();
}

class _CsvTargetDeckPickerSheetPageState
    extends ConsumerState<CsvTargetDeckPickerSheetPage> {
  final ValueNotifier<bool> _loadingNotifier = ValueNotifier<bool>(true);
  final TextEditingController _newDeckController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  List<DeckSummary> _decks = const <DeckSummary>[];
  String _searchQuery = '';
  String? _loadError;

  @override
  void initState() {
    super.initState();
    final initial = widget.currentChoice;
    if (initial != null &&
        initial.createIfMissing &&
        (initial.deckId == null || initial.deckId!.isEmpty)) {
      _newDeckController.text = initial.deckName;
    }
    _newDeckController.addListener(_onNewNameChanged);
    unawaited(_loadDecks());
  }

  @override
  void dispose() {
    _newDeckController.removeListener(_onNewNameChanged);
    _loadingNotifier.dispose();
    _newDeckController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onNewNameChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadDecks() async {
    _loadingNotifier.value = true;
    try {
      final list = await ref.read(deckRepositoryProvider).listDeckSummaries();
      if (!mounted) {
        return;
      }
      setState(() {
        _decks = list;
        _loadError = null;
      });
    } on Object catch (err) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadError = '加载本地卡组失败：$err';
      });
    } finally {
      if (mounted) {
        _loadingNotifier.value = false;
      }
    }
  }

  void _handleConfirmNewDeck(BuildContext context) {
    final trimmed = _newDeckController.text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    Navigator.of(context).pop<CsvTargetDeckChoice>(
      CsvTargetDeckChoice(
        deckName: trimmed,
        createIfMissing: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final scheme = context.colorScheme;
    final trimmedNewName = _newDeckController.text.trim();
    final query = _searchQuery.trim().toLowerCase();
    final filteredDecks = query.isEmpty
        ? _decks
        : _decks
              .where((d) => d.name.toLowerCase().contains(query))
              .toList(growable: false);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 560),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _loadingNotifier,
          loading: _loadingNotifier,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
                key: const ValueKey<String>('csv_deck_picker_back_button'),
                tooltip: UiLocalizations.of(barContext).back,
                onPressed: () => Navigator.of(barContext).pop(),
                icon: GlyphIcon(Glyphs.backFor(Theme.of(barContext).platform)),
              ),
            ),
            title: const Text('选择或新建目标卡组'),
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
                children: <Widget>[
                  Card(
                    inert: true,
                    radius: AppCorner.lg,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: <Widget>[
                        Text(
                          '内嵌新建卡组（确认导入时随事务原子创建）',
                          style: bodyContext.listTitleStyle,
                        ),
                        TextField(
                          key: const ValueKey<String>(
                            'csv_create_deck_name_input',
                          ),
                          controller: _newDeckController,
                          maxLines: 1,
                          decoration: InputDecoration(
                            hintText: '输入新卡组名称...',
                            filled: true,
                            fillColor: bodyContext.raisedSurfaceLevel.colorOf(
                              scheme,
                            ),
                          ),
                          onSubmitted: (_) => _handleConfirmNewDeck(bodyContext),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            key: const ValueKey<String>(
                              'csv_create_deck_confirm_button',
                            ),
                            onPressed: trimmedNewName.isEmpty
                                ? null
                                : () => _handleConfirmNewDeck(bodyContext),
                            icon: const GlyphIcon(AppGlyphs.add, size: 18),
                            label: const Text('使用该新卡组'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_decks.length > 3)
                    SearchField(
                      key: const ValueKey<String>('csv_deck_picker_search'),
                      controller: _searchController,
                      fill: bodyContext.raisedSurfaceLevel.colorOf(scheme),
                      hintText: '搜索已有卡组...',
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value;
                        });
                      },
                    ),
                  Text('选择本地已有卡组', style: bodyContext.listTitleStyle),
                  if (_loadError != null)
                    Text(
                      _loadError!,
                      style: AppTextStyle.footnote
                          .of(bodyContext)
                          .copyWith(color: scheme.error),
                    )
                  else if (filteredDecks.isEmpty)
                    const EmptyStateCard(
                      maxWidth: double.infinity,
                      glyph: AppGlyphs.folder,
                      title: '暂无可选本地卡组',
                      description: '可在上方输入框直接填写新卡组名称并选中。',
                    )
                  else
                    for (final deck in filteredDecks)
                      Card(
                        key: ValueKey<String>('csv_pick_deck_${deck.id}'),
                        radius: AppCorner.lg,
                        isSelected: widget.currentChoice?.deckId == deck.id,
                        onPressed: () {
                          Navigator.of(bodyContext).pop<CsvTargetDeckChoice>(
                            CsvTargetDeckChoice(
                              deckId: deck.id,
                              deckName: deck.name,
                            ),
                          );
                        },
                        child: ListRow(
                          leading: const GlyphIcon(AppGlyphs.folder),
                          title: Text(deck.name),
                          subtitle: Text('共 ${deck.totalCards} 张卡片'),
                          trailing: widget.currentChoice?.deckId == deck.id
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
