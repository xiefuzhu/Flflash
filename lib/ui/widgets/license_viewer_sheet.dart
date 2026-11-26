import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../nested_sheet.dart';
import '../prism.dart';

/// Opens an offline reader sheet for a bundled text asset (such as `LICENSE` or
/// `NOTICE`). Pushes inside the active sheet if already nested.
Future<void> showLicenseViewerSheet(
  BuildContext context, {
  required String title,
  required String assetPath,
  AssetBundle? bundle,
}) {
  return showNestedSheet<void>(
    context,
    builder: (_) => LicenseViewerSheet(
      title: title,
      assetPath: assetPath,
      bundle: bundle,
    ),
  );
}

/// Offline plain-text viewer for bundled open-source compliance files
/// (`LICENSE`, `NOTICE`).
class LicenseViewerSheet extends StatefulWidget {
  const LicenseViewerSheet({
    super.key,
    required this.title,
    required this.assetPath,
    this.bundle,
  });

  final String title;
  final String assetPath;
  final AssetBundle? bundle;

  @override
  State<LicenseViewerSheet> createState() => _LicenseViewerSheetState();
}

class _LicenseViewerSheetState extends State<LicenseViewerSheet> {
  final ValueNotifier<bool> _loading = ValueNotifier<bool>(true);
  String? _content;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAsset();
  }

  @override
  void dispose() {
    _loading.dispose();
    super.dispose();
  }

  Future<void> _loadAsset() async {
    try {
      final effectiveBundle = widget.bundle ?? rootBundle;
      final loaded = await effectiveBundle.loadString(widget.assetPath);
      if (!mounted) {
        return;
      }
      setState(() {
        _content = loaded;
        _error = null;
      });
    } on Object catch (err) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = '读取资源 ${widget.assetPath} 失败：$err';
      });
    } finally {
      _loading.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = isCompactBar(context, ViewScope.isMobileOf(context));
    final canPopInner = isSheetPage(context) && Navigator.of(context).canPop();
    final scheme = context.colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 620),
      child: PrismScaffold(
        bar: ScaffoldBar(
          isCompact: isCompact,
          listenable: _loading,
          loading: _loading,
          builder: (barContext) => AppBar(
            leading: Center(
              child: IconButton(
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
            title: Text(widget.title),
          ),
        ),
        body: Builder(
          builder: (bodyContext) {
            final topInset = bodyContext.contentTopPadding;
            final bottomInset = bodyContext.bottomInset + 20;
            if (_error != null) {
              return Padding(
                padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, bottomInset),
                child: Text(
                  _error!,
                  style: AppTextStyle.subheadline
                      .of(bodyContext)
                      .copyWith(color: scheme.error),
                ),
              );
            }
            final text = _content;
            if (text == null) {
              return SizedBox(
                height: 220,
                child: Center(
                  child: Text(
                    '正在加载许可声明...',
                    style: AppTextStyle.subheadline
                        .of(bodyContext)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              );
            }
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, topInset, 20, bottomInset),
              child: SelectableText(
                text,
                style: AppTextStyle.footnote.of(bodyContext).copyWith(
                  fontFamily: 'monospace',
                  color: scheme.onSurface,
                  height: 1.45,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
