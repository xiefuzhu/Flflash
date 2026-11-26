import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/theme_controller.dart';
import '../../core/contracts/contracts.dart';
import '../../core/models/constants.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';

/// Application settings view with Appearance controls, slot builders for
/// Review (WP9) and AI Quiz (WP11), CSV exchange entry, and offline open-source
/// license compliance reader.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final ValueNotifier<bool> _idleLoading = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _idleLoading.dispose();
    super.dispose();
  }

  Future<void> _handleOpenCsvImport(BuildContext context) async {
    final banner = BannerHost.maybeOf(context);
    try {
      final launcher = ref.read(appFeatureLauncherProvider);
      await launcher.openCsvImportFlow(context);
    } on UnimplementedError {
      banner?.show(
        'CSV 导入导出流程将在集成阶段接入当前入口。',
        level: BannerLevel.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(themeControllerProvider);
    final themeNotifier = ref.read(themeControllerProvider.notifier);
    final reviewSectionBuilder = ref.watch(reviewSettingsSectionBuilderProvider);
    final aiSectionBuilder = ref.watch(aiSettingsSectionBuilderProvider);
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: isCompact,
        listenable: _idleLoading,
        loading: _idleLoading,
        builder: (barContext) => const AppBar(
          title: Text('设置'),
        ),
      ),
      body: Builder(
        builder: (bodyContext) {
          final scheme = bodyContext.colorScheme;
          final topPadding = bodyContext.sectionsTopPadding;
          final bottomPadding = bodyContext.bottomInset + 24;

          return SingleChildScrollView(
            key: const PageStorageKey<String>('settings_scroll_view'),
            padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. 外观分区
                    const ListHeader(
                      title: '外观与动效',
                      caption: '主题配色、明暗模式与液态玻璃渲染档位实时生效并自动保存',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          Card(
                            inert: true,
                            radius: AppCorner.lg,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [
                                Text(
                                  '主题模式',
                                  style: bodyContext.listTitleStyle,
                                ),
                                SegmentedControl<ThemeMode>(
                                  key: const ValueKey<String>(
                                    'settings_theme_mode_control',
                                  ),
                                  segments: const <(ThemeMode, String)>[
                                    (ThemeMode.system, '跟随系统'),
                                    (ThemeMode.light, '浅色'),
                                    (ThemeMode.dark, '深色'),
                                  ],
                                  value: themeState.themeMode,
                                  onChanged: (mode) {
                                    unawaited(themeNotifier.setThemeMode(mode));
                                  },
                                ),
                              ],
                            ),
                          ),
                          Card(
                            inert: true,
                            radius: AppCorner.lg,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '主题种子色',
                                      style: bodyContext.listTitleStyle,
                                    ),
                                    MetaChip(label: themeState.seedColor.hex),
                                  ],
                                ),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final preset in kPresetSeedColors)
                                      _SeedColorSwatch(
                                        key: ValueKey<String>(
                                          'seed_swatch_${preset.hex}',
                                        ),
                                        color: preset,
                                        selected:
                                            preset.toARGB32() ==
                                            themeState.seedColor.toARGB32(),
                                        onTap: () {
                                          unawaited(
                                            themeNotifier.setSeedColor(preset),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Card(
                            inert: true,
                            radius: AppCorner.lg,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '液态玻璃材质',
                                      style: bodyContext.listTitleStyle,
                                    ),
                                    if (disableAnimations)
                                      const StatBadge(
                                        label: '系统减少动画已启用',
                                        tone: StatBadgeTone.warning,
                                      ),
                                  ],
                                ),
                                SegmentedControl<LiquidGlassQuality?>(
                                  key: const ValueKey<String>(
                                    'settings_liquid_glass_control',
                                  ),
                                  segments: const <(
                                    LiquidGlassQuality?,
                                    String,
                                  )>[
                                    (null, '关闭'),
                                    (LiquidGlassQuality.standard, '标准'),
                                    (LiquidGlassQuality.ultra, '高质量'),
                                  ],
                                  value: themeState.liquidGlass,
                                  onChanged: (quality) {
                                    unawaited(
                                      themeNotifier.setLiquidGlass(quality),
                                    );
                                  },
                                ),
                                Text(
                                  '低性能设备或偏好纯色表面时可切换为关闭；系统开启减少动画时转场自动降级为瞬时切换。',
                                  style: bodyContext.listCaptionStyle,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 2. 复习分区插槽
                    const ListHeader(
                      title: '复习与排期',
                      caption: '每日凌晨 04:00 跨自然日结算，学习阶段当天需答对满 4 次毕业',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: reviewSectionBuilder != null
                          ? reviewSectionBuilder(bodyContext)
                          : Card(
                              inert: true,
                              radius: AppCorner.lg,
                              child: ListRow(
                                leading: const GlyphIcon(AppGlyphs.play),
                                title: const Text('每组每日新卡引入上限'),
                                subtitle: const Text(
                                  '默认每组每日最多引入 $kDefaultDailyNewCardsPerDeck 张新卡（复习模块接入后可在此调整 0–$kMaxDailyNewCardsPerDeck）',
                                ),
                                trailing: const StatBadge(
                                  label: '默认',
                                  count: kDefaultDailyNewCardsPerDeck,
                                  tone: StatBadgeTone.primary,
                                ),
                              ),
                            ),
                    ),

                    // 3. AI 测验分区插槽
                    const ListHeader(
                      title: 'AI 测验（可选联网功能）',
                      caption: '支持 OpenAI 兼容 /chat/completions 接口，卡片管理与复习始终离线可用',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: aiSectionBuilder != null
                          ? aiSectionBuilder(bodyContext)
                          : Card(
                              inert: true,
                              radius: AppCorner.lg,
                              child: ListRow(
                                leading: const GlyphIcon(AppGlyphs.quiz),
                                title: const Text('接口地址、模型与安全密钥'),
                                subtitle: const Text(
                                  '默认接口 $kDefaultAiBaseUrl，密钥存储于系统安全存储，测验结果独立于正式复习排期',
                                ),
                                trailing: const StatBadge(
                                  label: '待配置',
                                  tone: StatBadgeTone.neutral,
                                ),
                              ),
                            ),
                    ),

                    // 4. 数据交换分区入口
                    const ListHeader(
                      title: '数据交换（RFC 4180 CSV）',
                      caption: '标准 6 列 UTF-8 BOM 格式，支持跨设备导入预览、冲突合并与完整保留前导零',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Card(
                        radius: AppCorner.lg,
                        onPressed: () => unawaited(
                          _handleOpenCsvImport(bodyContext),
                        ),
                        child: const ListRow(
                          leading: GlyphIcon(AppGlyphs.importCsv),
                          title: Text('导入标准或双列 CSV 文件'),
                          subtitle: Text(
                            '建议在文本编辑器中直接编辑 CSV，避免表格软件将 0012 等前导零文本自动转为数值',
                          ),
                          trailing: GlyphIcon(Glyphs.chevronForward, size: 18),
                        ),
                      ),
                    ),

                    // 5. 关于与开源许可分区
                    const ListHeader(
                      title: '关于与开源许可',
                      caption: 'mc00Flash v1.0.0 · 遵循 GPL-3.0 开源协议',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Card(
                            inert: true,
                            radius: AppCorner.lg,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Row(
                                  spacing: 8,
                                  children: [
                                    GlyphIcon(
                                      AppGlyphs.info,
                                      size: 20,
                                      color: scheme.primary,
                                    ),
                                    Text(
                                      '本地数据存储与便携包说明',
                                      style: bodyContext.listTitleStyle,
                                    ),
                                  ],
                                ),
                                Text(
                                  '所有闪卡、复习进度与个性化配置均离线存储在本地设备。Windows 免安装便携包的数据目录同样位于当前系统用户的 %APPDATA% 应用数据目录下，替换或移动便携包程序文件夹不会影响已有卡库数据。',
                                  style: bodyContext.listSubtitleStyle,
                                ),
                              ],
                            ),
                          ),
                          Card(
                            key: const ValueKey<String>(
                              'settings_open_license_button',
                            ),
                            radius: AppCorner.lg,
                            onPressed: () {
                              unawaited(
                                showLicenseViewerSheet(
                                  bodyContext,
                                  title: 'GNU GPL v3.0 许可证（LICENSE）',
                                  assetPath: 'LICENSE',
                                ),
                              );
                            },
                            child: const ListRow(
                              leading: GlyphIcon(AppGlyphs.document),
                              title: Text('查看开源许可证（LICENSE）'),
                              subtitle: Text('GNU General Public License v3.0 全文离线阅读'),
                              trailing: GlyphIcon(
                                Glyphs.chevronForward,
                                size: 18,
                              ),
                            ),
                          ),
                          Card(
                            key: const ValueKey<String>(
                              'settings_open_notice_button',
                            ),
                            radius: AppCorner.lg,
                            onPressed: () {
                              unawaited(
                                showLicenseViewerSheet(
                                  bodyContext,
                                  title: '第三方组件归属声明（NOTICE）',
                                  assetPath: 'NOTICE',
                                ),
                              );
                            },
                            child: const ListRow(
                              leading: GlyphIcon(AppGlyphs.document),
                              title: Text('查看第三方归属声明（NOTICE）'),
                              subtitle: Text('prism_ui 与 FlClash 组件复用及版权声明'),
                              trailing: GlyphIcon(
                                Glyphs.chevronForward,
                                size: 18,
                              ),
                            ),
                          ),
                        ],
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

class _SeedColorSwatch extends StatelessWidget {
  const _SeedColorSwatch({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSwatch = ThemeData.estimateBrightnessForColor(color) ==
            Brightness.dark
        ? Colors.white
        : Colors.black;

    return Semantics(
      button: true,
      selected: selected,
      label: '主题色 ${color.hex}',
      child: PressSurface(
        fill: color,
        shape: AppShape.full,
        ringStandsOff: true,
        selected: selected,
        onPressed: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: selected
              ? Center(
                  child: GlyphIcon(
                    Glyphs.check,
                    size: 18,
                    color: onSwatch,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
