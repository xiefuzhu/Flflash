import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';
import 'ai_settings_controller.dart';
import 'openai_compatible_client.dart';

/// Settings section widget for configuring OpenAI-compatible AI quiz endpoints.
///
/// Mounted into `SettingsPage` via [aiSettingsSectionBuilderProvider].
class AiSettingsSection extends ConsumerStatefulWidget {
  const AiSettingsSection({super.key});

  @override
  ConsumerState<AiSettingsSection> createState() => _AiSettingsSectionState();
}

class _AiSettingsSectionState extends ConsumerState<AiSettingsSection> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  late final TextEditingController _apiKeyController;

  AiSettings _storedSettings = const AiSettings();
  bool _hydratedInitialValues = false;
  bool _userEditedFields = false;
  bool _obscureApiKey = true;
  bool _isSaving = false;
  bool _isTesting = false;
  AiCancellationToken? _testCancelToken;

  String? _inlineMessage;
  BannerLevel _inlineLevel = BannerLevel.info;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(text: kDefaultAiBaseUrl);
    _modelController = TextEditingController();
    _apiKeyController = TextEditingController();
    unawaited(_loadInitialSettings());
  }

  @override
  void dispose() {
    _testCancelToken?.cancel();
    _baseUrlController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialSettings() async {
    try {
      final loaded = await ref.read(aiSettingsStoreProvider).loadSettings();
      if (!mounted) {
        return;
      }
      setState(() {
        _storedSettings = loaded;
        if (!_userEditedFields) {
          _baseUrlController.text = loaded.baseUrl;
          _modelController.text = loaded.model;
        }
        _hydratedInitialValues = true;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _hydratedInitialValues = true;
      });
    }
  }

  void _syncFromWatchedSettings(AiSettings next) {
    _storedSettings = next;
    if (!_hydratedInitialValues && !_userEditedFields) {
      _baseUrlController.text = next.baseUrl;
      _modelController.text = next.model;
      _hydratedInitialValues = true;
    }
  }

  bool _isDraftInsecureRemoteHttp(String rawBaseUrl) {
    final draft = AiSettings(baseUrl: rawBaseUrl);
    if (draft.isInsecureRemoteHttp) {
      return true;
    }
    final trimmed = rawBaseUrl.trim();
    if (!trimmed.toLowerCase().startsWith('http://')) {
      return false;
    }
    final rest = trimmed.substring('http://'.length).trim();
    if (rest.isEmpty) {
      return false;
    }
    final authority = rest.split('/').first.trim().toLowerCase();
    if (authority.isEmpty) {
      return false;
    }
    String hostPart = authority;
    if (hostPart.startsWith('[')) {
      final closeBracket = hostPart.indexOf(']');
      if (closeBracket != -1) {
        hostPart = hostPart.substring(0, closeBracket + 1);
      }
    } else {
      final colonIndex = hostPart.indexOf(':');
      if (colonIndex != -1) {
        hostPart = hostPart.substring(0, colonIndex);
      }
    }
    return hostPart.isNotEmpty &&
        hostPart != 'localhost' &&
        hostPart != '127.0.0.1' &&
        hostPart != '::1' &&
        hostPart != '[::1]';
  }

  void _presentFeedback(
    BuildContext context,
    String message, {
    required BannerLevel level,
  }) {
    BannerHost.maybeOf(context)?.show(message, level: level);
    if (mounted) {
      setState(() {
        _inlineMessage = message;
        _inlineLevel = level;
      });
    }
  }

  Future<String> _sanitizeMessage(
    String rawMessage, {
    String? draftApiKey,
  }) async {
    var sanitized = OpenAiCompatibleClient.redactSecret(
      rawMessage,
      draftApiKey,
    );
    try {
      final storedKey = await ref.read(aiSettingsStoreProvider).readApiKey();
      sanitized = OpenAiCompatibleClient.redactSecret(sanitized, storedKey);
    } on Object {
      // Ignore read errors while scrubbing message text.
    }
    return sanitized;
  }

  Future<void> _handleSaveSettings(BuildContext context) async {
    if (_isSaving) {
      return;
    }
    final baseUrl = _baseUrlController.text.trim();
    final model = _modelController.text.trim();
    final draftKey = _apiKeyController.text.trim();
    final shouldUpdateKey = draftKey.isNotEmpty;

    setState(() {
      _isSaving = true;
    });

    try {
      final updated = await ref
          .read(aiSettingsControllerProvider.notifier)
          .saveSettings(
            baseUrl: baseUrl,
            model: model,
            apiKey: shouldUpdateKey ? draftKey : null,
            updateApiKey: shouldUpdateKey,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _storedSettings = updated;
        _userEditedFields = false;
        if (shouldUpdateKey) {
          _apiKeyController.clear();
          _obscureApiKey = true;
        }
      });

      if (context.mounted) {
        if (updated.isConfigured) {
          _presentFeedback(
            context,
            'AI 测验配置已保存',
            level: BannerLevel.success,
          );
        } else {
          _presentFeedback(
            context,
            '配置已保存；填写接口地址与模型名称后即可启用 AI 测验',
            level: BannerLevel.info,
          );
        }
      }
    } on Object {
      if (context.mounted) {
        _presentFeedback(
          context,
          '保存配置失败，请稍后重试',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _handleClearApiKey(BuildContext context) async {
    if (_isSaving) {
      return;
    }
    setState(() {
      _isSaving = true;
    });
    try {
      final updated = await ref
          .read(aiSettingsControllerProvider.notifier)
          .clearApiKey();
      if (!mounted) {
        return;
      }
      setState(() {
        _storedSettings = updated;
        _apiKeyController.clear();
        _obscureApiKey = true;
      });
      if (context.mounted) {
        _presentFeedback(
          context,
          '已清空已保存的 API 密钥',
          level: BannerLevel.info,
        );
      }
    } on Object {
      if (context.mounted) {
        _presentFeedback(
          context,
          '清空密钥失败，请稍后重试',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _handleResetPrivacyConsent(BuildContext context) async {
    try {
      final updated = await ref
          .read(aiSettingsControllerProvider.notifier)
          .setPrivacyConfirmed(false);
      if (!mounted) {
        return;
      }
      setState(() {
        _storedSettings = updated;
      });
      if (context.mounted) {
        _presentFeedback(
          context,
          '已重置外发隐私确认，下次出题前将重新提示',
          level: BannerLevel.info,
        );
      }
    } on Object {
      if (context.mounted) {
        _presentFeedback(
          context,
          '重置隐私确认状态失败',
          level: BannerLevel.error,
        );
      }
    }
  }

  Future<void> _handleTestConnection(BuildContext context) async {
    if (_isTesting) {
      return;
    }
    final draftBaseUrl = _baseUrlController.text.trim();
    final draftModel = _modelController.text.trim();
    final rawDraftKey = _apiKeyController.text.trim();
    final apiKeyOverride = rawDraftKey.isNotEmpty ? rawDraftKey : null;

    if (draftBaseUrl.isEmpty || draftModel.isEmpty) {
      _presentFeedback(
        context,
        '请先填写接口地址与模型名称后再测试连接',
        level: BannerLevel.warning,
      );
      return;
    }

    final token = AiCancellationToken();
    setState(() {
      _isTesting = true;
      _testCancelToken = token;
      _inlineMessage = '正在测试连接...';
      _inlineLevel = BannerLevel.info;
    });

    try {
      await ref.read(aiQuizServiceProvider).testConnection(
        baseUrlOverride: draftBaseUrl,
        modelOverride: draftModel,
        apiKeyOverride: apiKeyOverride,
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) {
        return;
      }
      if (context.mounted) {
        _presentFeedback(
          context,
          '连接测试成功，AI 服务响应正常',
          level: BannerLevel.success,
        );
      }
    } on AiQuizException catch (error) {
      if (!mounted) {
        return;
      }
      if (error.kind == AiQuizErrorKind.cancelled || token.isCancelled) {
        if (context.mounted) {
          _presentFeedback(
            context,
            '已取消连接测试',
            level: BannerLevel.info,
          );
        }
        return;
      }
      final safeMsg = await _sanitizeMessage(
        error.userMessage,
        draftApiKey: rawDraftKey,
      );
      if (mounted && context.mounted) {
        _presentFeedback(
          context,
          safeMsg,
          level: BannerLevel.error,
        );
      }
    } on Object {
      if (mounted && context.mounted) {
        _presentFeedback(
          context,
          '连接测试失败，请检查网络、接口地址与模型配置',
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted && identical(_testCancelToken, token)) {
        setState(() {
          _isTesting = false;
          _testCancelToken = null;
        });
      }
    }
  }

  void _handleCancelTest(BuildContext context) {
    final token = _testCancelToken;
    if (token == null) {
      return;
    }
    token.cancel();
    setState(() {
      _isTesting = false;
      _testCancelToken = null;
    });
    _presentFeedback(
      context,
      '已取消连接测试',
      level: BannerLevel.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final watchedAsync = ref.watch(aiSettingsStreamProvider);
    watchedAsync.whenData(_syncFromWatchedSettings);

    final scheme = context.colorScheme;
    final localizations = UiLocalizations.of(context);
    final draftSettings = AiSettings(
      baseUrl: _baseUrlController.text,
      model: _modelController.text,
      hasApiKey:
          _storedSettings.hasApiKey || _apiKeyController.text.trim().isNotEmpty,
      privacyConfirmed: _storedSettings.privacyConfirmed,
    );
    final showCleartextWarning = _isDraftInsecureRemoteHttp(
      _baseUrlController.text,
    );
    final canClearApiKey =
        !_isSaving &&
        (_storedSettings.hasApiKey || _apiKeyController.text.isNotEmpty);

    return Card(
      key: const ValueKey<String>('ai_settings_section_root'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      'OpenAI 兼容接口配置',
                      style: context.listTitleStyle,
                    ),
                    Text(
                      '填写接口地址与模型名称即视为已配置；本机 Ollama 等无鉴权服务可留空密钥',
                      style: context.listCaptionStyle,
                    ),
                  ],
                ),
              ),
              StatBadge(
                key: const ValueKey<String>('ai_settings_status_badge'),
                label: _storedSettings.isConfigured ? '已配置' : '待配置',
                tone: _storedSettings.isConfigured
                    ? StatBadgeTone.success
                    : StatBadgeTone.neutral,
              ),
            ],
          ),

          // 1. Base URL input
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text('接口地址（Base URL）', style: context.listTitleStyle),
              TextField(
                key: const ValueKey<String>('ai_settings_base_url_input'),
                controller: _baseUrlController,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  setState(() {
                    _userEditedFields = true;
                  });
                },
                decoration: InputDecoration(
                  hintText: kDefaultAiBaseUrl,
                  filled: true,
                  fillColor: context.raisedSurfaceLevel.colorOf(scheme),
                ),
              ),
              Text(
                '示例：https://api.openai.com/v1 或本机 http://localhost:11434/v1（请求将自动发送至 /chat/completions）',
                style: context.listCaptionStyle,
              ),
            ],
          ),

          // Non-loopback cleartext http:// warning banner
          if (showCleartextWarning)
            DecoratedBox(
              key: const ValueKey<String>('ai_settings_cleartext_http_warning'),
              decoration: ShapeDecoration(
                color: scheme.warningContainer,
                shape: AppShape.md,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: GlyphIcon(
                        AppGlyphs.info,
                        size: 18,
                        color: scheme.onWarningContainer,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '风险提示：当前接口地址使用非本机 http:// 明文传输，闪卡内容与密钥可能被网络窃听，仅建议在可信局域网使用。',
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: scheme.onWarningContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 2. Model name input
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('模型名称（Model）', style: context.listTitleStyle),
                  if (draftSettings.isConfigured &&
                      (draftSettings.baseUrl.trim() !=
                              _storedSettings.baseUrl.trim() ||
                          draftSettings.model.trim() !=
                              _storedSettings.model.trim() ||
                          _apiKeyController.text.trim().isNotEmpty))
                    const StatBadge(
                      label: '未保存更改',
                      tone: StatBadgeTone.warning,
                    ),
                ],
              ),
              TextField(
                key: const ValueKey<String>('ai_settings_model_input'),
                controller: _modelController,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  setState(() {
                    _userEditedFields = true;
                  });
                },
                decoration: InputDecoration(
                  hintText: '例如：gpt-4o-mini、deepseek-chat、qwen2.5:7b',
                  filled: true,
                  fillColor: context.raisedSurfaceLevel.colorOf(scheme),
                ),
              ),
            ],
          ),

          // 3. API Key input (obscured by default + visibility toggle + clear saved key)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('API 密钥（可选，安全存储）', style: context.listTitleStyle),
                  StatBadge(
                    label: _storedSettings.hasApiKey ? '已保存密钥' : '未保存密钥',
                    tone: _storedSettings.hasApiKey
                        ? StatBadgeTone.primary
                        : StatBadgeTone.neutral,
                  ),
                ],
              ),
              TextField(
                key: const ValueKey<String>('ai_settings_api_key_input'),
                controller: _apiKeyController,
                obscureText: _obscureApiKey,
                keyboardType: TextInputType.visiblePassword,
                autocorrect: false,
                enableSuggestions: false,
                maxLines: 1,
                onChanged: (_) {
                  setState(() {
                    _userEditedFields = true;
                  });
                },
                decoration: InputDecoration(
                  hintText: _storedSettings.hasApiKey
                      ? '已存密钥（留空保持不变，输入新值可覆盖）'
                      : '选填（本机无鉴权服务可留空）',
                  filled: true,
                  fillColor: context.raisedSurfaceLevel.colorOf(scheme),
                  suffixIcon: IconButton(
                    key: const ValueKey<String>(
                      'ai_settings_toggle_api_key_visibility',
                    ),
                    tooltip: _obscureApiKey
                        ? localizations.showPassword
                        : localizations.hidePassword,
                    onPressed: () {
                      setState(() {
                        _obscureApiKey = !_obscureApiKey;
                      });
                    },
                    icon: GlyphIcon(
                      _obscureApiKey ? Glyphs.eye : Glyphs.eyeOff,
                    ),
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    key: const ValueKey<String>(
                      'ai_settings_clear_api_key_button',
                    ),
                    onPressed: canClearApiKey
                        ? () => unawaited(_handleClearApiKey(context))
                        : null,
                    child: const Text('清空已保存密钥'),
                  ),
                  if (_storedSettings.privacyConfirmed)
                    TextButton(
                      key: const ValueKey<String>(
                        'ai_settings_reset_privacy_button',
                      ),
                      onPressed: () =>
                          unawaited(_handleResetPrivacyConsent(context)),
                      child: const Text('重置首次外发隐私确认'),
                    ),
                ],
              ),
            ],
          ),

          // Inline status message (mirrors BannerHost feedback without leaking secrets)
          if (_inlineMessage case final statusText? when statusText.isNotEmpty)
            DecoratedBox(
              key: const ValueKey<String>('ai_settings_status_message'),
              decoration: ShapeDecoration(
                color: _inlineLevel.fillOf(scheme) ??
                    context.raisedSurfaceLevel.colorOf(scheme),
                shape: AppShape.md,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    if (_isTesting) const ActivityIndicator(size: 16),
                    Expanded(
                      child: Text(
                        statusText,
                        style: AppTextStyle.footnote.of(context).copyWith(
                          color: _inlineLevel.contentOf(scheme),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Action bar: Save & Test Connection (with Cancel while testing)
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (_isTesting)
                OutlinedButton(
                  key: const ValueKey<String>('ai_settings_cancel_test_button'),
                  onPressed: () => _handleCancelTest(context),
                  child: const Text('取消测试'),
                )
              else
                OutlinedButton(
                  key: const ValueKey<String>('ai_settings_test_button'),
                  onPressed: _isSaving
                      ? null
                      : () => unawaited(_handleTestConnection(context)),
                  child: const Text('测试连接'),
                ),
              FilledButton(
                key: const ValueKey<String>('ai_settings_save_button'),
                onPressed: _isSaving
                    ? null
                    : () => unawaited(_handleSaveSettings(context)),
                child: Text(_isSaving ? '正在保存...' : '保存配置'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
