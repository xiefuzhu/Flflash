import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../ui/prism.dart';
import 'desktop_window_manager.dart';

/// Mobile layout breakpoint (`< 640 px`).
const double kMobileBreakpoint = 640.0;

/// Expanded desktop sidebar breakpoint (`>= 960 px`).
const double kExpandedSidebarBreakpoint = 960.0;

/// Wraps the root application view with [ViewScope] (`size`, `isMobile`,
/// `windowControls`) and renders the immersive desktop drag strip and Windows
/// caption controls (`minimize`, `maximize/restore`, `close`).
class WindowHeaderShell extends StatelessWidget {
  const WindowHeaderShell({
    super.key,
    required this.child,
    this.platformOverride,
  });

  final Widget child;
  final TargetPlatform? platformOverride;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final size = mediaQuery.size;
    final platform = platformOverride ?? Theme.of(context).platform;
    final isMobile = size.width < kMobileBreakpoint;
    final isWindows = !kIsWeb && platform == TargetPlatform.windows;
    final isMacOS = !kIsWeb && platform == TargetPlatform.macOS;

    final windowControls = isWindows
        ? kWindowsCaptionControlsSize
        : isMacOS
        ? kMacosTrafficLightsSize
        : Size.zero;

    Widget content = child;
    if (isWindows) {
      final paddedMedia = mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(
          top: math.max(
            mediaQuery.padding.top,
            kWindowsCaptionControlsSize.height,
          ),
        ),
      );
      content = Stack(
        fit: StackFit.expand,
        children: [
          MediaQuery(
            data: paddedMedia,
            child: child,
          ),
          Positioned(
            top: 0,
            left: size.width >= kMobileBreakpoint ? 48.0 : 0.0,
            right: kWindowsCaptionControlsSize.width,
            height: kWindowsCaptionControlsSize.height,
            child: const _WindowDragArea(),
          ),
          const Positioned(
            top: 0,
            right: 0,
            width: 138,
            height: 36,
            child: WindowsCaptionBar(),
          ),
        ],
      );
    } else if (isMacOS) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          child,
          Positioned(
            top: 0,
            left: kMacosTrafficLightsSize.width,
            right: 0,
            height: kMacosTrafficLightsSize.height,
            child: const _WindowDragArea(),
          ),
        ],
      );
    }

    return ViewScope(
      size: size,
      isMobile: isMobile,
      windowControls: windowControls,
      child: content,
    );
  }
}

class _WindowDragArea extends StatelessWidget {
  const _WindowDragArea();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) {
        unawaited(DesktopWindowManager.instance.startDragging());
      },
      onDoubleTap: () {
        unawaited(DesktopWindowManager.instance.toggleMaximize());
      },
      child: const SizedBox.expand(),
    );
  }
}

/// Windows 11 style caption button strip (`138 x 36`, 3 x `46 x 36` buttons)
/// rendered with `prism_ui` [CaptionIcon].
class WindowsCaptionBar extends StatelessWidget {
  const WindowsCaptionBar({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: DesktopWindowManager.instance.isMaximizedListenable,
      builder: (context, isMaximized, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WindowsCaptionButton(
              key: const ValueKey<String>('window_caption_minimize'),
              tooltip: '最小化',
              glyph: CaptionGlyph.minimize,
              onPressed: () {
                unawaited(DesktopWindowManager.instance.minimize());
              },
            ),
            _WindowsCaptionButton(
              key: const ValueKey<String>('window_caption_maximize'),
              tooltip: isMaximized ? '向下还原' : '最大化',
              glyph: isMaximized
                  ? CaptionGlyph.restore
                  : CaptionGlyph.maximize,
              onPressed: () {
                unawaited(DesktopWindowManager.instance.toggleMaximize());
              },
            ),
            _WindowsCaptionButton(
              key: const ValueKey<String>('window_caption_close'),
              tooltip: '关闭',
              glyph: CaptionGlyph.close,
              isDestructive: true,
              onPressed: () {
                unawaited(DesktopWindowManager.instance.close());
              },
            ),
          ],
        );
      },
    );
  }
}

class _WindowsCaptionButton extends StatefulWidget {
  const _WindowsCaptionButton({
    super.key,
    required this.tooltip,
    required this.glyph,
    required this.onPressed,
    this.isDestructive = false,
  });

  final String tooltip;
  final CaptionGlyph glyph;
  final VoidCallback onPressed;
  final bool isDestructive;

  @override
  State<_WindowsCaptionButton> createState() => _WindowsCaptionButtonState();
}

class _WindowsCaptionButtonState extends State<_WindowsCaptionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;

    Color backgroundColor = Colors.transparent;
    Color iconColor = colorScheme.onSurface;

    if (widget.isDestructive && (_hovered || _pressed)) {
      backgroundColor = _pressed
          ? const Color(0xFFC42B1C)
          : const Color(0xFFE81123);
      iconColor = Colors.white;
    } else if (_pressed) {
      backgroundColor = colorScheme.onSurface.withValues(
        alpha: isDark ? 0.14 : 0.10,
      );
    } else if (_hovered) {
      backgroundColor = colorScheme.onSurface.withValues(
        alpha: isDark ? 0.08 : 0.06,
      );
    }

    return Semantics(
      button: true,
      label: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: ColoredBox(
            color: backgroundColor,
            child: SizedBox(
              width: 46,
              height: 36,
              child: Center(
                child: IconTheme(
                  data: IconThemeData(color: iconColor, size: captionGlyphSize),
                  child: CaptionIcon(widget.glyph),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
